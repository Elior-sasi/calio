#!/usr/bin/env python3
"""סמלי אפליקציה חלופיים (הגדרות ← אייקון האפליקציה): אמצע וניטרלי, בהיר + כהה.
אותה גאומטריה כמו gen_logo.py, רק צבע הרקע וקווי הרשת שונים. הגוון (tinted) זהה לראשי.
שימוש: python3 tool/gen_alt_icons.py  (צריך rsvg-convert ו-Pillow)
"""
import json, re, shutil, subprocess, tempfile
from pathlib import Path
from PIL import Image
import gen_logo

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "ios" / "Runner" / "Assets.xcassets"
MAIN = ASSETS / "AppIcon.appiconset"

# שם: (בהיר מעלה, בהיר מטה, כהה מעלה, כהה מטה, קווי רשת)
VARIANTS = {
    "AppIconMiddle": ("#FFFFFF", "#EDF1F8", "#232838", "#11141D", "#8A93AD"),
    "AppIconNeutral": ("#FFFFFF", "#F2F2F4", "#202022", "#0E0E0F", "#8E8E93"),
}


def variant_svg(dark, top, bottom, grid, apple_black=False):
    s = gen_logo.svg(dark, icon=True)
    sheet = "#253550" if dark else "#FFFFFF"
    s = s.replace("<defs>", f'<defs><linearGradient id="vb" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>', 1)
    s = s.replace(f'fill="{sheet}"/>', 'fill="url(#vb)"/>', 1)
    s = s.replace("#8298BD", grid)
    if apple_black:
        # השחור של אפל: בלי ברק לבן בפינה, וקווי רשת עדינים
        s = s.replace('stroke-opacity="0.333"', 'stroke-opacity="0.16"')
        s = re.sub(r'<rect width="[\d.]+" height="[\d.]+" rx="[^"]*" fill="url\(#gl\)"/>', '', s)
    return s


def render(svg_text, out_png):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as f:
        f.write(svg_text)
    subprocess.run(["rsvg-convert", "-w", "1024", "-h", "1024", f.name, "-o", str(out_png)], check=True)


def main():
    contents = json.loads((MAIN / "Contents.json").read_text())
    with tempfile.TemporaryDirectory() as tmp:
        for name, (lt, lb, dt, db, grid) in VARIANTS.items():
            light, dark = Path(tmp) / f"{name}_l.png", Path(tmp) / f"{name}_d.png"
            render(variant_svg(False, lt, lb, grid), light)
            render(variant_svg(True, dt, db, grid, apple_black=name == "AppIconNeutral"), dark)
            d = ASSETS / f"{name}.appiconset"
            if d.exists():
                shutil.rmtree(d)
            d.mkdir()
            images = []
            for img in contents["images"]:
                fn = img.get("filename")
                if not fn:
                    continue
                img = dict(img)
                app = (img.get("appearances") or [{}])[0].get("value")
                if img.get("idiom") == "ios-marketing":
                    continue
                if app == "tinted":
                    shutil.copy(MAIN / fn, d / fn)
                else:
                    src = dark if app == "dark" else light
                    px = round(float(img["size"].split("x")[0]) * int(img["scale"][0]))
                    Image.open(src).convert("RGB").resize((px, px), Image.LANCZOS).save(d / fn)
                images.append(img)
            (d / "Contents.json").write_text(json.dumps({"images": images, "info": {"version": 1, "author": "xcode"}}))
            # תצוגה מקדימה בהגדרות
            for src, suffix in ((light, "light"), (dark, "dark")):
                Image.open(src).convert("RGB").resize((144, 144), Image.LANCZOS).save(ROOT / "assets" / "brand" / f"icon_{name}_{suffix}.png")
    for suffix, fn in (("light", "Icon-App-1024x1024@1x.png"), ("dark", "Icon-App-Dark-1024x1024@1x.png")):
        Image.open(MAIN / fn).convert("RGB").resize((144, 144), Image.LANCZOS).save(ROOT / "assets" / "brand" / f"icon_AppIcon_{suffix}.png")
    print("ok")


if __name__ == "__main__":
    main()
