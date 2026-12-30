#!/usr/bin/env python3
"""Generates Resources/Assets.xcassets (1024x1024 opaque layered midnight-sapphire >_ iOS AppIcon + AccentColor) using Python stdlib only."""
from __future__ import annotations

import json
import math
import os
import struct
import zlib


def _write_json(path: str, payload: dict) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(payload, f, indent=2, ensure_ascii=False)
        f.write("\n")


def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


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


def _rounded_rect_sdf(px: float, py: float, cx: float, cy: float, hx: float, hy: float, r: float) -> float:
    qx = abs(px - cx) - (hx - r)
    qy = abs(py - cy) - (hy - r)
    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r


def _seg_dist(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    dx = bx - ax
    dy = by - ay
    len2 = dx * dx + dy * dy
    if len2 <= 1e-12:
        return math.hypot(px - ax, py - ay)
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / len2))
    return math.hypot(ax + t * dx - px, ay + t * dy - py)


def make_ios_icon_png(size: int = 1024) -> bytes:
    """Renders an opaque 24-bit RGB layered midnight-sapphire iOS AppIcon with >_ terminal glyph."""
    scale = 100.0 / size
    aa = max(1.0 * scale, 0.16)
    stroke_r = 3.7

    col_inner_fill = (7, 13, 29)       # #070D1D deep terminal slate
    col_inner_rim = (96, 165, 250)     # #60A5FA sapphire edge
    col_top_sheen = (147, 197, 253)    # #93C5FD upper radial sheen
    col_chev = (248, 250, 252)         # #F8FAFC crisp white >
    col_under = (56, 189, 248)         # #38BDF8 sky cyan _

    rows = []
    inv_size = 1.0 / size
    hypot = math.hypot
    for y in range(size):
        py = (y + 0.5) * scale
        t_y = (y + 0.5) * inv_size
        row = bytearray([0])
        in_inner_y = 14.0 <= py <= 86.0
        in_glyph_y = 32.0 <= py <= 68.0
        for x in range(size):
            px = (x + 0.5) * scale
            t_x = (x + 0.5) * inv_size

            # Layered midnight-sapphire background (#1D4ED8 -> #172554 -> #0A1022)
            gt = max(0.0, min(1.0, 0.35 * t_x + 0.65 * t_y))
            if gt < 0.5:
                k = gt * 2.0
                bg_r = 29.0 + (23.0 - 29.0) * k
                bg_g = 78.0 + (37.0 - 78.0) * k
                bg_b = 216.0 + (84.0 - 216.0) * k
            else:
                k = (gt - 0.5) * 2.0
                bg_r = 23.0 + (10.0 - 23.0) * k
                bg_g = 37.0 + (16.0 - 37.0) * k
                bg_b = 84.0 + (34.0 - 84.0) * k
            rgb = (bg_r, bg_g, bg_b)

            # Upper-left subtle sapphire aura
            aura = max(0.0, 1.0 - hypot((px - 30.0) / 56.0, (py - 20.0) / 48.0))
            if aura > 0.0:
                rgb = _blend(rgb, col_top_sheen, aura * aura * 0.24)

            if in_inner_y and 12.0 <= px <= 88.0:
                sd = _rounded_rect_sdf(px, py, 50.0, 50.0, 35.0, 33.0, 14.0)
                cov_fill = _cov_from_sdf(sd, aa)
                if cov_fill > 0.0:
                    rgb = _blend(rgb, col_inner_fill, cov_fill * 0.56)
                cov_rim = _cov_from_sdf(abs(sd) - 0.85, aa)
                if cov_rim > 0.0:
                    rgb = _blend(rgb, col_inner_rim, cov_rim * 0.42)

            if in_glyph_y and 23.0 <= px <= 77.0:
                if px <= 52.0:
                    d1 = _seg_dist(px, py, 29.0, 38.0, 46.0, 50.0)
                    d2 = _seg_dist(px, py, 46.0, 50.0, 29.0, 62.0)
                    cov_c = _cov_from_sdf(min(d1, d2) - stroke_r, aa)
                    if cov_c > 0.0:
                        rgb = _blend(rgb, col_chev, cov_c)
                if px >= 47.0 and py >= 56.0:
                    d_u = _seg_dist(px, py, 52.0, 62.0, 71.0, 62.0)
                    cov_u = _cov_from_sdf(d_u - stroke_r, aa)
                    if cov_u > 0.0:
                        rgb = _blend(rgb, col_under, cov_u)

            row.extend((
                max(0, min(255, int(rgb[0] + 0.5))),
                max(0, min(255, int(rgb[1] + 0.5))),
                max(0, min(255, int(rgb[2] + 0.5))),
            ))
        rows.append(bytes(row))

    raw = b"".join(rows)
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
                            "blue": "0xFA",
                            "green": "0x7C",
                            "red": "0x5B",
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
