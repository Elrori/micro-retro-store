"""Build a single-file Micro Retro app and refresh the static store catalog."""
from app_icon import project_icon, valid_icon
import json
from pathlib import Path
import re
import struct
import zlib

HOME = Path(__file__).resolve().parents[1] / "lua-app" / "home"
ID = re.compile(r"[a-z][a-z0-9_-]{0,19}")
MAX_PACKAGE = 256 * 1024
MAX_MRA2 = 1536 * 1024


def indexed(path):
    """Lossless after RGB565 conversion; index zero is always transparent."""
    from PIL import Image
    with Image.open(path) as im:
        if im.format != "PNG" or max(im.size) > 320:
            raise ValueError(f"{path}: expected PNG up to 320x320")
        rgba = im.convert("RGBA").tobytes()
        colors = {}
        pixels = bytearray()
        for r, g, b, a in struct.iter_unpack("4B", rgba):
            if a == 0:
                pixels.append(0)
                continue
            if a != 255:
                raise ValueError(f"{path}: partial alpha requires .a8.png")
            rgb = (r >> 3) << 11 | (g >> 2) << 5 | (b >> 3)
            index = colors.setdefault(rgb, len(colors) + 1)
            if index > 255:
                raise ValueError(f"{path}: more than 255 opaque RGB565 colors; use .a8.png")
            pixels.append(index)
        header = struct.pack("<4sHHHH", b"MIDX", *im.size, len(colors) + 1, 0)
        return header + struct.pack(f"<{len(colors)}H", *colors) + pixels


def alpha8(path):
    from PIL import Image
    with Image.open(path) as im:
        if im.format!="PNG" or max(im.size)>320:
            raise ValueError("Expected a PNG up to 320x320")
        rgba=im.convert("RGBA").tobytes()
        data=bytearray(struct.pack("<4sHH",b"MA08",*im.size))
        for r,g,b in zip(rgba[0::4],rgba[1::4],rgba[2::4]):
            data.extend(struct.pack("<H",(r>>3)<<11 | (g>>2)<<5 | (b>>3)))
        return bytes(data)+rgba[3::4]


