"""Draws the Pocket Printer app icon: a cat-faced thermal printer printing a
dithered heart. Writes the iPhone icon and the three Vision Pro layers into
PocketPrinter/Assets.xcassets.

    python3 tools/make_icon.py        (needs Pillow)
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
SS = 4                      # supersampling for smooth edges
W = SIZE * SS
ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "PocketPrinter" / "Assets.xcassets"

TOP, BOTTOM = (255, 184, 140), (242, 104, 92)    # peach to coral
CREAM, CREAM_SHADE = (255, 249, 240), (240, 225, 208)
INK = (52, 40, 42)
PINK = (247, 160, 152)
PAPER = (255, 255, 255)


def s(*v):
    return [x * SS for x in v]


def background():
    img = Image.new("RGB", (W, W))
    d = ImageDraw.Draw(img)
    for y in range(W):
        t = y / (W - 1)
        d.line([(0, y), (W, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
    return img


def heart_dots(cols, rows):
    """A heart with a crisp outline, shaded dark at the tip and fading upwards
    with an ordered (Bayer) dither, which stays tidy at this coarse size.
    Returns a set of (col, row) black dots."""
    bayer = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))
    inside = set()
    for r in range(rows):
        for c in range(cols):
            x = (c + 0.5) / cols * 2.6 - 1.3
            y = 1.25 - (r + 0.5) / rows * 2.5
            if (x * x + y * y - 1) ** 3 - x * x * y ** 3 <= 0:
                inside.add((c, r))
    dots = set()
    for c, r in inside:
        edge = any((c + dc, r + dr) not in inside for dc, dr in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        darkness = 0.15 + 0.85 * (r / rows)
        if edge or darkness > (bayer[r % 4][c % 4] + 0.5) / 16:
            dots.add((c, r))
    return dots


def paper_layer():
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    left, right, top, bottom = 362, 662, 118, 520
    # torn zig-zag top edge
    teeth = 10
    step = (right - left) / teeth
    edge = []
    for i in range(teeth + 1):
        edge.append((left + i * step, top + (0 if i % 2 == 0 else 22)))
    poly = [(left, bottom)] + edge + [(right, bottom)]
    # soft shadow
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).polygon([(x * SS, (y + 14) * SS) for x, y in poly], fill=(120, 40, 30, 70))
    img = Image.alpha_composite(img, shadow.filter(ImageFilter.GaussianBlur(14 * SS)))
    d = ImageDraw.Draw(img)
    d.polygon([(x * SS, y * SS) for x, y in poly], fill=PAPER)
    # dithered heart
    cols, rows, cell = 18, 16, 13
    ox = (left + right) / 2 - cols * cell / 2
    oy = 190
    for c, r in heart_dots(cols, rows):
        x, y = ox + c * cell, oy + r * cell
        d.rectangle(s(x, y, x + cell, y + cell), fill=INK)
    return img


def printer_layer():
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    # shadow under the body
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(s(222, 500, 802, 860), radius=120 * SS, fill=(120, 30, 20, 90))
    img = Image.alpha_composite(img, shadow.filter(ImageFilter.GaussianBlur(22 * SS)))
    d = ImageDraw.Draw(img)
    # ears
    for flip in (False, True):
        def fx(x):
            return SIZE - x if flip else x
        outer = [(fx(222), 560), (fx(262), 330), (fx(392), 480)]
        inner = [(fx(250), 520), (fx(272), 385), (fx(352), 478)]
        d.polygon([(x * SS, y * SS) for x, y in outer], fill=CREAM)
        d.polygon([(x * SS, y * SS) for x, y in inner], fill=PINK)
    # body, with a shaded base
    d.rounded_rectangle(s(212, 470, 812, 840), radius=120 * SS, fill=CREAM_SHADE)
    d.rounded_rectangle(s(212, 470, 812, 812), radius=120 * SS, fill=CREAM)
    # paper slot
    d.rounded_rectangle(s(342, 478, 682, 500), radius=11 * SS, fill=INK)
    # face
    for ex in (412, 612):
        d.ellipse(s(ex - 30, 600, ex + 30, 668), fill=INK)
        d.ellipse(s(ex - 12, 612, ex + 6, 632), fill=(255, 255, 255))
    for cx in (352, 672):
        d.ellipse(s(cx - 38, 690, cx + 38, 730), fill=PINK + (255,))
    d.polygon(s(496, 680, 528, 680, 512, 698), fill=PINK)
    d.arc(s(470, 682, 514, 726), start=20, end=160, fill=INK, width=8 * SS)
    d.arc(s(510, 682, 554, 726), start=20, end=160, fill=INK, width=8 * SS)
    return img


def down(img):
    return img.resize((SIZE, SIZE), Image.LANCZOS)


# The artwork is drawn around this point; zoom() scales it up about here
# and moves it to the centre of the icon.
ART_CENTRE = (512, 479)
IPHONE_ZOOM = 1.25      # fills the rounded square
VISION_ZOOM = 1.12      # keeps the body's corners inside Vision Pro's round mask


def zoom(layer, k):
    big = layer.resize((round(W * k), round(W * k)), Image.LANCZOS)
    out = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ox = round(SIZE / 2 * SS - ART_CENTRE[0] * SS * k)
    oy = round(SIZE / 2 * SS - ART_CENTRE[1] * SS * k)
    out.paste(big, (ox, oy), big)
    return out


def main():
    back = down(background())
    paper, printer = paper_layer(), printer_layer()

    flat = back.convert("RGBA")
    flat = Image.alpha_composite(flat, down(zoom(paper, IPHONE_ZOOM)))
    flat = Image.alpha_composite(flat, down(zoom(printer, IPHONE_ZOOM)))

    iconset = ASSETS / "AppIcon.appiconset"
    iconset.mkdir(parents=True, exist_ok=True)
    flat.convert("RGB").save(iconset / "AppIcon.png")

    middle = down(zoom(paper, VISION_ZOOM))
    front = down(zoom(printer, VISION_ZOOM))
    stack = ASSETS / "AppIcon-visionOS.solidimagestack"
    for name, layer in (("Back", back), ("Middle", middle), ("Front", front)):
        folder = stack / f"{name}.solidimagestacklayer" / "Content.imageset"
        folder.mkdir(parents=True, exist_ok=True)
        layer.save(folder / f"{name.lower()}.png")


if __name__ == "__main__":
    main()
