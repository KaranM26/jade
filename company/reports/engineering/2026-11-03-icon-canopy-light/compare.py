# Usage: python3 -I compare.py <report dir> <design dir>
# Crops the on-device icon from each home-screen shot, scales it and Design's 1024 master to 29/40/60 px,
# writes compare-sheet.png and prints the mean RGB difference inside the icon (corners masked out).
import sys
from PIL import Image, ImageDraw
R, D = sys.argv[1], sys.argv[2]
master = Image.open(f'{D}/png/b-canopy-light-1024.png').convert('RGB')
crops = {  # (file, box in device pixels, mask: 'squircle' approximated by rounded rect, or 'circle')
 'iOS (sim, 3x)': ('ios-home-light.png', (649, 572, 838, 761), 'round'),
 'Android (emu, 2.625x)': ('android-home.png', (333, 985, 492, 1144), 'circle'),
}
def mask(size, kind):
    m = Image.new('L', (size, size), 0); d = ImageDraw.Draw(m)
    if kind == 'circle': d.ellipse((0, 0, size - 1, size - 1), fill=255)
    else: d.rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * 0.225), fill=255)
    return m
sheet = Image.new('RGB', (40 + 3 * 160, 30 + 2 * 2 * 90), (40, 40, 40)); y = 10; dr = ImageDraw.Draw(sheet)
for name, (f, box, kind) in crops.items():
    dev = Image.open(f'{R}/{f}').convert('RGB').crop(box)
    # Android: the layers are mapped so the visible 72/108 tile equals the whole master, so no rescale.
    dr.text((10, y), name + '  (top: device, bottom: master)', fill=(230, 230, 230)); y += 14
    for i, px in enumerate((29, 40, 60)):
        a = dev.resize((px, px), Image.LANCZOS); b = master.resize((px, px), Image.LANCZOS); m = mask(px, kind)
        x = 20 + i * 160; sheet.paste(a, (x, y), m); sheet.paste(b, (x, y + 70), m)
        diff = [abs(p - q) for pa, pb, mm in zip(a.get_flattened_data(), b.get_flattened_data(), m.get_flattened_data()) if mm for p, q in zip(pa, pb)]
        print(f'{name:24s} {px:2d}px  mean |ΔRGB| = {sum(diff) / len(diff):5.1f} / 255')
    y += 160
sheet.save(f'{R}/compare-sheet.png')
