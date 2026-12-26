"""Native 54 px MA08 icons; retain PGI1 import for legacy packages."""
import re
import struct

EDGE = 36
SIZE = EDGE*EDGE*3
NATIVE_EDGE = 54
NATIVE_SIZE = 8+NATIVE_EDGE*NATIVE_EDGE*3


def valid_icon(data):
    if len(data)==SIZE+4 and data.startswith(b"PGI1"):
        return any(data[6::3])
    return (len(data)==NATIVE_SIZE and data[:8]==struct.pack("<4sHH",b"MA08",54,54)
            and any(data[8+54*54*2:]))


def native_raster(image):
    from PIL import Image
    rgba=image.convert("RGBA").convert("RGBa").resize(
        (NATIVE_EDGE,NATIVE_EDGE),Image.Resampling.LANCZOS).convert("RGBA")
    raw=rgba.tobytes()
    if not rgba.getchannel("A").getbbox():
        raise ValueError("Empty desktop icon")
    colors=b"".join(struct.pack("<H",(r>>3)<<11 | (g>>2)<<5 | b>>3)
                    for r,g,b,a in struct.iter_unpack("4B",raw))
    return struct.pack("<4sHH",b"MA08",54,54)+colors+raw[3::4]
# MicroRetro approximations for legacy PockiGo colour symbols.
PALETTE = dict(k=0x3a2418,w=0xffffff,d=0x754439,P=0xffe4ac,t=0x97634f,
               F=0xe6a665,f=0xffdeb0,n=0x63361e,z=0xff938a,r=0xe64840,
               O=0xff9062,g=0x62bc54,G=0x27794a,c=0xffd94c,C=0xf0af27,
               o=0xf38026,e=0x32232c,T=0x8a67df,y=0xffd636,u=0x48c9ce,
               b=0x397ffa,L=0x8bca42,D=0x398552,p=0xef6b98)


def raster(image):
    from PIL import Image
    # Premultiply before resampling so invisible RGB never bleeds into edges.
    rgba = image.convert("RGBA").convert("RGBa").resize(
        (EDGE,EDGE),Image.Resampling.LANCZOS).convert("RGBA")
    if not rgba.getchannel("A").getbbox():
        raise ValueError("Empty desktop icon")
    out = bytearray(b"PGI1")
    for r,g,b,a in struct.iter_unpack("4B",rgba.tobytes()):
        out.extend(struct.pack(">HB",(r>>3)<<11 | (g>>2)<<5 | b>>3,a))
    return bytes(out)


def project_icon(root):
    path=root/"icon.png"
    if not path.exists():
        return None
    from PIL import Image
    if path.stat().st_size>2*1024*1024:
        raise ValueError("icon.png exceeds 2 MiB")
    with Image.open(path) as im:
        if im.format!="PNG" or im.width!=im.height or im.width>512 or im.is_animated:
            raise ValueError("Expected static square icon.png up to 512x512")
        return native_raster(im)
