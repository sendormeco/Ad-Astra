"""Verify the menu, launch pad and sky on the fixed 720 by 1600 test emulator."""
import struct
import sys

frame = sys.stdin.buffer.read()
width, height, rgba = struct.unpack_from("<III", frame)
if (width, height, rgba) not in [(720, 1600, 1), (720, 1600, 2)]:
    sys.exit(f"Unexpected display {width} x {height}, format {rgba}")
start = len(frame) - width * height * 4
if start not in (12, 16):
    sys.exit(f"Unexpected screencap header size {start}")


def fraction(box, matches):
    x, y, w, h = box
    pixels = [frame[start + 4*(j*width+i):start + 4*(j*width+i)+3]
              for j in range(y, y+h, 10) for i in range(x, x+w, 10)]
    return sum(matches(*p) for p in pixels) / len(pixels)


button = fraction((90, 1030, 540, 80), lambda r, g, b: r > 225 and 170 < g < 235 and b < 120)
ground = fraction((60, 1090, 600, 220), lambda r, g, b: r < 80 and g > 120 and b < 160)
hud = fraction((80, 60, 420, 120), lambda r, g, b: r < 75 and g < 125 and b < 160)
sky = fraction((80, 540, 560, 480), lambda r, g, b: b > 175 and g > 130 and r < 225)
if sys.argv[1].startswith("11_"):
    valid = button > 0.45 and hud < 0.15
elif sys.argv[1].startswith("12_"):
    valid = ground > 0.60 and hud > 0.25
else:
    valid = ground < 0.15 and hud > 0.25 and sky > 0.30
print(sys.argv[1], "button, ground, HUD, sky", *(round(v, 2) for v in [button, ground, hud, sky]))
sys.exit(0 if valid else 1)
