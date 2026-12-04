"""Coordinates for the shared Back confirmation on the 720x1280 acceptance AVD."""


def stay_center(device):
    pixels = device.game_pixels(1280)
    fills = {bytes.fromhex('8ce9cf'), bytes.fromhex('acf4df'), bytes.fromhex('66cfb4')}
    if hasattr(device, "control_points"):
        fills.add(bytes.fromhex("22e6f5"))
    def button_color(x, y):
        offset = (y * 720 + x) * 4
        return pixels[offset:offset + 3] in fills
    rows = [y for y in range(500, 800) if button_color(135, y) and button_color(585, y)]
    if hasattr(device,"control_points"):
        # The secondary button has two one-pixel cyan border rows. Require
        # the solid primary band and the secondary face underneath it.
        from itertools import groupby
        for _, matches in groupby(enumerate(rows),key=lambda p:p[1]-p[0]):
            band=[y for _,y in matches]
            if 82<=len(band)<=100:
                center=(band[0]+band[-1])//2
                offset=((center+108)*720+135)*4
                if pixels[offset:offset+3] in (bytes.fromhex("123b52"),bytes.fromhex("133b52")):
                    return center
        return 0
    if 82 <= len(rows) <= 100 and rows[-1] - rows[0] == len(rows) - 1:
        return (rows[0] + rows[-1]) // 2
    return 0
