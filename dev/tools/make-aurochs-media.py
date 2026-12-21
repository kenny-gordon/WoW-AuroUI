# Cuts the Aurochs theme art (dev/art/aurochs) into game textures in
# AuroEngine/Media/Aurochs: uncompressed 32-bit TGA, straight alpha, top-left
# origin, power-of-two sizes. Prints the horn frames' measurements for
# AuroEngine/Theme.lua (HORNS) so the slices there match the art.
#
#   horn-frames.jpg       four horn frames on magenta -> Horns<Color>.tga, 256 x 256
#   bull-head.jpg         the bull's head             -> Icon.tga, 64 x 64
#   bull-head-framed.jpg  the head in its stone frame -> Logo.tga, 256 x 256
#   bull-charging.jpg     the charging bull           -> Backdrop.tga, 512 x 512
#   head-badges.png       four heads on magenta       -> Badge<Color>.tga, 32 x 32 (nameplates)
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


def keyed(file):
    """The four pieces of art on a magenta sheet, keyed out and cropped, in
    sheet order: top row first, then left to right."""
    image = load(file)
    magenta = np.minimum(image[..., 0], image[..., 2]) - image[..., 1]
    labels, count = ndimage.label(ndimage.binary_closing(magenta < 120, iterations=2))
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, count + 1))
    pieces = [i + 1 for i, size in enumerate(sizes) if size > 20000]
    assert len(pieces) == 4, "expected four pieces in %s, found %d" % (file, len(pieces))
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
        write_tga("Badge" + name, resize(square, (32, 32)))


def horn_frames():
    measures = {}
    for name, rgba in zip(HORNS, keyed("horn-frames.jpg")):
        height, width = rgba.shape[:2]
        scale = (CANVAS - 2) / max(width, height)
        size = (round(width * scale), round(height * scale))
        small = resize(rgba, size)
        canvas = np.zeros((CANVAS, CANVAS, 4), np.uint8)
        canvas[:size[1], :size[0]] = small
        write_tga("Horns" + name, canvas)
        measures[name] = measure(canvas[..., 3] > 128, size)
    return measures


def measure(solid, size):
    """The frame's opening and its stretch band, in texture pixels."""
    width, height = size
    # The opening's right side: in the middle third of the art, rows with art
    # only on the right (between the horns) start at the spine.
    rows = range(height // 3, 2 * height // 3)
    lefts = [np.argmax(solid[y]) for y in rows if solid[y].any()]
    right = int(np.median(lefts))
    # Its top and bottom: straight up and down from a little left of the spine.
    x = right - 40
    column = solid[:height, x]
    middle = height // 2
    top = middle - int(np.argmax(column[middle::-1]))
    bottom = middle + int(np.argmax(column[middle:]))
    # The stretch band: the rows just above the bottom horn where only the
    # spine (and no head) is drawn, the narrowest run of rows.
    spans = []
    for y in range(top, bottom):
        xs = np.nonzero(solid[y])[0]
        spans.append((xs.max() - xs.min()) if len(xs) else 999)
    narrow = min(spans[len(spans) // 2:])
    rows = [i for i, span in enumerate(spans) if i >= len(spans) // 2 and span <= narrow + 6]
    # The run of such rows nearest the bottom horn.
    first = rows[-1]
    while first - 1 in rows:
        first -= 1
    return {"width": width, "height": height, "top": top, "bottom": bottom, "right": right,
            "bandTop": top + first, "bandBottom": top + rows[-1] + 1}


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
    write_tga("Icon", square(load("bull-head.jpg"), 96, 80, 860, 64))
    framed = load("bull-head-framed.jpg")
    write_tga("Logo", square(framed, 0, 0, framed.shape[0], 256))
    write_tga("Backdrop", backdrop())
    badges()
    for name in HORNS:
        m = measures[name]
        print("    %s = { width = %d, height = %d, top = %d, bottom = %d, right = %d, bandTop = %d, bandBottom = %d },"
              % (name, m["width"], m["height"], m["top"], m["bottom"], m["right"], m["bandTop"], m["bandBottom"]))


main()
