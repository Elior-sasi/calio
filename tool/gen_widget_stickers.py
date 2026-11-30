"""מייצר את ios/CalioWidget/Stickers.swift מתוך stickers.dart ו-illustrations.dart:
מיפוי אימוג׳י -> קובץ מדבקה, ומילים בשם האירוע -> אימוג׳י (כמו באפליקציה)."""
import re, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
st = (root / 'lib/features/calendar/stickers.dart').read_text()
il = (root / 'lib/features/calendar/illustrations.dart').read_text()
pairs = re.findall(r"\('([^']+)', '[^']+', '([0-9a-z_]+)'\)", st)
def norm(e): return e.replace('️', '')
emap = {}
for e, f in pairs:
    emap.setdefault(norm(e), f)
themes = []
body = il[il.index('const eventThemes'):]
for m in re.finditer(r"EventTheme\(\s*LucideIcons\.\w+,\s*\[(.*?)\],\s*'([^']+)'\)", body, re.S):
    words = re.findall(r"'([^']+)'", m.group(1))
    themes.append((words, m.group(2)))
def q(s): return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'
out = ['// נוצר אוטומטית ע״י tool/gen_widget_stickers.py - לא לערוך ידנית', 'import UIKit', '',
       'let stickerFiles: [String: String] = [']
out += [f'  {q(e)}: {q(f)},' for e, f in emap.items()]
out += [']', '', 'let stickerThemes: [([String], String)] = [']
out += [f'  ([{", ".join(q(w) for w in ws)}], {q(norm(e))}),' for ws, e in themes]
out += [']', '', '''/// מדבקה לאירוע בווידג׳ט: אימוג׳י בתחילת השם, או לפי מילים בשם (כמו באפליקציה).
/// מחזיר את התמונה ואת השם בלי האימוג׳י.
func widgetSticker(_ title: String) -> (UIImage?, String) {
  if let first = title.first {
    let key = String(first).replacingOccurrences(of: "\\u{FE0F}", with: "")
    if let f = stickerFiles[key] {
      let rest = title.dropFirst().trimmingCharacters(in: .whitespaces)
      return (UIImage(named: f), rest)
    }
  }
  // כמו themeFor באפליקציה: תחילת מילה (אפשר עם ו/ה/ב/כ/ל/מ/ש), מילה קצרה - גם סוף מילה
  let low = title.lowercased()
  for (words, emoji) in stickerThemes {
    for w in words {
      let end = w.count <= 3 ? "(?![\\\p{L}])" : ""
      let pat = "(^|[^\\\p{L}])[והבכלמש]{0,2}" + NSRegularExpression.escapedPattern(for: w.lowercased()) + end
      if low.range(of: pat, options: .regularExpression) != nil, let f = stickerFiles[emoji] {
        return (UIImage(named: f), title)
      }
    }
  }
  return (nil, title)
}
''']
(root / 'ios/CalioWidget/Stickers.swift').write_text('\n'.join(out))
print(len(emap), len(themes))
