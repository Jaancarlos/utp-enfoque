"""Build Android launcher resources from the existing editable logo vector.

Only Pillow is required. Curves from this SVG are sampled at high resolution
before downsampling; the adaptive Android layers retain the original paths.
"""
from pathlib import Path
import re
import xml.etree.ElementTree as ET
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / 'android/app/src/main/res'
BRAND = '#C8102E'
PATHS = [element.attrib['d'] for element in ET.parse(
    ROOT / 'assets/icons/home_birretevectoreditable.svg'
).iter() if element.tag.endswith('}path')]


def outline(data):
    tokens = re.findall(r'[A-Za-z]|[-+]?(?:\d*\.\d+|\d+\.?\d*)(?:[eE][-+]?\d+)?', data)
    points, index, command, current = [], 0, None, (0, 0)
    while index < len(tokens):
        if tokens[index].isalpha():
            command = tokens[index]
            index += 1
        if command == 'Z':
            points.append(points[0])
            command = None
            continue
        count = {'M': 2, 'L': 2, 'C': 6, 'H': 1, 'V': 1}[command]
        values = list(map(float, tokens[index:index + count]))
        index += count
        if command == 'C':
            start, control1, control2, end = current, values[:2], values[2:4], values[4:]
            for step in range(1, 65):
                t = step / 64
                points.append(tuple((1-t)**3 * start[k] + 3*(1-t)**2*t*control1[k]
                                    + 3*(1-t)*t*t*control2[k] + t**3*end[k] for k in (0, 1)))
            current = tuple(end)
        else:
            current = (current[0], values[0]) if command == 'V' else (values[0], current[1]) if command == 'H' else tuple(values)
            points.append(current)
            if command == 'M':
                command = 'L'
    return points


def render(size, shape='rounded', themed=False):
    scale = 6
    image = Image.new('RGBA', (size * scale, size * scale))
    draw = ImageDraw.Draw(image)
    bounds = (0, 0, size * scale - 1, size * scale - 1)
    fill = '#D4E7D4' if themed else BRAND
    if shape == 'circle':
        draw.ellipse(bounds, fill=fill)
    elif shape == 'square':
        draw.rectangle(bounds, fill=fill)
    else:
        draw.rounded_rectangle(bounds, radius=size * scale * .22, fill=fill)
    # Match the visual size of the adaptive mark after Android's 72dp mask.
    mark_width = size * .76
    factor = mark_width / 44.72
    x, y = (size - mark_width) / 2, (size - 32.68 * factor) / 2
    for index, data in enumerate(PATHS):
        color = '#173A2D' if themed else '#FFBAC4' if index == 3 else '#FFFFFF'
        draw.polygon([((x + px * factor) * scale, (y + py * factor) * scale)
                      for px, py in outline(data)], fill=color)
    return image.resize((size, size), Image.Resampling.LANCZOS)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding='utf-8')


def vector(monochrome=False):
    factor = 56 / 44.72
    x, y = (108 - 56) / 2, (108 - 32.68 * factor) / 2
    paths = '\n'.join(f'        <path android:fillColor="{"#FFBAC4" if i == 3 and not monochrome else "#FFFFFF"}" android:pathData="{data}" />'
                      for i, data in enumerate(PATHS))
    return f'''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <group android:scaleX="{factor:.8f}" android:scaleY="{factor:.8f}"
        android:translateX="{x:.8f}" android:translateY="{y:.8f}">
{paths}
    </group>
</vector>
'''


def main():
    for density, size in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
        target = RES / f'mipmap-{density}'
        target.mkdir(parents=True, exist_ok=True)
        render(size).save(target / 'ic_launcher.png')
        render(size, 'circle').save(target / 'ic_launcher_round.png')
    write(RES / 'drawable/ic_launcher_foreground.xml', vector())
    write(RES / 'drawable/ic_launcher_monochrome.xml', vector(monochrome=True))
    write(RES / 'values/launcher_colors.xml', f'<resources>\n    <color name="enfoque_launcher_background">{BRAND}</color>\n</resources>\n')
    for api in (26, 33):
        monochrome = '\n    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />' if api == 33 else ''
        adaptive = f'''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/enfoque_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />{monochrome}
</adaptive-icon>
'''
        for name in ('ic_launcher', 'ic_launcher_round'):
            write(RES / f'mipmap-anydpi-v{api}/{name}.xml', adaptive)
    factor = 80 / 44.72
    paths = ''.join(f'<path fill="{"#FFBAC4" if i == 3 else "white"}" d="{data}"/>' for i, data in enumerate(PATHS))
    write(ROOT / 'assets/branding/app_icon.svg', f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108"><rect width="108" height="108" fill="{BRAND}"/><g transform="translate(14 {(108 - 32.68 * factor) / 2}) scale({factor})">{paths}</g></svg>\n')
    evidence = ROOT / 'evidence'
    evidence.mkdir(exist_ok=True)
    render(256).save(evidence / 'app-icon-0.1.12.png')
    preview = Image.new('RGB', (800, 250), '#F7F8FA')
    draw = ImageDraw.Draw(preview)
    font = ImageFont.truetype(str(ROOT / 'assets/fonts/PlusJakartaSans.ttf'), 16)
    for i, (shape, themed, label) in enumerate([
        ('rounded', False, 'Clásico'), ('square', False, 'Cuadrado'),
        ('circle', False, 'Circular'), ('circle', True, 'Tema · ejemplo')
    ]):
        icon = render(152, shape, themed)
        preview.paste(icon, (i * 200 + 24, 28), icon)
        draw.text((i * 200 + 100, 210), label, fill='#0F172A', font=font, anchor='mm')
    preview.save(evidence / 'launcher-variants-0.1.12.png')
    print('Built 10 PNGs, adaptive and monochrome vectors, source SVG and previews.')


if __name__ == '__main__':
    main()
