"""Read board 1 geometry and the effect HUD from the original AVD screencap."""
from functools import lru_cache
from io import BytesIO
from pathlib import Path

from PIL import Image, ImageChops


def ink(image):
    mask = image.convert("L").point(lambda value: 255 if value > 180 else 0)
    box = mask.getbbox()
    return mask.crop(box) if box else None


@lru_cache(maxsize=1)
def captions():
    path = Path(__file__).parent / "fixtures/rush_restore_hud_reference.png"
    with Image.open(path) as sheet:
        return [ink(sheet.crop((0, y, 540, y + 80))) for y in range(0, 880, 80)]


def caption_error(actual, model):
    if abs(actual.width - model.width) > 2 or abs(actual.height - model.height) > 2:
        return 1.0
    canvas = Image.new("L", (max(actual.width, model.width) + 6, max(actual.height, model.height) + 6))
    canvas.paste(actual, (3, 3))
    best = 1.0
    for dx in range(-2, 3):
        for dy in range(-2, 3):
            comparison = Image.new("L", canvas.size)
            comparison.paste(model, (3 + dx, 3 + dy))
            union = ImageChops.lighter(canvas, comparison).histogram()[255]
            error = ImageChops.difference(canvas, comparison).histogram()[255] / union
            best = min(best, error)
    return best


def inspect_frame(png, item, night04=False):
    with Image.open(BytesIO(png)) as source:
        if source.format != "PNG" or source.size != (720, 1280):
            return None
        image = source.convert("RGB")
    track = (65, 82, 93)
    mint = (167, 242, 221)
    red = (255, 98, 95)
    sides = sum(image.getpixel(p) == track for p in [(200, 378), (82, 640), (637, 640), (360, 932)])
    if sides < 3:
        return None
    samples = {"A": [(360, 510), (360, 560), (360, 610)],
               "B": [(175, 700), (175, 680), (212, 655)],
               "C": [(452, 790), (452, 805), (502, 840)]}
    arrows = [key for key, points in samples.items() if all(image.getpixel(p) == mint for p in points)]
    if arrows != (["B", "C"] if item == "ghost" else ["A", "B", "C"]):
        return None
    if item == "ghost" and any(image.getpixel(p) == mint for p in samples["A"]):
        return None
    colors = image.crop((64, 350, 656, 960)).getcolors(65536)
    red_pixels = next((n for n, rgb in colors if rgb == red), 0)
    if item == "pulse" and red_pixels != 0 or item != "pulse" and red_pixels < 500:
        return None
    result = dict(arrows=arrows, track_sides=sides, red_pixels=red_pixels)
    if night04:
        # The compact stock strip moved the timed caption above the playfield.
        # An idle board after Ghost displays the left-aligned tutorial there.
        label = ink(image.crop((32, 183, 688, 279)))
        if item == "ghost":
            instruction = ink(image.crop((32, 183, 70, 279)))
            return result if instruction is not None and label is not None and label.width > 380 else None
    else:
        label = ink(image.crop((40, 1040, 680, 1135)))
    if item == "ghost":
        return result if label is None else None
    if label is None:
        return None
    options = [10] if item == "reverse" else range(10)
    errors = sorted((caption_error(label, captions()[i]), i) for i in options)
    error, index = errors[0]
    if error > .16 or (len(errors) > 1 and errors[1][0] - error < .004):
        return None
    result["caption_error"] = round(error, 5)
    if item == "pulse":
        result["displayed_seconds"] = index + 1
    else:
        result["caption"] = "Обратное направление"
    return result
