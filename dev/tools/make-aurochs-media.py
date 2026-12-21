# Cuts the Aurochs theme art (dev/art/aurochs) into game textures in
# AuroEngine/Media/Aurochs: uncompressed 32-bit TGA, straight alpha, top-left
# origin, power-of-two sizes. Prints the horn frames' measurements for
# AuroEngine/Theme.lua (HORNS) so the slices there match the art.
#
#   horn-frames.png       four horn frames on magenta -> Horns<Color>.tga, 256 x 256
#                         (cut at the frame's bottom edge, the neck faded out)
#   horn-frame-iron.png   the plain iron frame, head on the left (mirrored to
#                         match the others)          -> HornsIron.tga, 256 x 256
#   bull-head.jpg         the bull's head             -> Icon.tga, 64 x 64
#   bull-head-framed.jpg  the head in its stone frame -> Logo.tga, 256 x 256
#   bull-charging.jpg     the charging bull           -> Backdrop.tga, 512 x 512
#   head-badges.png       four heads on magenta       -> Badge<Color>.tga, 32 x 32 (unit frames)
#   (the horn frames)     each head and its neck, facing left -> Plate<Color>.tga, 64 x 64
#                         (nameplates: the neck joins the bar's left end)
#
# Usage: python3 dev/tools/make-aurochs-media.py   (needs Pillow, NumPy, SciPy)
import os
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
ART = os.path.join(ROOT, "dev", "art", "aurochs")
OUT = os.path.join(ROOT, "AuroEngine", "Media", "Aurochs")


def write_tga(name, rgba):
    rgba = np.ascontiguousarray(rgba, dtype=np.uint8)
    height, width = rgba.shape[:2]
    header = bytearray(18)
    header[2] = 2  # uncompressed true colour
    header[12:14] = width.to_bytes(2, "little")
    header[14:16] = height.to_bytes(2, "little")
    header[16] = 32
    header[17] = 8 | 0x20  # 8 alpha bits, top-left origin
    bgra = rgba[..., [2, 1, 0, 3]]
    with open(os.path.join(OUT, name + ".tga"), "wb") as out:
        out.write(bytes(header))
        out.write(bgra.tobytes())


def load(name):
    return np.asarray(Image.open(os.path.join(ART, name)).convert("RGB")).astype(np.float32)


def resize(rgba, size):
    # Premultiplied while resampling, so transparent pixels leave no dark halo.
    rgba = rgba.astype(np.float32)
    alpha = rgba[..., 3:] / 255
    pre = np.dstack([rgba[..., :3] * alpha, rgba[..., 3:]])
    small = np.dstack([np.asarray(Image.fromarray(pre[..., i].astype(np.float32), "F").resize(size, Image.LANCZOS))
                       for i in range(4)])
    small = np.clip(small, 0, 255)
    a = small[..., 3:] / 255
    rgb = np.where(a > 0.004, small[..., :3] / np.maximum(a, 0.004), 0)
    return np.dstack([np.clip(rgb, 0, 255), small[..., 3:]]).astype(np.uint8)


# Horn frames -------------------------------------------------------------------------

MAGENTA = np.array([255, 0, 255], np.float32)
OPAQUE, CLEAR = 60.0, 215.0  # magenta-ness (min(R, B) - G) from fully drawn to keyed out
# The four frames by their place on the sheet, read left to right, top to bottom.
HORNS = ["Gold", "Silver", "Mixed", "Ember"]
CANVAS = 256


def keyed(file, count=4):
    """The pieces of art on a magenta sheet, keyed out and cropped, in sheet
    order: top row first, then left to right."""
    image = load(file)
    magenta = np.minimum(image[..., 0], image[..., 2]) - image[..., 1]
    labels, count = ndimage.label(ndimage.binary_closing(magenta < 120, iterations=2))
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, count + 1))
    pieces = [i + 1 for i, size in enumerate(sizes) if size > 20000]
    assert len(pieces) == count, "expected %d pieces in %s, found %d" % (count, file, len(pieces))
    boxes = {i: ndimage.find_objects((labels == i).astype(int))[0] for i in pieces}
    pieces.sort(key=lambda i: (boxes[i][0].start > image.shape[0] / 2, boxes[i][1].start))
    result = []
    for piece in pieces:
        mask = ndimage.binary_dilation(labels == piece, iterations=3)
        box = ndimage.find_objects(mask.astype(int))[0]
        alpha = (np.clip((CLEAR - magenta) / (CLEAR - OPAQUE), 0, 1) * mask)[box]
        colour = image[box]
        # Unmix the magenta from the edges, then strip any purple left over.
        rgb = (colour - (1 - alpha[..., None]) * MAGENTA) / np.maximum(alpha, 0.05)[..., None]
        rgb = np.clip(rgb, 0, 255)
        spill = np.clip(np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1], 0, None)
        rgb[..., 0] -= spill
        rgb[..., 2] -= spill
        rgb[alpha < 0.05] = 0
        result.append(np.dstack([rgb, alpha * 255]))
    return result


