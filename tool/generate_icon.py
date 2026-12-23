"""Writes the Android launcher icon. Run from the project root:

    python tool/generate_icon.py

Needs Pillow. All shapes are in Android's 108x108 adaptive-icon space and stay
inside the central circle of radius 33 that every launcher mask keeps visible.
"""
from pathlib import Path

from PIL import Image, ImageDraw

RES = Path('android/app/src/main/res')
TOP, BOTTOM = (0x12, 0xB8, 0x78), (0x0A, 0x4F, 0x55)
WHITE, GOLD = '#FFFFFF', '#FFC94D'

# (left, top, right, bottom, corner radius, colour). A circle is a square whose
# corner radius is half its side.
SHAPES = [
    (31.5, 56, 42.5, 74, 3.5, WHITE),
    (48.5, 46, 59.5, 74, 3.5, WHITE),
    (65.5, 34, 76.5, 74, 3.5, WHITE),
    (31, 34, 45, 48, 7, GOLD),
]


def path(l, t, r, b, rad):
    return (f'M{l + rad},{t} H{r - rad} A{rad},{rad} 0 0 1 {r},{t + rad} '
            f'V{b - rad} A{rad},{rad} 0 0 1 {r - rad},{b} H{l + rad} '
            f'A{rad},{rad} 0 0 1 {l},{b - rad} V{t + rad} '
            f'A{rad},{rad} 0 0 1 {l + rad},{t} Z')


def vector(colour=None):
    paths = ''.join(
        f'    <path android:fillColor="{colour or c}"\n'
        f'        android:pathData="{path(l, t, r, b, rad)}" />\n'
        for l, t, r, b, rad, c in SHAPES)
    return ('<?xml version="1.0" encoding="utf-8"?>\n'
            '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            '    android:width="108dp" android:height="108dp"\n'
            '    android:viewportWidth="108" android:viewportHeight="108">\n'
            f'{paths}</vector>\n')


def raster(size, shape):
    """A flat icon showing the middle 72 units, as a launcher would crop it."""
    big = 2048
    scale = big / 72
    ramp = Image.new('RGB', (1, big))
    for y in range(big):
        k = y / (big - 1)
        ramp.putpixel((0, y), tuple(
            round(a + (b - a) * k) for a, b in zip(TOP, BOTTOM)))
    image = ramp.resize((big, big)).convert('RGBA')
    draw = ImageDraw.Draw(image)
    for l, t, r, b, rad, colour in SHAPES:
        draw.rounded_rectangle(
            [(v - 18) * scale for v in (l, t, r, b)], rad * scale, fill=colour)
    if shape != 'full':
        mask = Image.new('L', (big, big), 0)
        inset = big // 24
        ImageDraw.Draw(mask).rounded_rectangle(
            [inset, inset, big - inset, big - inset], big // 5, fill=255)
        image.putalpha(mask)
    return image.resize((size, size), Image.LANCZOS)


def write(relative, text):
    target = RES / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding='utf-8')


def hexes(c):
    return '#%02X%02X%02X' % c


write('drawable/ic_launcher_foreground.xml', vector())
write('drawable/ic_launcher_monochrome.xml', vector(WHITE))
write('drawable/ic_launcher_background.xml', f'''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android">
    <gradient android:angle="270"
        android:startColor="{hexes(TOP)}" android:endColor="{hexes(BOTTOM)}" />
</shape>
''')
write('mipmap-anydpi-v26/ic_launcher.xml', '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
''')
for name, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96,
                   'xxhdpi': 144, 'xxxhdpi': 192}.items():
    raster(size, 'rounded').save(RES / f'mipmap-{name}' / 'ic_launcher.png')
Path('docs').mkdir(exist_ok=True)
raster(512, 'full').save('docs/icon-512.png')
