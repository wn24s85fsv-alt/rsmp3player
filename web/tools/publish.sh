#!/bin/bash
# Copies the web preview into the site folder: publish.sh <target> <app version> <build>
set -euo pipefail
SRC="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$1"; VERSION="$2"; BUILD="$3"
mkdir -p "$OUT"
cp "$SRC"/*.js "$SRC"/style.css "$SRC"/icon.png "$OUT"/
cp -R "$SRC"/songs "$SRC"/covers "$SRC"/fonts "$OUT"/
# current app version, and new file addresses so browsers don't keep an old copy
sed "s/const VERSION = '[^']*'/const VERSION = '$VERSION'/" "$SRC/app.js" > "$OUT/app.js"
sed -E "s/(src|href)=\"([a-z]+\.(js|css))\"/\1=\"\2?b=$BUILD\"/" "$SRC/index.html" > "$OUT/index.html"
echo "Web preview: $(find "$OUT" -type f | wc -l) files, $(du -sh "$OUT" | cut -f1)"