def badges():
    for name, rgba in zip(HORNS, keyed("head-badges.png")):
        height, width = rgba.shape[:2]
        side = max(width, height)
        square = np.zeros((side, side, 4), np.float32)
        square[(side - height) // 2:(side - height) // 2 + height, (side - width) // 2:(side - width) // 2 + width] = rgba
        write_tga("Badge" + name, resize(square[:, ::-1], (32, 32)))  # facing left


def plate_head(canvas, m):
    """The head from a horn frame, turned to face left and squared up tight,
    for the left end of a nameplate's bar. The neck below the chin fades out."""
    top, right = m["top"], m["right"]
    crop = canvas[max(0, top - 30):top + 90, right - 6:right + 94].astype(np.float32)
    # The top horn's base, behind the head where the frame turns the corner.
    crop[:38, :20, 3] = 0
    crop[:6, :, 3] = 0
    height = crop.shape[0]
    rows = np.arange(height, dtype=np.float32)
    t = np.clip((height - rows) / 14, 0, 1)
    crop[..., 3] *= (t * t * (3 - 2 * t))[:, None]
    crop = crop[:, ::-1]
    solid = crop[..., 3] > 8
    ys, xs = np.nonzero(solid)
    crop = crop[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    height, width = crop.shape[:2]
    side = max(height, width)
    square = np.zeros((side, side, 4), np.float32)
    y0 = (side - height) // 2
    square[y0:y0 + height, side - width:] = crop  # flush right, against the bar
    return resize(square, (64, 64))


FADE = 12  # texture pixels over which the neck fades out above the frame's bottom edge


def fade_bottom(canvas, bottom):
    """The game draws the frames down to the opening's bottom (the unit
    frame's bottom edge) only: the bottom horn goes, and the neck and fur
    fade out smoothly over FADE pixels instead of ending in a hard cut."""
    faded = canvas.astype(np.float32)
    rows = np.arange(CANVAS, dtype=np.float32)
    t = np.clip((bottom - rows) / FADE, 0, 1)
    ramp = t * t * (3 - 2 * t)  # smoothstep
    faded[..., 3] *= ramp[:, None]
    faded[faded[..., 3] < 1] = 0
    return faded.astype(np.uint8)


def horn_frames():
    measures = {}
    frames = list(zip(HORNS, keyed("horn-frames.png")))
    frames.append(("Iron", keyed("horn-frame-iron.png", 1)[0][:, ::-1]))
    for name, rgba in frames:
        height, width = rgba.shape[:2]
        scale = (CANVAS - 2) / max(width, height)
        size = (round(width * scale), round(height * scale))
        small = resize(rgba, size)
        canvas = np.zeros((CANVAS, CANVAS, 4), np.uint8)
        canvas[:size[1], :size[0]] = small
        measures[name] = measure(canvas[..., 3] > 128, size)
        if name != "Iron":  # nameplates mark elites, rares and bosses only
            write_tga("Plate" + name, plate_head(canvas, measures[name]))
        write_tga("Horns" + name, fade_bottom(canvas, measures[name]["bottom"]))
    return measures


def measure(solid, size):
    """The frame's opening, in texture pixels."""
    width, height = size
    # The opening's right side: in the middle third of the art, rows with art
    # only on the right (between the horns) start at the spine.
    rows = range(height // 3, 2 * height // 3)
    lefts = [np.argmax(solid[y]) for y in rows if solid[y].any()]
    right = int(np.median(lefts))
    # Its top and bottom: straight up and down from the middle, measured
    # across the horns left of the spine (clear of fur and spikes), the median.
    middle = height // 2
    tops, bottoms = [], []
    for x in range(right - 100, right - 30, 5):
        column = solid[:height, x]
        tops.append(middle - int(np.argmax(column[middle::-1])))
        bottoms.append(middle + int(np.argmax(column[middle:])))
    top, bottom = int(np.median(tops)), int(np.median(bottoms))
    return {"width": width, "height": height, "top": top, "bottom": bottom, "right": right}


# The icon, logo and backdrop --------------------------------------------------------------


def square(image, x, y, side, size):
    crop = image[y:y + side, x:x + side]
    rgba = np.dstack([crop, np.full(crop.shape[:2], 255, np.float32)])
    return resize(rgba, (size, size))


def backdrop():
    image = load("bull-charging.jpg")
    height = image.shape[0]
    crop = image[:, image.shape[1] - height:]  # the bull is on the right
    side = crop.shape[0]
    # Fades out towards every edge, so it melts into any palette.
    ys, xs = np.mgrid[0:side, 0:side] / (side - 1)
    edge = np.minimum.reduce([xs / 0.35, (1 - xs) / 0.08, ys / 0.15, (1 - ys) / 0.08])
    alpha = np.clip(edge, 0, 1) ** 1.5 * 255
    return resize(np.dstack([crop, alpha]), (512, 512))


def main():
    os.makedirs(OUT, exist_ok=True)
    measures = horn_frames()
    # The icon and logo face left, as the nameplate heads and badges.
    write_tga("Icon", square(load("bull-head.jpg")[:, ::-1], 1024 - 96 - 860, 80, 860, 64))
    framed = load("bull-head-framed.jpg")[:, ::-1]
    write_tga("Logo", square(framed, 0, 0, framed.shape[0], 256))
    write_tga("Backdrop", backdrop())
    badges()
    for name in HORNS + ["Iron"]:
        m = measures[name]
        print("    %s = { width = %d, height = %d, top = %d, bottom = %d, right = %d },"
              % (name.lower(), m["width"], m["height"], m["top"], m["bottom"], m["right"]))


main()
