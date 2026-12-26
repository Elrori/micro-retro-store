"""Build just the public Cloudflare Pages directory from a store checkout."""
import argparse, hashlib, json, shutil, struct
from pathlib import Path
from PIL import Image
from pack_app import pack, ID

ROOT=Path(__file__).resolve().parents[1]

def build(source,out):
    source=source.resolve()
    if out.exists() and any(out.iterdir()):
        raise ValueError("Use an empty output directory")
    if any(p.is_symlink() for p in source.rglob("*")):
        raise ValueError("Store source cannot contain links")
    out.mkdir(parents=True,exist_ok=True)
    items=[]
    binary=bytearray(b"MRS1")
    for path in sorted(source.glob("*/meta.json")):
        app=path.parent
        meta=json.loads(path.read_text(encoding="utf8"))
        key=meta["id"]
        if key in ("home","desktop","store","settings","usb-install"):
            raise ValueError("Reserved system ID: "+key)
        ver=meta["version"]
        if key!=app.name or not ID.fullmatch(key) or type(ver)!=int or not 1<=ver<=2147483647:
            raise ValueError(path)
        info={}
        for field,limit in (("title",24),("category",10),("desc",120)):
            value=meta[field]
            if not value.isprintable() or not 0<len(value)<=limit:
                raise ValueError(field)
            info[field]=value
        data=pack(app,[],key,ver,meta["screen"],v2=True)
        (out/(key+".mra")).write_bytes(data)
        with Image.open(app/"icon.png") as im:
            im.convert("RGBA").save(out/(key+".png"))
            rgba=im.convert("RGBa").resize((36,36),Image.Resampling.LANCZOS).convert("RGBA").tobytes()
        icon=struct.pack("<4sHH",b"MA08",36,36)+b"".join(
            struct.pack("<H",(r>>3)<<11|(g>>2)<<5|(b>>3)) for r,g,b,a in struct.iter_unpack("4B",rgba))+rgba[3::4]
        binary.extend(("\t".join([key,*info.values(),str(ver),str(len(data))])+"\n").encode())
        binary.extend(icon)
        items.append(dict(info,id=key,version=ver,size=len(data),sha256=hashlib.sha256(data).hexdigest(),icon=key+".png",package=key+".mra"))
    if not 1<=len(items)<=64 or len(binary)>288*1024:
        raise ValueError("Invalid catalog size")
    (out/"catalog.mrc").write_bytes(binary)
    (out/"index.txt").write_text("".join(i["id"]+"\n" for i in items))
    (out/"index.json").write_text(json.dumps(dict(version=1,apps=items),ensure_ascii=False,indent=2))
    shutil.copytree(ROOT/"public",out,dirs_exist_ok=True)
    print("Store:",[(i["id"],i["version"],i["size"]) for i in items])

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("checkout",nargs="?",type=Path,default=ROOT)
    p.add_argument("--out",type=Path,default=Path("out/pages"))
    args=p.parse_args()
    build(args.checkout/"lua-app",args.out)
