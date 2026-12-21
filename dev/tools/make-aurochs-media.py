# Cuts the Aurochs theme art (dev/art/aurochs) into game textures in
# AuroEngine/Media/Aurochs: uncompressed 32-bit TGA, straight alpha, top-left
# origin, power-of-two sizes. Prints the horn frames' measurements for
# AuroEngine/Theme.lua (HORNS) so the frames sit where the art says.
#
#   horn-frames.png    five horn frames on magenta (iron, gold, silver, gold and
#                      silver, ember), head on the left -> Horns<Color>.tga, 256 x 256,
#                      mirrored so the head is on the right (Theme.lua mirrors it
#                      back for frames whose outer side is the left)
#   square-badges.png  five square badges on magenta, same order
#                      -> Badge<Color>.tga, 32 x 32 (unit frames, not iron); the gold one
#                      is AuroUI's icon too: Icon.tga 64 x 64
#   plate-heads.png    five heads on plates, facing left, same order
#                      -> Plate<Color>.tga, 32 x 32, flush right (nameplates,
#                      against the bar's left end; not iron)
#   wordmark.png       the AuroUI wordmark on near-black -> Wordmark.tga, 512 x 128
#                      (the settings landing)
#   portrait.png       the framed bull portrait -> Logo.tga, 256 x 256 (the welcome
#                      window; too dark to read at icon sizes)
#   slot.png           the dark front-facing bull -> Slot.tga, 64 x 64 (empty
#                      action buttons)
#   bull-charging.jpg  the charging bull -> Backdrop.tga, 512 x 512
#   borders.png        square (top row) and round borders, same order
#                      -> Border<Color>.tga, 128 x 128, from the square ones
#                      (AuroUI's portraits are square; the round ones are kept
#                      for later)
#
# Usage: python3 dev/tools/make-aurochs-media.py   (needs Pillow, NumPy, SciPy)
import os
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
ART = os.path.join(ROOT, "dev", "art", "aurochs")
OUT = os.path.join(ROOT, "AuroEngine", "Media", "Aurochs")

METALS = ["Iron", "Gold", "Silver", "Mixed", "Ember"]   # left to right on both sheets
CANVAS = 256
MAGENTA = np.array([255, 0, 255], np.float32)
OPAQUE, CLEAR = 60.0, 215.0  # magenta-ness (min(R, B) - G) from fully drawn to keyed out


def write_tga(name, rgba):
    rgba = np.ascontiguousarray(rgba, dtype=np.uint8)
    height, width = rgba.shape[:2]
    header = bytearray(18)
    header[2] = 2  # uncompressed true colour
    header[12:14] = width.to_bytes(2, "little")
    header[14:16] = height.to_bytes(2, "little")
    header[16] = 32
    header[17] = 8 | 0x20  # 8 alpha bits, top-left origin
    with open(os.path.join(OUT, name + ".tga"), "wb") as out:
        out.write(bytes(header))
        out.write(rgba[..., [2, 1, 0, 3]].tobytes())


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


def keyed(file, expected, rows=(0, 1)):
    """The pieces of art on a magenta sheet (between rows, as fractions of
    its height), keyed out and cropped tight, left to right."""
    image = load(file)
    image = image[int(rows[0] * image.shape[0]):int(rows[1] * image.shape[0])]
    magenta = np.minimum(image[..., 0], image[..., 2]) - image[..., 1]
    labels, found = ndimage.label(ndimage.binary_closing(magenta < 120, iterations=2))
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, found + 1))
    pieces = [i + 1 for i, size in enumerate(sizes) if size > 5000]
    assert len(pieces) == expected, "expected %d pieces in %s, found %d" % (expected, file, len(pieces))
    boxes = {i: ndimage.find_objects((labels == i).astype(int))[0] for i in pieces}
    pieces.sort(key=lambda i: boxes[i][1].start)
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


def squared(rgba, align="center"):
    """rgba on a square transparent canvas: centred, or flush right."""
    height, width = rgba.shape[:2]
    side = max(height, width)
    out = np.zeros((side, side, 4), np.float32)
    y0 = (side - height) // 2
    x0 = side - width if align == "right" else (side - width) // 2
    out[y0:y0 + height, x0:x0 + width] = rgba
    return out


# Horn frames -------------------------------------------------------------------------


