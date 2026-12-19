# Regenerate: pip install cairocffi && python3 scripts/render_icon.py NotchIsland/Resources/Assets.xcassets/AppIcon.appiconset
"""Draws the Notch Island app icon at any size, following Apple's macOS
icon grid: an 824 pt rounded square centred on a 1024 pt canvas, with a
soft shadow. The picture is the product itself: a black island hanging
from the top edge of a screen, with album art and a waveform inside."""
import math, sys
import cairocffi as cairo

def rounded_rect(ctx, x, y, w, h, r):
    ctx.new_sub_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    ctx.close_path()

def hex_rgb(h, a=1.0):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (a,)

def draw(size, path):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(surface)
    ctx.scale(size / 1024, size / 1024)

    X, Y, W, R = 100, 100, 824, 185

    # Soft drop shadow (stacked translucent layers; Apple's grid uses ~28 pt blur, 12 pt down).
    for i in range(24, 0, -1):
        grow = i * 1.1
        rounded_rect(ctx, X - grow / 2, Y + 14 - grow / 2, W + grow, W + grow, R + grow / 2)
        ctx.set_source_rgba(0, 0, 0, 0.006)
        ctx.fill()

    # Body: the "screen", a dusk gradient (deep indigo to the Claude coral).
    rounded_rect(ctx, X, Y, W, W, R)
    ctx.save()
    ctx.clip()
    grad = cairo.LinearGradient(0, Y, 0, Y + W)
    grad.add_color_stop_rgba(0.00, *hex_rgb("#17122B"))
    grad.add_color_stop_rgba(0.45, *hex_rgb("#4A2468"))
    grad.add_color_stop_rgba(0.80, *hex_rgb("#C2507A"))
    grad.add_color_stop_rgba(1.00, *hex_rgb("#F2915F"))
    ctx.set_source(grad)
    ctx.paint()

    # Glow under the island, so it reads as lit from below.
    glow = cairo.RadialGradient(512, 330, 10, 512, 330, 420)
    glow.add_color_stop_rgba(0, 1, 0.55, 0.75, 0.30)
    glow.add_color_stop_rgba(1, 1, 0.55, 0.75, 0.0)
    ctx.set_source(glow)
    ctx.paint()

    # The island: solid black, attached to the top edge, concave shoulders.
    iw, ih, s, br = 600, 236, 34, 96
    left = 512 - iw / 2
    top = Y
    ctx.new_path()
    ctx.move_to(left - s, top)
    ctx.curve_to(left - s * 0.35, top, left, top + s * 0.35, left, top + s)      # left shoulder
    ctx.line_to(left, top + ih - br)
    ctx.arc_negative(left + br, top + ih - br, br, math.pi, math.pi / 2)          # bottom-left
    ctx.line_to(left + iw - br, top + ih)
    ctx.arc_negative(left + iw - br, top + ih - br, br, math.pi / 2, 0)           # bottom-right
    ctx.line_to(left + iw, top + s)
    ctx.curve_to(left + iw, top + s * 0.35, left + iw + s * 0.35, top, left + iw + s, top)  # right shoulder
    ctx.close_path()
    ctx.set_source_rgba(0, 0, 0, 1)
    ctx.fill()

    # Inside the island: album art on the left, waveform on the right.
    cy = top + ih * 0.56
    art = 120
    ax, ay = left + 64, cy - art / 2
    rounded_rect(ctx, ax, ay, art, art, 30)
    ag = cairo.LinearGradient(ax, ay, ax + art, ay + art)
    ag.add_color_stop_rgba(0, *hex_rgb("#FFB27A"))
    ag.add_color_stop_rgba(1, *hex_rgb("#FF5F8F"))
    ctx.set_source(ag)
    ctx.fill()

    bars = [0.38, 0.72, 1.0, 0.58, 0.84, 0.46]
    bw, gap, maxh = 20, 15, 118
    bx = left + iw - 64 - (len(bars) * bw + (len(bars) - 1) * gap)
    for i, frac in enumerate(bars):
        h = maxh * frac
        rounded_rect(ctx, bx + i * (bw + gap), cy - h / 2, bw, h, bw / 2)
        ctx.set_source_rgba(*hex_rgb("#FF6B9A"))
        ctx.fill()

    ctx.restore()

    # Fine inner highlight on the body edge.
    rounded_rect(ctx, X + 1.5, Y + 1.5, W - 3, W - 3, R - 1.5)
    ctx.set_source_rgba(1, 1, 1, 0.10)
    ctx.set_line_width(3)
    ctx.stroke()

    surface.write_to_png(path)

if __name__ == "__main__":
    out = sys.argv[1]
    import json, os
    os.makedirs(out, exist_ok=True)
    images = []
    for pt in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            px = pt * scale
            name = f"icon_{pt}x{pt}{'@2x' if scale == 2 else ''}.png"
            draw(px, os.path.join(out, name))
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{pt}x{pt}"})
    with open(os.path.join(out, "Contents.json"), "w") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
    draw(1024, os.path.join(os.path.dirname(out.rstrip('/')), "..", "preview-1024.png"))