def coverage4(path):
    """Strip color and pack alpha in row-major order, high nibble first."""
    try:
        from PIL import Image
    except ImportError as exc:
        raise ValueError("Packing .coverage4.png requires Pillow") from exc
    with Image.open(path) as im:
        if im.format != "PNG" or max(im.size) > 320:
            raise ValueError("Expected a coverage PNG up to 320x320")
        if "A" not in im.getbands() and "transparency" not in im.info:
            raise ValueError("Coverage PNG requires an alpha channel")
        a = im.convert("RGBA").getchannel("A").tobytes() + b"\0"
        data = bytearray(struct.pack("<4sHH", b"MA04", *im.size))
        data.extend((((a[k]+8)//17)<<4) | ((a[k+1]+8)//17) for k in range(0,len(a)-1,2))
        return bytes(data)


def bundle(root, libraries, game, binary=None):
    modules = {}
    for folder in [*libraries, root / "lib"]:
        for path in sorted(folder.rglob("*.lua")):
            key = ".".join(path.relative_to(folder).with_suffix("").parts)
            if not re.fullmatch(r"[\w.]+", key, re.ASCII) or key in modules:
                raise ValueError(f"Invalid or duplicate module: {key}")
            modules[key] = path.read_text(encoding="utf-8-sig")
    main = (root / "main.lua").read_text(encoding="utf-8-sig")
    # Include only referenced DevKit helpers. App-local modules take precedence.
    shared = Path(__file__).resolve().parent / "lua"
    for key, path in (("mrui", shared / "mrui.lua"),
                      ("mrpalette", shared / "mrpalette.lua")):
        pattern = rf"""\brequire\s*\(?\s*['"]{key}['"]"""
        if key not in modules and any(re.search(pattern, src) for src in [main, *modules.values()]):
            modules[key] = path.read_text(encoding="utf-8")
    chunks = ["""local factories, cache, resources = {}, {}, {}
local function require(name)
    if cache[name] == nil then
        cache[name] = true
        local result = factories[name]()
        if result ~= nil then cache[name] = result end
    end
    return cache[name]
end
local function asset(name) return resources[name] end
assets.open = asset"""]
    # Only these modules are visible in game mode. No package loader or filesystem.
    chunks.insert(0, "--!micro-game " + game)
    if root.resolve()==HOME:
        chunks[0]+="\n--!micro-home 1"
    chunks.append("""local native = {display=display, system=system, screen=screen, time=time, input=input,
    espnow=espnow, storage=storage, fs=fs, battery=battery, audio=audio, mp3=mp3, aac=aac, opus=opus, animation=animation, net=net, ble=ble, mic=mic, voice=voice, tcp=tcp, udp=udp, ws=ws, mqtt=mqtt, wifi=wifi, http=http, motion=motion, asset=assets, apps=app_api or apps or {self=app_self}, store=store}
local bundled = require
local function require(name)
    if name=="ui" and not native.ui then native.ui=_load_ui() end
    if native[name] then return native[name] end
    if not factories[name] then error("module not available: " .. tostring(name)) end
    return bundled(name)
end""")
    if binary is not None:
        chunks[1] = chunks[1].split("local function asset")[0] + """local load_asset=assets.read
local function asset(name)
    if resources[name]==nil then resources[name]=load_asset(name) end
    return resources[name]
end
assets.open=function(name)
    local data=asset(name)
    if not data then return nil,"missing asset" end
    return data,assets.info(name)
end"""
    for key, code in modules.items():
        chunks.append(f'factories["{key}"] = function()\n{code}\nend')
    files = {}
    assets = root / "assets"
    for file in sorted(assets.rglob("*")):
        if file.is_file():
            key = file.relative_to(assets).as_posix()
            for suffix in (".coverage4.png", ".a8.png", ".idx.png"):
                if key.endswith(suffix):
                    key = key.removesuffix(suffix)
                    break
            if key in files:
                raise ValueError(f"Duplicate asset: {key}")
            files[key] = file
    for key, file in files.items():
        if not re.fullmatch(r"[\w./-]+", key, re.ASCII):
            raise ValueError(f"Invalid resource name: {key}")
        source = (coverage4(file) if file.name.endswith(".coverage4.png") else
                  indexed(file) if file.name.endswith(".idx.png") else
                  alpha8(file) if file.name.endswith(".a8.png") else file.read_bytes())
        if binary is not None:
            if len(key)>63 or len(binary)>=100:
                raise ValueError("MRA2 asset name or count limit")
            binary[key]=source
            continue
        data = "".join(chr(x) if 32 <= x <= 126 and x not in (34, 92)
                       else f"\\{x:03}" for x in source)
        chunks.append(f'resources["{key}"] = "{data}"')
    chunks.append(main)
    return "\n".join(chunks).encode()


def pack(root, libraries, app_id, version, game=None, *, v2=False, chunk=None, icon=None):
    if not ID.fullmatch(app_id) or not 1 <= version <= 0xffffffff:
        raise ValueError("Expected lowercase app ID and positive uint32 version")
    game = game or "square"
    if game not in ("square", "portrait") or app_id == "usb-install":
        raise ValueError("Invalid game mode or reserved app ID")
    # Reserve the privileged Home ID without changing how its files are bundled.
    is_home = root.resolve() == HOME
    if app_id in ("desktop","store","settings") or is_home != (app_id=="home") or (
            is_home and (game!="square" or libraries or chunk is not None)):
        raise ValueError("Use tools/system_apps.py for Home")
    if icon is None:
        icon=project_icon(root)
    if icon is not None:
        if not valid_icon(icon):
            raise ValueError("Invalid desktop icon")
        v2=True
    binary = {} if v2 else None
    if icon is not None:
        binary["@icon"]=icon  # reserved first record, not part of the Lua source
    meta = root / "meta.json"
    info = json.loads(meta.read_text(encoding="utf-8-sig")) if meta.exists() else {}
    if not isinstance(info, dict):
        raise ValueError("meta.json must be an object")
    title=info.get("title")
    if title is not None:
        if not isinstance(title,str) or not title.strip() or any(ord(c)<32 or 127<=ord(c)<160 for c in title):
            raise ValueError("title must be nonempty text without control characters")
        title=title.strip().encode("utf-8")
        if len(title)>96:
            raise ValueError("title exceeds 96 UTF-8 bytes")
        if binary is None:
            binary={}
            v2=True
        binary["@title"]=title  # bounded catalog read; meta.json remains the source
    code = bundle(root, libraries, game, binary)
    if chunk is not None:
        if not v2 or libraries or not chunk.startswith(b"\x1bLua"):
            raise ValueError("Binary chunks require standalone MRA2")
        code = ("--!micro-game " + game + "\n").encode() + chunk
    if v2:
        info.update(id=app_id, version=version, screen=game)
        header = json.dumps(info, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
        if len(header)>8192 or len(code)>MAX_PACKAGE:
            raise ValueError("MRA2 metadata or source limit")
        table, payload = bytearray(), bytearray()
        for key, raw in binary.items():
            table.extend(struct.pack("<64sII", key.encode(), len(payload), len(raw)))
            payload.extend(raw)
        code = struct.pack("<III",len(code),len(header),len(binary)) + code + header + table + payload
    body = struct.pack("<20sII", app_id.encode(), version, len(code)) + code
    data = (b"MRA2" if v2 else b"MRA1") + struct.pack("<I", zlib.crc32(body)) + body
    if len(data) > (MAX_MRA2 if v2 else MAX_PACKAGE):
        raise ValueError("Package exceeds 1536 KiB" if v2 else "Package exceeds 256 KiB")
    return data
