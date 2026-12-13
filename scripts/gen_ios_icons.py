#!/usr/bin/env python3
"""Generates Resources/Assets.xcassets (1024x1024 opaque Jade Ice wavy >_ iOS AppIcon + AccentColor) using Python stdlib only."""
from __future__ import annotations

import json
import math
import os
import struct
import zlib

# Exact 0..100 vector paths matching Desktop & Android 1001SSH brand icon:
# Outer wavy rounded quadrilateral
OUTER_CUBICS = (
    ((27.0, 15.0), (42.0, 11.0), (58.0, 19.0), (74.0, 15.0)),
    ((74.0, 15.0), (84.0, 13.0), (89.0, 20.0), (87.0, 31.0)),
    ((87.0, 31.0), (84.0, 46.0), (90.0, 59.0), (86.0, 73.0)),
    ((86.0, 73.0), (84.0, 83.0), (77.0, 88.0), (66.0, 86.0)),
    ((66.0, 86.0), (52.0, 83.0), (39.0, 89.0), (25.0, 85.0)),
    ((25.0, 85.0), (15.0, 83.0), (11.0, 76.0), (13.0, 65.0)),
    ((13.0, 65.0), (16.0, 51.0), (10.0, 38.0), (14.0, 26.0)),
    ((14.0, 26.0), (16.0, 18.0), (20.0, 16.0), (27.0, 15.0)),
)

# Inner > prompt
CHEVRON_QUADS = (
    ((31.0, 39.0), (41.0, 45.0), (48.0, 51.0)),
    ((48.0, 51.0), (40.0, 57.0), (31.0, 64.0)),
)

# Inner _ underscore
UNDERSCORE_QUADS = (
    ((54.0, 64.0), (62.0, 62.5), (70.0, 64.5)),
)


def _write_json(path: str, payload: dict) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(payload, f, indent=2, ensure_ascii=False)
        f.write("\n")


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


def _sample_cubic(p0, p1, p2, p3, steps: int = 24):
    pts = []
    for i in range(steps):
        t = i / steps
        mt = 1.0 - t
        mt2 = mt * mt
        t2 = t * t
        a = mt2 * mt
        b = 3.0 * mt2 * t
        c = 3.0 * mt * t2
        d = t2 * t
        pts.append((
            a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0],
            a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1],
        ))
    return pts


def _sample_quad_chain(quads, steps: int = 18):
    pts = []
    for idx, (p0, p1, p2) in enumerate(quads):
        start = 0 if idx == 0 else 1
        for i in range(start, steps + 1):
            t = i / steps
            mt = 1.0 - t
            pts.append((
                mt * mt * p0[0] + 2.0 * mt * t * p1[0] + t * t * p2[0],
                mt * mt * p0[1] + 2.0 * mt * t * p1[1] + t * t * p2[1],
            ))
    return pts


def _build_segments(pts, closed: bool):
    segs = []
    n = len(pts)
    limit = n if closed else n - 1
    for i in range(limit):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % n]
        dx = bx - ax
        dy = by - ay
        len2 = dx * dx + dy * dy
        if len2 <= 1e-12:
            continue
        segs.append((ax, ay, bx, by, dx, dy, 1.0 / len2, min(ax, bx), max(ax, bx), min(ay, by), max(ay, by)))
    return segs


def _min_dist_segs(px: float, py: float, segs, pad: float) -> float:
    best2 = 1e18
    for ax, ay, bx, by, dx, dy, inv_len2, minx, maxx, miny, maxy in segs:
        if px < minx - pad or px > maxx + pad or py < miny - pad or py > maxy + pad:
            continue
        t = ((px - ax) * dx + (py - ay) * dy) * inv_len2
        if t < 0.0:
            t = 0.0
        elif t > 1.0:
            t = 1.0
        cx = ax + t * dx - px
        cy = ay + t * dy - py
        d2 = cx * cx + cy * cy
        if d2 < best2:
            best2 = d2
    return math.sqrt(best2)


def _blend(dst: tuple[float, float, float], src: tuple[int, int, int], cov: float) -> tuple[float, float, float]:
    if cov <= 0.0:
        return dst
    if cov >= 1.0:
        return float(src[0]), float(src[1]), float(src[2])
    inv = 1.0 - cov
    return (
        dst[0] * inv + src[0] * cov,
        dst[1] * inv + src[1] * cov,
        dst[2] * inv + src[2] * cov,
    )


def _cov_from_sdf(sdf: float, aa: float) -> float:
    if sdf <= -aa:
        return 1.0
    if sdf >= aa:
        return 0.0
    return 0.5 - sdf / (2.0 * aa)


