#!/usr/bin/env python3
"""מייצר את מקור ה-SVG של לוגו Calio (בהיר/כהה) לפי הגאומטריה בסעיף 2 ו-2.1.
אותה גאומטריה כמו CalioLogoPainter ב-lib/widgets/brand.dart.
שימוש: python3 tool/gen_logo.py  (כותב ל-assets/brand/)
"""
from pathlib import Path

S = 1024
BG_EVENTS = [(63, 34, 34, "#419CF5"), (23, 59, 34, "#9675ED"), (3, 84, 15, "#F2C14E"), (63, 84, 34, "#38C9A5")]
BG_EVENT_H = 9
BARS = [(27, 32, "#419CF5"), (17, 49, "#9675ED"), (31, 66, "#38C9A5")]
BAR_W, BAR_H, BAR_R = 50, 13, 0.18


def svg(dark: bool, icon: bool = False) -> str:
    """icon=True: סמל אפליקציה - הגיליון ממלא את כל הסמל (המערכת מעגלת את הפינות)."""
    inset = 0 if icon else S * 0.08
    sw = S - 2 * inset
    head = sw * 0.25
    bg = ("#344769", "#1B2845") if dark else ("#FFFFFF", "#DCE7FA")
    sheet = "#253550" if dark else "#FFFFFF"

    def pct(l, t, w, h):
        return inset + sw * l / 100, inset + sw * t / 100, sw * w / 100, sw * h / 100

    out = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {S} {S}" width="{S}" height="{S}">',
        "<defs>",
        f'<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{bg[0]}"/><stop offset="1" stop-color="{bg[1]}"/></linearGradient>',
        '<linearGradient id="hd" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#8265ED"/><stop offset="1" stop-color="#398EF5"/></linearGradient>',
        '<linearGradient id="gl" x1="0" y1="0" x2="0.5" y2="0.5"><stop offset="0" stop-color="#FFFFFF" stop-opacity="0.30"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>',
        f'<clipPath id="sheet"><rect x="{inset}" y="{inset}" width="{sw}" height="{sw}" rx="{0 if icon else sw*0.17}"/></clipPath>',
        "</defs>",
        f'<rect width="{S}" height="{S}" rx="{0 if icon else S*0.23}" fill="url(#bg)"/>',
        '<g clip-path="url(#sheet)">',
        f'<rect x="{inset}" y="{inset}" width="{sw}" height="{sw}" fill="{sheet}"/>',
        f'<rect x="{inset}" y="{inset}" width="{sw}" height="{head}" fill="url(#hd)"/>',
    ]
    body_top, body_h = inset + head, sw - head
    for c in range(1, 5):
        x = inset + sw * c / 5
        out.append(f'<line x1="{x}" y1="{body_top}" x2="{x}" y2="{inset+sw}" stroke="#8298BD" stroke-opacity="0.333" stroke-width="{S*0.006}"/>')
    for r in range(1, 3):
        y = body_top + body_h * r / 3
        out.append(f'<line x1="{inset}" y1="{y}" x2="{inset+sw}" y2="{y}" stroke="#8298BD" stroke-opacity="0.333" stroke-width="{S*0.006}"/>')
    for l, t, w, col in BG_EVENTS:
        x, y, ww, hh = pct(l, t, w, BG_EVENT_H)
        out.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{ww:.1f}" height="{hh:.1f}" rx="{hh*BAR_R:.1f}" fill="{col}" fill-opacity="0.7"/>')
    for l, t, col in BARS:
        x, y, ww, hh = pct(l, t, BAR_W, BAR_H)
        out.append(f'<rect x="{x:.1f}" y="{y:.1f}" width="{ww:.1f}" height="{hh:.1f}" rx="{hh*BAR_R:.1f}" fill="{col}"/>')
    out.append("</g>")
    out.append(f'<rect width="{S}" height="{S}" rx="{0 if icon else S*0.23}" fill="url(#gl)"/>')
    out.append("</svg>")
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    d = Path(__file__).resolve().parent.parent / "assets" / "brand"
    d.mkdir(parents=True, exist_ok=True)
    (d / "calio_logo_light.svg").write_text(svg(False), encoding="utf-8")
    (d / "calio_logo_dark.svg").write_text(svg(True), encoding="utf-8")
    (d / "calio_icon_light.svg").write_text(svg(False, icon=True), encoding="utf-8")
    (d / "calio_icon_dark.svg").write_text(svg(True, icon=True), encoding="utf-8")
    print("wrote", d)