def measure(solid):
    """Where the frame meets a unit frame, in texture pixels (art mirrored:
    head and neck on the right, the horn running left along the top):
    right, the neck's inner edge; top, the horn's underside; bottom, the
    neck's capped end."""
    rows = np.nonzero(solid.any(axis=1))[0]
    height = rows[-1] + 1
    # Below the head only the neck is drawn: its left edge.
    lows = [np.argmax(solid[y]) for y in range(int(height * 0.72), int(height * 0.88)) if solid[y].any()]
    right = int(np.median(lows))
    # Under the horn, left of the head: the horn's lowest drawn row.
    undersides = []
    for x in range(right - 70, right - 20, 4):
        drawn = np.nonzero(solid[:height // 2, x])[0]
        if len(drawn):
            undersides.append(drawn[-1] + 1)
    top = int(np.median(undersides))
    return {"width": int(solid.any(axis=0).nonzero()[0][-1] + 1), "height": int(height), "top": top,
            "bottom": int(height), "right": right}


def plate_heads():
    """Each nameplate head, squared up flush right: the plate's flat right
    edge sits against the bar's left end."""
    for name, piece in zip(METALS, keyed("plate-heads.png", len(METALS))):
        if name != "Iron":  # ordinary units get no badge
            write_tga("Plate" + name, resize(squared(piece, "right"), (32, 32)))


def horn_frames():
    measures = {}
    for name, piece in zip(METALS, keyed("horn-frames.png", len(METALS))):
        mirrored = piece[:, ::-1]
        height, width = mirrored.shape[:2]
        scale = (CANVAS - 2) / max(width, height)
        size = (round(width * scale), round(height * scale))
        canvas = np.zeros((CANVAS, CANVAS, 4), np.uint8)
        canvas[:size[1], :size[0]] = resize(mirrored, size)
        write_tga("Horns" + name, canvas)
        measures[name] = measure(canvas[..., 3] > 128)
    return measures


def badges():
    for name, piece in zip(METALS, keyed("square-badges.png", len(METALS))):
        square = squared(piece)
        if name != "Iron":
            write_tga("Badge" + name, resize(square, (32, 32)))
        if name == "Gold":
            write_tga("Icon", resize(square, (64, 64)))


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


def borders():
    """Square portrait borders; returns each one's opening (the hole's side
    in texture pixels, centred) for Theme.lua (BORDERS)."""
    openings = {}
    for name, piece in zip(METALS, keyed("borders.png", len(METALS), (0, 0.5))):
        square = resize(squared(piece), (128, 128))
        hole, _ = ndimage.label(square[..., 3] < 128)
        inside = ndimage.find_objects((hole == hole[64, 64]).astype(int))[0]
        openings[name] = min(inside[0].stop - inside[0].start, inside[1].stop - inside[1].start)
        write_tga("Border" + name, square)
    return openings


def wordmark():
    """The AuroUI wordmark on its near-black ground: the ground keyed out by
    its distance from the corner colour, the bull's shield kept solid.
    Returns the art's width in the 512 x 128 texture (height 128)."""
    image = load("wordmark.png")
    ground = np.median(image[:20, :20].reshape(-1, 3), axis=0)
    distance = np.sqrt(((image - ground) ** 2).sum(axis=2))
    alpha = np.clip((distance - 8) / 22, 0, 1)
    solid = ndimage.binary_fill_holes(alpha > 0.5)
    # Holes inside letters stay open; only the bull (left of the A) is filled.
    head = np.zeros_like(solid)
    columns = np.nonzero((alpha > 0.5).any(axis=0))[0]
    head[:, :columns[0] + int(0.3 * (columns[-1] - columns[0]))] = True
    alpha = np.where(solid & head, np.maximum(alpha, 1.0 * ndimage.binary_erosion(solid, iterations=2)), alpha)
    rows = np.nonzero((alpha > 0.1).any(axis=1))[0]
    cols = np.nonzero((alpha > 0.1).any(axis=0))[0]
    box = (slice(rows[0], rows[-1] + 1), slice(cols[0], cols[-1] + 1))
    # Lifted a little: the art is dark and reads dim beside the settings text.
    bright = np.clip(255 * (image[box] / 255) ** 0.78 * 1.08, 0, 255)
    crop = np.dstack([bright, alpha[box] * 255])
    height, width = crop.shape[:2]
    size = (min(512, round(width * 128 / height)), 128)
    canvas = np.zeros((128, 512, 4), np.float32)
    canvas[:, :size[0]] = resize(crop, size)
    write_tga("Wordmark", canvas)
    return size[0]


def main():
    os.makedirs(OUT, exist_ok=True)
    measures = horn_frames()
    badges()
    plate_heads()
    openings = borders()
    # The framed portrait: too dark to read at icon sizes, so the welcome
    # window's large logo only.
    # The bull behind empty action buttons: square, opaque, dark.
    slot = load("slot.png")
    write_tga("Slot", resize(np.dstack([slot, np.full(slot.shape[:2], 255.0)]), (64, 64)))
    portrait = load("portrait.png")
    write_tga("Logo", resize(np.dstack([portrait, np.full(portrait.shape[:2], 255.0)]), (256, 256)))
    print("    Wordmark: %d x 128 of 512 x 128" % wordmark())
    write_tga("Backdrop", backdrop())
    for name in METALS:
        m = measures[name]
        print("    %s = { file = \"Horns%s\", width = %d, height = %d, top = %d, bottom = %d, right = %d },"
              % (name.lower(), name, m["width"], m["height"], m["top"], m["bottom"], m["right"]))
    for name in METALS:
        print("    %s = { file = \"Border%s\", opening = %d }," % (name.lower(), name, openings[name]))


main()
