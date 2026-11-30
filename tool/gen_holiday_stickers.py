#!/usr/bin/env python3
"""מדבקות לחגים שאין להן מדבקה בחבילת Fluent 3D: נבנות בקוד באותו סגנון.
הצבעים נלקחים מהמדבקות הקיימות (אבן מהמצבה, עץ מהבול, ירוק מהעשב, בצק מהפיתה,
להבה מהנר), ועל כל צורה: מעבר צבע, הצללה פנימית (בבל) וברק עדין משמאל-למעלה.
שימוש: python3 tool/gen_holiday_stickers.py <תיקיית מדבקות fluent> <יעד>
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 4  # רינדור פי 4 ואז הקטנה - קצוות חלקים
N = 192 * S


def hexc(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(4))


def shade(mask, top, bottom, bevel=6, light=0.55, dark=0.35, angle_box=None):
    """צורה תלת-ממדית: מעבר צבע אנכי + בבל (אור משמאל-למעלה, צל מימין-למטה)."""
    bb = angle_box or mask.getbbox()
    grad = Image.new('RGBA', (N, N))
    d = ImageDraw.Draw(grad)
    y0, y1 = bb[1], bb[3]
    for y in range(N):
        t = min(1, max(0, (y - y0) / max(1, y1 - y0)))
        d.line((0, y, N, y), fill=mix(top, bottom, t))
    grad.putalpha(mask)
    blur = mask.filter(ImageFilter.GaussianBlur(bevel * S))
    o = int(bevel * S * 0.5)
    hi = ImageChops.subtract(blur, ImageChops.offset(blur, o, o))
    lo = ImageChops.subtract(blur, ImageChops.offset(blur, -o, -o))
    w = Image.new('RGBA', (N, N), (255, 255, 255, 0))
    w.putalpha(ImageChops.multiply(hi.point(lambda v: min(255, int(v * 3 * light))), mask))
    k = Image.new('RGBA', (N, N), (60, 30, 20, 0))
    k.putalpha(ImageChops.multiply(lo.point(lambda v: min(255, int(v * 3 * dark))), mask))
    grad.alpha_composite(k)
    grad.alpha_composite(w)
    return grad


def gloss(mask, box, strength=70):
    """ברק רך בפינה השמאלית-עליונה של הצורה."""
    x0, y0, x1, y1 = box
    g = Image.new('L', (N, N), 0)
    ImageDraw.Draw(g).ellipse((x0, y0, x0 + (x1 - x0) * 0.55, y0 + (y1 - y0) * 0.45), fill=strength)
    g = ImageChops.multiply(g.filter(ImageFilter.GaussianBlur(10 * S)), mask)
    w = Image.new('RGBA', (N, N), (255, 255, 255, 0))
    w.putalpha(g)
    return w


def m():
    return Image.new('L', (N, N), 0)


def p(v):
    return int(v * S)


def flame(img, cx, base_y, h):
    """להבה קטנה בצבעי הנר של Fluent."""
    mk = m()
    d = ImageDraw.Draw(mk)
    w = h * 0.55
    d.ellipse((cx - w / 2, base_y - h * 0.62, cx + w / 2, base_y), fill=255)
    d.polygon([(cx - w * 0.42, base_y - h * 0.42), (cx, base_y - h), (cx + w * 0.42, base_y - h * 0.42)], fill=255)
    mk = mk.filter(ImageFilter.GaussianBlur(S * 0.6))
    img.alpha_composite(shade(mk, hexc('#FFD25C'), hexc('#FF8A2B'), bevel=2, light=0.9, dark=0.1))
    core = m()
    ImageDraw.Draw(core).ellipse((cx - w * 0.2, base_y - h * 0.4, cx + w * 0.2, base_y - h * 0.05), fill=200)
    c = Image.new('RGBA', (N, N), (255, 250, 220, 0))
    c.putalpha(core.filter(ImageFilter.GaussianBlur(S)))
    img.alpha_composite(c)


def tablets():
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    for x0 in (p(14), p(100)):
        w, h = p(78), p(150)
        y0 = p(22)
        mk = m()
        d = ImageDraw.Draw(mk)
        d.ellipse((x0, y0, x0 + w, y0 + w), fill=255)
        d.rounded_rectangle((x0, y0 + w // 2, x0 + w, y0 + h), radius=p(14), fill=255)
        img.alpha_composite(shade(mk, hexc('#D6D5DC'), hexc('#A3A1AD'), bevel=7))
        lines = Image.new('RGBA', (N, N), (0, 0, 0, 0))
        dl = ImageDraw.Draw(lines)
        for i in range(5):
            y = y0 + p(52) + i * p(19)
            dl.rounded_rectangle((x0 + p(14), y, x0 + w - p(14), y + p(6)), radius=p(3), fill=hexc('#8E8C99'))
            dl.rounded_rectangle((x0 + p(14), y + p(5), x0 + w - p(14), y + p(7)), radius=p(1), fill=hexc('#E4E3EA'))
        img.alpha_composite(lines)
        img.alpha_composite(gloss(mk, (x0, y0, x0 + w, y0 + h), 90))
    return img


def matzah():
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    box = (p(14), p(22), p(178), p(170))
    mk = m()
    ImageDraw.Draw(mk).rounded_rectangle(box, radius=p(16), fill=255)
    mk = mk.rotate(-6, resample=Image.BICUBIC, center=(N // 2, N // 2))
    img.alpha_composite(shade(mk, hexc('#FFE2BE'), hexc('#F2B98A'), bevel=8))
    dots = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(dots)
    for r in range(6):
        y = p(40) + r * p(22)
        for c in range(9):
            x = p(30) + c * p(17)
            d.ellipse((x, y, x + p(4.5), y + p(4.5)), fill=hexc('#B7754A', 220))
    for i, (x, y, l) in enumerate([(40, 60, 70), (90, 110, 60), (60, 140, 50)]):
        d.rounded_rectangle((p(x), p(y), p(x + l), p(y + 7)), radius=p(3), fill=hexc('#D99460', 150))
    dots = dots.rotate(-6, resample=Image.BICUBIC, center=(N // 2, N // 2))
    dots.putalpha(ImageChops.multiply(dots.split()[3], mk))
    img.alpha_composite(dots)
    img.alpha_composite(gloss(mk, box, 70))
    return img


def sukkah():
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    # קירות עץ
    wall = m()
    ImageDraw.Draw(wall).rounded_rectangle((p(22), p(62), p(170), p(178)), radius=p(8), fill=255)
    img.alpha_composite(shade(wall, hexc('#E3A361'), hexc('#B97D65'), bevel=6))
    planks = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(planks)
    for x in range(36, 170, 22):
        d.line((p(x), p(66), p(x), p(174)), fill=hexc('#A9675C', 150), width=p(2))
    # פתח
    d.rounded_rectangle((p(70), p(98), p(122), p(178)), radius=p(10), fill=hexc('#5B3A35'))
    img.alpha_composite(planks)
    # עמודים
    for x in (p(16), p(162)):
        post = m()
        ImageDraw.Draw(post).rounded_rectangle((x, p(48), x + p(14), p(182)), radius=p(5), fill=255)
        img.alpha_composite(shade(post, hexc('#C98A5A'), hexc('#90635E'), bevel=3))
    # סכך: עלים
    leaves = m()
    dl = ImageDraw.Draw(leaves)
    import math
    for i in range(16):
        cx = p(14 + i * 11)
        cy = p(50 + (8 if i % 2 else 0))
        dl.ellipse((cx - p(14), cy - p(12), cx + p(14), cy + p(12)), fill=255)
    for i in range(10):
        cx = p(26 + i * 15)
        dl.ellipse((cx - p(12), p(30), cx + p(12), p(52)), fill=255)
    img.alpha_composite(shade(leaves, hexc('#C6F062'), hexc('#5E8A3E'), bevel=5))
    # קישוטים תלויים
    deco = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    dd = ImageDraw.Draw(deco)
    for x, col in ((p(46), '#FFD23F'), (p(146), '#F24C4C')):
        dd.line((x, p(62), x, p(84)), fill=hexc('#6C4A3A'), width=p(1.5))
        ball = m()
        ImageDraw.Draw(ball).ellipse((x - p(9), p(82), x + p(9), p(100)), fill=255)
        deco.alpha_composite(shade(ball, hexc(col), mix(hexc(col), hexc('#000000'), 0.3), bevel=3, light=0.9))
    img.alpha_composite(deco)
    return img


def havdalah():
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    x0, x1, top, bot = p(70), p(122), p(46), p(184)
    body = m()
    ImageDraw.Draw(body).rounded_rectangle((x0, top, x1, bot), radius=p(14), fill=255)
    white = shade(body, hexc('#FFFFFF'), hexc('#E3E6F2'), bevel=5)
    img.alpha_composite(white)
    # צמה: פסים כחולים אלכסוניים
    stripes = m()
    ds = ImageDraw.Draw(stripes)
    step = p(26)
    for y in range(top - step, bot + step, step):
        ds.polygon([(x0, y), (x1, y - p(14)), (x1, y - p(14) + p(12)), (x0, y + p(12))], fill=255)
    stripes = ImageChops.multiply(stripes, body)
    img.alpha_composite(shade(stripes, hexc('#5A8DEE'), hexc('#2F55B8'), bevel=3, light=0.8))
    img.alpha_composite(gloss(body, (x0, top, x1, bot), 90))
    for cx in (p(80), p(96), p(112)):
        ImageDraw.Draw(img).line((cx, top, cx, top - p(6)), fill=hexc('#3A2A20'), width=p(2))
        flame(img, cx, top - p(4), p(34))
    return img


def star_mask(cx, cy, r, rot=0):
    import math
    pts = []
    for i in range(10):
        a = math.pi / 2 + rot + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.47
        pts.append((cx + rr * math.cos(a), cy - rr * math.sin(a)))
    mk = m()
    ImageDraw.Draw(mk).polygon(pts, fill=255)
    # פינות מעוגלות כמו בכוכב של Fluent
    return mk.filter(ImageFilter.GaussianBlur(r * 0.06)).point(lambda v: 255 if v > 128 else 0)


def three_stars():
    """צאת שלושה כוכבים (הבדלה): כוכב גדול ושניים קטנים, בצבעי הכוכב של Fluent."""
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    for cx, cy, r, rot in ((p(84), p(112), p(70), -0.12), (p(158), p(52), p(34), 0.2), (p(160), p(150), p(26), -0.25)):
        mk = star_mask(cx, cy, r, rot)
        img.alpha_composite(shade(mk, hexc('#FFE36E'), hexc('#FFAE2B'), bevel=max(3, r / S / 10)))
        img.alpha_composite(gloss(mk, mk.getbbox(), 110))
    return img


def havdalah_one_flame():
    """נר הבדלה קלוע: שלוש פתילות שהלהבות שלהן מתאחדות ללהבה אחת."""
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    x0, x1, top, bot = p(70), p(122), p(70), p(186)
    body = m()
    ImageDraw.Draw(body).rounded_rectangle((x0, top, x1, bot), radius=p(14), fill=255)
    img.alpha_composite(shade(body, hexc('#FFFFFF'), hexc('#E3E6F2'), bevel=5))
    stripes = m()
    ds = ImageDraw.Draw(stripes)
    step = p(26)
    for y in range(top - step, bot + step, step):
        ds.polygon([(x0, y), (x1, y - p(14)), (x1, y - p(14) + p(12)), (x0, y + p(12))], fill=255)
    stripes = ImageChops.multiply(stripes, body)
    img.alpha_composite(shade(stripes, hexc('#5A8DEE'), hexc('#2F55B8'), bevel=3, light=0.8))
    img.alpha_composite(gloss(body, (x0, top, x1, bot), 90))
    for cx in (p(82), p(96), p(110)):
        ImageDraw.Draw(img).line((cx, top, cx, top - p(6)), fill=hexc('#3A2A20'), width=p(2))
    flame(img, p(96), top - p(3), p(64))
    return img


def shabbat_candles(fluent):
    """הדלקת נרות: הנר של Fluent, פעמיים."""
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    c = Image.open(fluent / '1f56f.png').convert('RGBA').resize((p(150), p(150)), Image.LANCZOS)
    img.alpha_composite(c, (p(-8), p(30)))
    img.alpha_composite(c, (p(50), p(30)))
    return img


def recolor(src, dark, light):
    """מדבקה כהה של Fluent בצבעים בהירים, עם ההצללה של המקור."""
    im = Image.open(src).convert('RGBA')
    px = im.load()
    lums = [sum(px[x, y][:3]) / 3 for y in range(im.height) for x in range(im.width) if px[x, y][3]]
    lo, hi = min(lums), max(lums)
    out = im.copy()
    op = out.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a:
                t = ((r + g + b) / 3 - lo) / max(1, hi - lo)
                t = t ** 0.7
                op[x, y] = tuple(int(dark[i] + (light[i] - dark[i]) * t) for i in range(3)) + (a,)
    return out.resize((N, N), Image.LANCZOS)


def recolor_dark(src, dark, light, thr=110, sat_max=60):
    """צובע רק את החלקים הכהים והאפורים של מדבקה (החלקים הצבעוניים נשארים)."""
    im = Image.open(src).convert('RGBA')
    px = im.load()
    out = im.copy()
    op = out.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if not a:
                continue
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            sat = max(r, g, b) - min(r, g, b)
            if lum < thr + 40 and sat < sat_max + (40 if lum < thr else 0):
                t = min(1, lum / (thr + 40)) ** 0.6
                op[x, y] = tuple(int(dark[i] + (light[i] - dark[i]) * t) for i in range(3)) + (a,)
    return out.resize((N, N), Image.LANCZOS)


def fast(fluent):
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    bread = Image.open(fluent / '1f35e.png').convert('RGBA').resize((p(176), p(176)), Image.LANCZOS)
    img.alpha_composite(bread, (p(8), p(8)))
    line = m()
    ImageDraw.Draw(line).line((p(36), p(156), p(156), p(36)), fill=255, width=p(18))
    for x, y in ((36, 156), (156, 36)):
        ImageDraw.Draw(line).ellipse((p(x - 9), p(y - 9), p(x + 9), p(y + 9)), fill=255)
    rim = line.filter(ImageFilter.MaxFilter(p(4) | 1))
    w = Image.new('RGBA', (N, N), (255, 255, 255, 0))
    w.putalpha(rim)
    img.alpha_composite(w)
    img.alpha_composite(shade(line, hexc('#FF5A52'), hexc('#D12A2A'), bevel=3, light=0.8))
    return img


def hanukkiah(fluent_menorah):
    """החנוכייה של Fluent בלי הריבוע הסגול: הצורה הלבנה, בזהב, להבות כתומות."""
    im = Image.open(fluent_menorah).convert('RGBA')
    px = im.load()
    mk = Image.new('L', im.size, 0)
    mp = mk.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a and min(r, g, b) > 170 and abs(r - b) < 60:
                mp[x, y] = 255
    mk = mk.filter(ImageFilter.MedianFilter(3))
    mk = mk.crop(mk.getbbox())
    scale = p(176) / mk.height
    mk = mk.resize((int(mk.width * scale), p(176)), Image.LANCZOS)
    full = m()
    full.paste(mk, ((N - mk.width) // 2, p(8)))
    fl_h = int(mk.height * 0.1)
    # מרכזי הלהבות: רצפים בשורה באמצע פס הלהבות (לפני העיבוי)
    row_y = p(8) + fl_h // 2
    xs, run = [], None
    for x in range(N):
        on = full.getpixel((x, row_y)) > 128
        if on and run is None:
            run = x
        if not on and run is not None:
            xs.append((run + x) // 2)
            run = None
    body = full.copy()
    ImageDraw.Draw(body).rectangle((0, 0, N, p(8) + fl_h + p(1)), fill=0)
    # קנים עבים יותר - קריא גם בגודל 14-28
    body = body.filter(ImageFilter.MaxFilter(p(2.5) | 1)).filter(
        ImageFilter.GaussianBlur(S * 0.7)).point(lambda v: 255 if v > 110 else 0)
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    img.alpha_composite(shade(body, hexc('#FFD86B'), hexc('#D98A1E'), bevel=4))
    for i, cx in enumerate(xs):
        # השמש (באמצע) גבוה יותר
        mid = i == len(xs) // 2
        if mid:
            stem = m()
            ImageDraw.Draw(stem).rounded_rectangle(
                (cx - p(4), p(8) + fl_h - p(8), cx + p(4), p(8) + fl_h + p(6)), radius=p(3), fill=255)
            img.alpha_composite(shade(stem, hexc('#FFD86B'), hexc('#E9A23A'), bevel=2))
        flame(img, cx, p(8) + fl_h + p(3) - (p(9) if mid else 0), p(26) if mid else p(22))
    return img


def main():
    fluent = Path(sys.argv[1])
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    made = {
        'tablets': tablets(),
        'matzah': matzah(),
        'sukkah': sukkah(),
        'havdalah': havdalah(),
        'havdalah_one_flame': havdalah_one_flame(),
        'three_stars': three_stars(),
        'shabbat_candles': shabbat_candles(fluent),
        # מדבקות כהות מדי במצב כהה - צבע בהיר (רק החלקים הכהים)
        'recolor_1f3b5': recolor_dark(fluent / 'orig_music.png', (110, 70, 200), (235, 200, 255), thr=150, sat_max=80),
        'recolor_1f393': recolor_dark(fluent / 'orig_cap.png', (90, 55, 170), (215, 190, 255), thr=120),
        'recolor_1f373': recolor_dark(fluent / 'orig_pan.png', (90, 95, 120), (225, 228, 240), thr=130, sat_max=70),
        'recolor_1f386': recolor_dark(fluent / 'orig_fireworks.png', (95, 60, 185), (190, 160, 255), thr=120, sat_max=120),
        'recolor_1f3a4': recolor_dark(fluent / 'orig_mic.png', (90, 55, 170), (215, 190, 255), thr=110),
        # פגישה: שני אנשים בסגול בהיר (במקור כהים)
        'people': recolor(fluent / '1f465_full.png', (110, 75, 195), (225, 205, 255)),
        'fast': fast(fluent),
        'hanukkiah': hanukkiah(fluent / '1f54e.png'),
    }
    for name, img in made.items():
        img.resize((192, 192), Image.LANCZOS).save(out / f'{name}.png')
    print('ok', list(made))


if __name__ == '__main__':
    main()
