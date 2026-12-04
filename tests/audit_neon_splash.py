"""Check the Android-only raster in the signed APK against the approved studio PNG."""
import argparse
import hashlib
from io import BytesIO
import json
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageChops, ImageStat


def ink_box(image):
    return image.convert("L").point(lambda value: 255 if value>=82 else 0).getbbox()


def audit(apk):
    with ZipFile(apk) as archive:
        entries=[n for n in archive.namelist() if n.startswith("res/") and n.endswith("/romiqo_studio.png")]
        assert len(entries)==1,entries
        raw=archive.read(entries[0])
    tile=Image.open(BytesIO(raw)).convert("RGBA")
    assert tile.size==(576,576) and tile.getchannel("A").getextrema()==(255,255)
    assert all(tile.getpixel(xy)==(4,10,27,255) for xy in ((0,0),(0,575),(575,0),(575,575)))
    bbox=ink_box(tile)
    assert bbox and all(92<=v<=484 for v in bbox),bbox
    art=Image.open(Path(__file__).resolve().parents[1]/"ui/neon/assets/branding/studio_logo.png").convert("RGBA")
    flat=Image.new("RGB",art.size,(4,10,27))
    flat.paste(art,mask=art.getchannel("A"))
    ref=flat.crop(ink_box(flat)).resize((180,34),Image.Resampling.BOX)
    actual=tile.convert("RGB").crop(bbox).resize(ref.size,Image.Resampling.BOX)
    error=max(ImageStat.Stat(ImageChops.difference(actual,ref)).rms)
    assert error<25,error
    return dict(apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),entry=entries[0],dimensions=list(tile.size),
                raster_sha256=hashlib.sha256(raw).hexdigest(),visible_bounds=bbox,opaque=True,wordmark_rms=round(error,3))


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk",type=Path)
    print(json.dumps(audit(parser.parse_args().apk),indent=2))