def make_ios_icon_png(size: int = 1024) -> bytes:
    """Renders an opaque 24-bit RGB frosted Jade Ice iOS AppIcon with wavy rounded squircle and >_ glyph."""
    outer_pts = []
    for cub in OUTER_CUBICS:
        outer_pts.extend(_sample_cubic(*cub, steps=20))
    outer_segs = _build_segments(outer_pts, closed=True)
    chev_segs = _build_segments(_sample_quad_chain(CHEVRON_QUADS, steps=16), closed=False)
    under_segs = _build_segments(_sample_quad_chain(UNDERSCORE_QUADS, steps=12), closed=False)

    # Slight inset inside 0..100 design space so iOS squircle mask preserves the entire wavy contour
    design_span = 100.0 / 0.86
    design_offset = (design_span - 100.0) * 0.5
    scale = design_span / size
    aa = max(1.0 * scale, 0.25)
    stroke_r = 4.25

    col_fill = (225, 233, 235)      # #E1E9EB frosted jade-ice fill
    col_stroke = (26, 110, 114)     # #1A6E72 glacier jade
    col_chev = (19, 32, 36)         # #132024 obsidian-jade ink
    col_under = (26, 110, 114)      # #1A6E72 glacier jade

    outer_pad = stroke_r + aa + 1.0
    glyph_pad = stroke_r + aa + 1.0

    rows = []
    hypot = math.hypot
    inv_size = 1.0 / size
    for y in range(size):
        py = (y + 0.5) * scale - design_offset
        t_y = (y + 0.5) * inv_size
        row = bytearray([0])

        crossings = []
        n = len(outer_pts)
        j = n - 1
        for i in range(n):
            xi, yi = outer_pts[i]
            xj, yj = outer_pts[j]
            if (yi > py) != (yj > py):
                crossings.append((xj - xi) * (py - yi) / (yj - yi) + xi)
            j = i
        crossings.sort()

        in_outer_y = 7.0 <= py <= 93.0
        in_glyph_y = 32.0 <= py <= 72.0
        mist_y = (t_y * 100.0 - 24.0) * 0.017

        for x in range(size):
            px = (x + 0.5) * scale - design_offset
            t_x = (x + 0.5) * inv_size

            # Full-bleed frosted jade-ice gradient background (#D7E1E3 -> #BCCAD0)
            grad_t = max(0.0, min(1.0, 0.55 * t_x + 0.45 * t_y))
            bg_r = 215.0 + (188.0 - 215.0) * grad_t
            bg_g = 225.0 + (202.0 - 225.0) * grad_t
            bg_b = 227.0 + (208.0 - 227.0) * grad_t
            mist = max(0.0, 1.0 - hypot((t_x * 100.0 - 28.0) * 0.017, mist_y))
            if mist > 0.0:
                bg_r = min(240.0, bg_r + mist * 12.0)
                bg_g = min(245.0, bg_g + mist * 12.0)
                bg_b = min(246.0, bg_b + mist * 10.0)
            rgb = (bg_r, bg_g, bg_b)

            if in_outer_y and 6.0 <= px <= 94.0:
                d_edge = _min_dist_segs(px, py, outer_segs, outer_pad)
                inside = False
                for cx_val in crossings:
                    if px < cx_val:
                        break
                    inside = not inside

                signed_fill = -d_edge if inside else d_edge
                cov_fill = _cov_from_sdf(signed_fill, aa)
                if cov_fill > 0.0:
                    rgb = _blend(rgb, col_fill, cov_fill * 0.88)

                if d_edge <= outer_pad:
                    cov_stroke = _cov_from_sdf(d_edge - stroke_r, aa)
                    if cov_stroke > 0.0:
                        rgb = _blend(rgb, col_stroke, cov_stroke)

                if in_glyph_y and 24.0 <= px <= 78.0:
                    if px <= 56.0:
                        d_chev = _min_dist_segs(px, py, chev_segs, glyph_pad)
                        cov_chev = _cov_from_sdf(d_chev - stroke_r, aa)
                        if cov_chev > 0.0:
                            rgb = _blend(rgb, col_chev, cov_chev)
                    if px >= 47.0 and py >= 55.0:
                        d_under = _min_dist_segs(px, py, under_segs, glyph_pad)
                        cov_under = _cov_from_sdf(d_under - stroke_r, aa)
                        if cov_under > 0.0:
                            rgb = _blend(rgb, col_under, cov_under)

            row.extend((
                max(0, min(255, int(rgb[0] + 0.5))),
                max(0, min(255, int(rgb[1] + 0.5))),
                max(0, min(255, int(rgb[2] + 0.5))),
            ))
        rows.append(bytes(row))

    raw = b"".join(rows)
    # Color type 2 = 8-bit TrueColor RGB (opaque — required by iOS actool without alpha warnings)
    ihdr = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", zlib.compress(raw, 6))
        + _png_chunk(b"IEND", b"")
    )


def main() -> None:
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    xcassets = os.path.join(root, "Resources", "Assets.xcassets")
    appicon_dir = os.path.join(xcassets, "AppIcon.appiconset")
    accent_dir = os.path.join(xcassets, "AccentColor.colorset")

    _write_json(
        os.path.join(xcassets, "Contents.json"),
        {"info": {"author": "xcode", "version": 1}},
    )
    _write_json(
        os.path.join(appicon_dir, "Contents.json"),
        {
            "images": [
                {
                    "filename": "AppIcon-1024.png",
                    "idiom": "universal",
                    "platform": "ios",
                    "size": "1024x1024",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )
    _write_json(
        os.path.join(accent_dir, "Contents.json"),
        {
            "colors": [
                {
                    "color": {
                        "color-space": "srgb",
                        "components": {
                            "alpha": "1.000",
                            "blue": "0x72",
                            "green": "0x6E",
                            "red": "0x1A",
                        },
                    },
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
    )

    icon_path = os.path.join(appicon_dir, "AppIcon-1024.png")
    png_bytes = make_ios_icon_png(1024)
    with open(icon_path, "wb") as f:
        f.write(png_bytes)
    print(f"Generated {icon_path} ({len(png_bytes)} bytes) and Assets.xcassets JSON catalogs.")


if __name__ == "__main__":
    main()
