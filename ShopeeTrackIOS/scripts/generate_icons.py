#!/usr/bin/env python3
"""Generate pure-Python PNG app icons (1024x1024 and web icons) without external dependencies."""
import os
import struct
import zlib
import math

def write_png(path: str, width: int, height: int, rgba_bytes: bytes) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter type 0 (None)
        raw.extend(rgba_bytes[y * stride : (y + 1) * stride])

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)

def render_icon(size: int) -> bytes:
    buf = bytearray(size * size * 4)
    cx_center = size / 2.0
    cy_center = size / 2.0
    for y in range(size):
        ny = y / float(size)
        # Shopee orange-red gradient (#EE4D2D -> #FF7337)
        bg_r = int(238 + (255 - 238) * (1.0 - ny))
        bg_g = int(62 + (115 - 62) * (1.0 - ny))
        bg_b = int(38 + (55 - 38) * (1.0 - ny))
        for x in range(size):
            nx = x / float(size)
            r, g, b = bg_r, bg_g, bg_b

            # Subtle radial glow near top-left
            dx_glow = nx - 0.28
            dy_glow = ny - 0.22
            d_glow = math.sqrt(dx_glow * dx_glow + dy_glow * dy_glow)
            if d_glow < 0.55:
                boost = (0.55 - d_glow) * 42.0
                r = min(255, int(r + boost))
                g = min(255, int(g + boost * 0.8))
                b = min(255, int(b + boost * 0.5))

            # Draw clean isometric parcel box + route timeline nodes in white
            # Outer rounded white card badge in center
            bx = abs(nx - 0.5)
            by = abs(ny - 0.5)
            in_box = False
            # Parcel silhouette (0.24..0.76, 0.26..0.74)
            if 0.23 <= nx <= 0.77 and 0.28 <= ny <= 0.76:
                # Rounded corners
                rad = 0.08
                ix = max(0.0, abs(nx - 0.5) - (0.27 - rad))
                iy = max(0.0, abs(ny - 0.52) - (0.24 - rad))
                if ix * ix + iy * iy <= rad * rad:
                    in_box = True

            # Handle / bag arch on top (Shopee bag + parcel hybrid)
            arch_dx = nx - 0.5
            arch_dy = ny - 0.28
            arch_dist = math.sqrt(arch_dx * arch_dx + arch_dy * arch_dy)
            in_arch = (ny <= 0.29) and (0.105 <= arch_dist <= 0.155)

            if in_box or in_arch:
                r, g, b = 255, 255, 255

                if in_box:
                    # Cutout route timeline inside the white parcel card in Shopee orange
                    # Vertical route line at nx = 0.37, ny in 0.39..0.66
                    on_line = (0.358 <= nx <= 0.386) and (0.39 <= ny <= 0.66)
                    # Three route checkpoints + horizontal detail bars
                    node_ys = [0.40, 0.525, 0.65]
                    on_node = False
                    on_bar = False
                    for idx, cy_n in enumerate(node_ys):
                        nd = math.sqrt((nx - 0.372) ** 2 + (ny - cy_n) ** 2)
                        if nd <= 0.036:
                            on_node = True
                        bar_end = 0.68 if idx == 0 else (0.63 if idx == 1 else 0.58)
                        if 0.44 <= nx <= bar_end and abs(ny - cy_n) <= 0.020:
                            on_bar = True

                    if on_line or on_node or on_bar:
                        r, g, b = 238, 77, 45

            off = (y * size + x) * 4
            buf[off] = r
            buf[off + 1] = g
            buf[off + 2] = b
            buf[off + 3] = 255
    return bytes(buf)

def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ios_icon_dir = os.path.join(root, "ios", "ShopeeTrack", "Assets.xcassets", "AppIcon.appiconset")
    web_icon_dir = os.path.join(root, "server", "public", "icons")

    # Generate 1024x1024 for Xcode Universal iOS 16+ Single-Size AppIcon
    print("Rendering 1024x1024 iOS AppIcon...")
    write_png(os.path.join(ios_icon_dir, "AppIcon-1024.png"), 1024, 1024, render_icon(1024))

    # Generate 180x180 and 512x512 for iOS WebClip (.mobileconfig) & PWA
    print("Rendering 180x180 & 512x512 WebClip icons...")
    write_png(os.path.join(web_icon_dir, "icon-180.png"), 180, 180, render_icon(180))
    write_png(os.path.join(web_icon_dir, "icon-512.png"), 512, 512, render_icon(512))
    print("Icons generated successfully.")

if __name__ == "__main__":
    main()
