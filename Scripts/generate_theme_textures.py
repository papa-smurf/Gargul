#!/usr/bin/env python3
"""
Generates the 9-slice textures for a Gargul UI theme (fills, rings, icon mask).

Output (grayscale + alpha, so the addon can tint them with SetVertexColor):
    Assets/Textures/Themes/<Theme>/<Set>Fill<r>.tga   32x32, rounded rectangle, slice size r
    Assets/Textures/Themes/<Theme>/<Set>Ring<r>.tga   32x32, outline of that same rectangle
    Assets/Textures/Themes/<Theme>/IconMask.tga       64x64, rounded square used with MaskTexture

Sets (a component picks one with `texture = "<Set>"` in its theme style, the default is Rounded):
    Rounded   flat fill, 1px ring
    Bevel     fill lit from above (bright top, dark bottom), 1px ring lit the same way
    Frame     flat fill, 5px metal border with a dark rim and a soft inner shadow

Usage (no dependencies):
    python Scripts/generate_theme_textures.py <Theme> <radius> [<radius> ...] [--set Rounded] [--corner 3] [--mask-radius 14]

Examples:
    python Scripts/generate_theme_textures.py Obsidian 3 4 6 7 8 10
    python Scripts/generate_theme_textures.py Azeroth 2 3 8 --mask-radius 4
    python Scripts/generate_theme_textures.py Azeroth 2 3 8 --set Bevel --mask-radius 4
    python Scripts/generate_theme_textures.py Azeroth 8 --set Frame --corner 3 --mask-radius 4
    python Scripts/generate_theme_textures.py Retail 2 3 8 --mask-radius 4
    python Scripts/generate_theme_textures.py Retail 2 3 8 --set Bevel --mask-radius 4
    python Scripts/generate_theme_textures.py Retail 8 --set Frame --corner 3 --mask-radius 4

The radii must match the radius tokens of the theme in UI/Themes/<Theme>.lua.
WoW only picks up new texture files after a full client restart.
"""

import argparse
import math
import os
import struct

SIZE = 32
MASK_SIZE = 64
SAMPLES = 4
THEMES_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Assets", "Textures", "Themes")

# Frame border from the outside in: (thickness, luminance, alpha)
FRAME_LAYERS = ((1, .35, 1), (1, .9, 1), (1, 1, 1), (1, .7, 1), (1, .22, 1))
FRAME_SHADOW = 2.0


def clamp(value):
    return max(0.0, min(1.0, value))


def signed_distance(x, y, size, radius):
    """Distance from a point to the edge of a rounded square that fills the texture (negative = inside)."""
    half = size / 2.0
    radius = max(radius, .001)
    qx = abs(x - half) - (half - radius)
    qy = abs(y - half) - (half - radius)

    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - radius


def lit_from_above(y, size, strength):
    return 1.0 - strength * (y / size)


def rounded_fill(x, y, size, corner):
    return 1.0, 1.0 if signed_distance(x, y, size, corner) <= 0 else 0.0


def rounded_ring(x, y, size, corner):
    depth = -signed_distance(x, y, size, corner)

    return 1.0, 1.0 if 0 <= depth < 1 else 0.0


def bevel_fill(x, y, size, corner):
    _, alpha = rounded_fill(x, y, size, corner)

    return lit_from_above(y, size, .5), alpha


def bevel_ring(x, y, size, corner):
    _, alpha = rounded_ring(x, y, size, corner)

    return lit_from_above(y, size, .45), alpha


def frame_ring(x, y, size, corner):
    depth = -signed_distance(x, y, size, corner)

    if depth < 0:
        return 0.0, 0.0

    for thickness, luminance, alpha in FRAME_LAYERS:
        if depth < thickness:
            return luminance * lit_from_above(y, size, .25), alpha

        depth -= thickness

    if depth < FRAME_SHADOW:
        return 0.0, .45 * (1 - depth / FRAME_SHADOW)

    return 0.0, 0.0


SETS = {
    "Rounded": (rounded_fill, rounded_ring),
    "Bevel": (bevel_fill, bevel_ring),
    "Frame": (rounded_fill, frame_ring),
}


def render(size, shader):
    """Supersample the shader per pixel, returns rows of (luminance, alpha) top-down."""
    pixels = []

    for y in range(size):
        row = []

        for x in range(size):
            lit, coverage = 0.0, 0.0

            for sy in range(SAMPLES):
                for sx in range(SAMPLES):
                    luminance, alpha = shader(x + (sx + .5) / SAMPLES, y + (sy + .5) / SAMPLES)
                    lit += luminance * alpha
                    coverage += alpha

            row.append((lit / coverage if coverage else 1.0, coverage / (SAMPLES * SAMPLES)))

        pixels.append(row)

    return pixels


def write_tga(path, pixels):
    """Uncompressed 32 bit TGA, gray pixels with alpha."""
    size = len(pixels)
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 8)
    data = bytearray()

    for row in reversed(pixels):  # TGA stores rows bottom-up
        for luminance, alpha in row:
            gray = int(round(clamp(luminance) * 255))
            data += bytes((gray, gray, gray, int(round(clamp(alpha) * 255))))  # BGRA

    with open(path, "wb") as handle:
        handle.write(header + bytes(data))


def main():
    parser = argparse.ArgumentParser(description="Generate 9-slice textures for a Gargul UI theme")
    parser.add_argument("theme", help="Theme name, e.g. Obsidian")
    parser.add_argument("radii", nargs="+", type=int, help="Slice sizes in pixels (max %d)" % (SIZE // 2))
    parser.add_argument("--set", default="Rounded", choices=sorted(SETS), help="Texture set to generate")
    parser.add_argument("--corner", type=float, help="Visible corner radius, defaults to the slice size")
    parser.add_argument("--mask-radius", type=int, default=14, help="Corner radius of the 64x64 icon mask")
    args = parser.parse_args()

    output = os.path.join(THEMES_PATH, args.theme)
    os.makedirs(output, exist_ok=True)
    fill, ring = SETS[args.set]

    for radius in args.radii:
        if radius < 1 or radius > SIZE // 2:
            parser.error("radius %d is out of range (1-%d)" % (radius, SIZE // 2))

        corner = min(args.corner if args.corner is not None else radius, radius)

        write_tga(
            os.path.join(output, "%sFill%d.tga" % (args.set, radius)),
            render(SIZE, lambda x, y, c=corner: fill(x, y, SIZE, c)),
        )
        write_tga(
            os.path.join(output, "%sRing%d.tga" % (args.set, radius)),
            render(SIZE, lambda x, y, c=corner: ring(x, y, SIZE, c)),
        )

    write_tga(
        os.path.join(output, "IconMask.tga"),
        render(MASK_SIZE, lambda x, y: rounded_fill(x, y, MASK_SIZE, args.mask_radius)),
    )

    print("Wrote %s textures to %s" % (args.set, os.path.normpath(output)))


if __name__ == "__main__":
    main()
