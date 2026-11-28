#!/usr/bin/env bash
# התאמות אחרי flutter create: שם תצוגה, RTL, עברית.
set -euo pipefail

if [ -f android/app/src/main/AndroidManifest.xml ]; then
  sed -i.bak 's/android:label="[^"]*"/android:label="Calio"/' android/app/src/main/AndroidManifest.xml
  grep -q 'android:supportsRtl' android/app/src/main/AndroidManifest.xml || \
    sed -i.bak 's/<application/<application android:supportsRtl="true"/' android/app/src/main/AndroidManifest.xml
  rm -f android/app/src/main/AndroidManifest.xml.bak
fi

PLIST=ios/Runner/Info.plist
if [ -f "$PLIST" ]; then
  python3 - "$PLIST" <<'EOF'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = re.sub(r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)", r"\1Calio\2", s)
if "CFBundleDevelopmentRegion" in s:
    s = re.sub(r"(<key>CFBundleDevelopmentRegion</key>\s*<string>)[^<]*(</string>)", r"\1he\2", s)
if "CFBundleLocalizations" not in s:
    s = s.replace("<dict>", "<dict>\n\t<key>CFBundleLocalizations</key>\n\t<array>\n\t\t<string>he</string>\n\t</array>", 1)
open(p, "w", encoding="utf-8").write(s)
EOF
fi
echo "platforms patched"
