#!/bin/bash
# Rebuild the theme's PNG files from the SVG sources in this folder, with headless Chrome or Chromium.
# SPDX-License-Identifier: GPL-3.0-or-later
#
#   ./make-theme.sh           render *.svg to ../*.png, ../icons/*.png and ../badges/*.png
#   ./make-theme.sh --svg     first regenerate the SVG sources from gen.html (font.js + mark.js), then render
set -euo pipefail
cd "$(dirname "$0")"
CHROME=${CHROME:-}
for c in "$CHROME" chromium chromium-browser google-chrome "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"; do
    [ -n "$c" ] && command -v "$c" >/dev/null 2>&1 && { CHROME=$c; break; }
done
[ -n "$CHROME" ] || { echo "Chrome or Chromium not found; set CHROME=/path/to/chrome"; exit 1; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

if [ "${1:-}" = --svg ]; then
    "$CHROME" --headless --disable-gpu --allow-file-access-from-files --dump-dom "file://$PWD/gen.html" 2>/dev/null |
    python3 -c '
import sys, re, json, html
d = sys.stdin.read()
j = json.loads(html.unescape(re.search(r"<pre id=\"o\">(.*?)</pre>", d, re.S).group(1)))
hdr = "<!-- SPDX-License-Identifier: GPL-3.0-or-later -->\n"
names = {"banner": "banner.svg", "big": "selection_big.svg", "small": "selection_small.svg"}
for k, v in j.items():
    open(names.get(k, k + ".svg"), "w").write(hdr + v + "\n")
'
fi

render() {   # render <svg> <png>
    local w h
    w=$(sed -n 's/.*<svg[^>]* width="\([0-9]*\)".*/\1/p' "$1" | head -1)
    h=$(sed -n 's/.*<svg[^>]* height="\([0-9]*\)".*/\1/p' "$1" | head -1)
    printf '<html><body style="margin:0;background:transparent">%s</body></html>' "$(cat "$1")" > "$TMP/page.html"
    "$CHROME" --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
        --default-background-color=00000000 --window-size="$w,$h" --screenshot="$PWD/$2" "file://$TMP/page.html" 2>/dev/null
    echo "$2  ${w}x${h}"
}
render banner.svg ../banner.png
render selection_big.svg ../selection_big.png
render selection_small.svg ../selection_small.png
for i in func_reset func_shutdown func_firmware; do render "$i.svg" "../icons/$i.png"; done
# role badges: bootbridge-tag and the standby plugin copy one to /.VolumeBadge.png on a system's ESP
mkdir -p ../badges
for b in normal standby backup; do render "badge-$b.svg" "../badges/$b.png"; done
# a system without a /.VolumeBadge.png gets rEFInd's default badge for its disk type: here the "normal" badge
for v in vol_internal vol_external vol_optical; do cp ../badges/normal.png "../icons/$v.png"; echo "../icons/$v.png  (copy of normal)"; done
