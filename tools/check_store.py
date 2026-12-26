"""Validate the generated store and optionally check the live production bytes."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import time
import subprocess
import zlib

SITE = "https://micro-retro-store.pages.dev"


def check(root):
    public = {"store.cfg", "index.json", "index.txt", "catalog.mrc"}
    apps = json.loads((root / "index.json").read_bytes())["apps"]
    ids = [app["id"] for app in apps]
    if not 1 <= len(ids) <= 64 or len(set(ids)) != len(ids) or ids != (root / "index.txt").read_text().splitlines():
        raise ValueError("Invalid legacy catalog")
    catalog = (root / "catalog.mrc").read_bytes()
    if not catalog.startswith(b"MRS1") or (root / "store.cfg").read_text().strip() != SITE:
        raise ValueError("Invalid catalog or store URL")
    pos = 4
    for app in apps:
        key = app["id"]
        if not re.fullmatch(r"[a-z][a-z0-9_-]{0,19}", key) or app["package"] != key+".mra" or app["icon"] != key+".png":
            raise ValueError(key)
        data = (root / app["package"]).read_bytes()
        magic, crc, name, version = struct.unpack_from("<4sI20sI", data)
        if (magic != b"MRA2" or crc != zlib.crc32(data[8:]) or name.rstrip(b"\0") != key.encode()
                or version != app["version"] or len(data) != app["size"]
                or hashlib.sha256(data).hexdigest() != app["sha256"]):
            raise ValueError("Invalid package: "+key)
        fields = [str(app[k]) for k in ("id","title","category","desc","version","size")]
        header = ("\t".join(fields)+"\n").encode()
        if not catalog.startswith(header + struct.pack("<4sHH", b"MA08",36,36), pos):
            raise ValueError("Catalog mismatch: "+key)
        pos += len(header) + 3896
        public.update((app["package"], app["icon"]))
    if pos != len(catalog) or {p.name for p in root.iterdir()} != public | {"_headers","_redirects","404.html"}:
        raise ValueError("Unexpected catalog length or site files")
    print("Verified catalog:", ", ".join(ids))
    return public


def verify(root, pending):
    for attempt in range(6):
        for name in sorted(pending):
            url = SITE + "/" + name
            data = (root / name).read_bytes()
            result = subprocess.run(["curl", "-fsS", "--max-time", "15", "--max-filesize",
                                     str(len(data)+1), url], stdout=subprocess.PIPE)
            if result.returncode == 0 and result.stdout == data:
                pending.remove(name)
        if not pending:
            print("Verified production", SITE)
            return
        if attempt < 5:
            time.sleep(10)
    raise RuntimeError("Production mismatch: " + ", ".join(sorted(pending)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--live", action="store_true")
    args = parser.parse_args()
    files = check(args.root)
    if args.live:
        verify(args.root, files)
