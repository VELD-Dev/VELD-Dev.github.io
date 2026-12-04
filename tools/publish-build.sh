#!/usr/bin/env bash
# Copies a Unity WebGL build into a player page and writes its build.json.
#
# Usage: tools/publish-build.sh [--ndi] <unity-webgl-build-folder> [version]
#   (default)                   publishes to jouer-maj/, the updated version (hors Nuit de l'Info)
#   --ndi                       publishes to jouer/, the Nuit de l'Info version. That page is the
#                               one being evaluated: only for fixing it, never for updates.
#   <unity-webgl-build-folder>  the folder Unity built into (the one holding index.html and Build/)
#   [version]                   shown on the page; defaults to the productVersion of the build
#
# The commit of the game repository is recorded too (GAME_REPO, by default the Unity project).
#
# Then review and commit: git add -A jouer-maj && git commit -m "Publish game build" && git push
set -euo pipefail

TARGET=jouer-maj
if [ "${1:-}" = "--ndi" ]; then
    TARGET=jouer
    shift
fi

SRC="${1:?Usage: $0 [--ndi] <unity-webgl-build-folder> [version]}"
SITE="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$SITE/$TARGET"
DEFAULT_GAME_REPO="$HOME/Unity Projects/Musée De L'Avenir"
GAME_REPO="${GAME_REPO:-$DEFAULT_GAME_REPO}"

if [ "$TARGET" = jouer ]; then
    echo "warning: replacing the Nuit de l'Info version (jouer/), the one being evaluated." >&2
    read -r -p "Type NDI to confirm: " answer
    [ "$answer" = NDI ] || { echo "aborted" >&2; exit 1; }
fi

[ -d "$SRC/Build" ] || { echo "error: $SRC/Build not found; give the folder Unity built the WebGL player into." >&2; exit 1; }

find_one() { # first file in $SRC/Build matching a glob, name only
    local f
    f=$(cd "$SRC/Build" && ls -1 $1 2>/dev/null | head -n1 || true)
    echo "$f"
}

LOADER=$(find_one '*.loader.js')
DATA=$(find_one '*.data*')
FRAMEWORK=$(find_one '*.framework.js*')
CODE=$(find_one '*.wasm*')
SYMBOLS=$(find_one '*.symbols.json*')

for v in LOADER DATA FRAMEWORK CODE; do
    [ -n "${!v}" ] || { echo "error: no ${v,,} file in $SRC/Build" >&2; exit 1; }
done

# GitHub Pages cannot send the Content-Encoding header Unity needs for pre-compressed
# .br/.gz files, so those builds fail to start there.
if printf '%s\n' "$DATA" "$FRAMEWORK" "$CODE" | grep -qE '\.(br|gz)$'; then
    cat >&2 <<'EOF'
error: this build is pre-compressed (.br/.gz) without a decompression fallback.
GitHub Pages cannot serve it. In Unity: Project Settings > Player > WebGL > Publishing Settings,
either enable "Decompression Fallback" (files become .unityweb), or set Compression Format to Disabled.
Then rebuild.
EOF
    exit 1
fi

# Name/version from the index.html Unity generated, when present.
read_field() { grep -oP "$1: \"\K[^\"]*" "$SRC/index.html" 2>/dev/null | head -n1 || true; }
PRODUCT_NAME=$(read_field productName)
COMPANY_NAME=$(read_field companyName)
VERSION="${2:-$(read_field productVersion)}"

# Replace the previous build.
find "$DEST/Build" -mindepth 1 ! -name .gitkeep -delete 2>/dev/null || true
rm -rf "$DEST/StreamingAssets"
mkdir -p "$DEST/Build"
cp -a "$SRC/Build/." "$DEST/Build/"
[ -d "$SRC/StreamingAssets" ] && cp -a "$SRC/StreamingAssets" "$DEST/StreamingAssets"

# Which game commit this build comes from, and whether it had uncommitted changes.
COMMIT=""; DIRTY=""; REPOSITORY=""
if git -C "$GAME_REPO" rev-parse --git-dir >/dev/null 2>&1; then
    COMMIT=$(git -C "$GAME_REPO" rev-parse HEAD)
    [ -n "$(git -C "$GAME_REPO" status --porcelain)" ] && DIRTY=1
    REPOSITORY=$(git -C "$GAME_REPO" remote get-url origin 2>/dev/null \
        | sed -E 's#^git@github.com:#https://github.com/#; s#\.git$##' || true)
else
    echo "warning: $GAME_REPO is not a git repository; no commit recorded (set GAME_REPO)." >&2
fi

TOTAL=$(du -cb "$DEST/Build"/* | tail -n1 | cut -f1)
PUBLISHED_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)

LOADER="$LOADER" DATA="$DATA" FRAMEWORK="$FRAMEWORK" CODE="$CODE" SYMBOLS="$SYMBOLS" \
PRODUCT_NAME="$PRODUCT_NAME" COMPANY_NAME="$COMPANY_NAME" VERSION="$VERSION" \
PUBLISHED_AT="$PUBLISHED_AT" TOTAL="$TOTAL" COMMIT="$COMMIT" DIRTY="$DIRTY" REPOSITORY="$REPOSITORY" python3 - "$DEST/build.json" <<'EOF'
import json, os, sys
def e(k):
    v = os.environ.get(k) or None
    # Unity's index.html holds JS string literals, which may contain \uXXXX escapes
    if v and "\\" in v:
        try: v = json.loads('"' + v + '"')
        except ValueError: pass
    return v
json.dump({
    "loader": e("LOADER"),
    "data": e("DATA"),
    "framework": e("FRAMEWORK"),
    "code": e("CODE"),
    "symbols": e("SYMBOLS"),
    "productName": e("PRODUCT_NAME"),
    "companyName": e("COMPANY_NAME"),
    "productVersion": e("VERSION"),
    # cache buster: browsers and Unity's cache pick up new files after each publish
    "version": e("PUBLISHED_AT"),
    "publishedAt": e("PUBLISHED_AT"),
    "totalBytes": int(os.environ["TOTAL"]),
    "commit": e("COMMIT"),
    "dirty": bool(e("DIRTY")),
    "repository": e("REPOSITORY"),
}, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False, indent=2)
EOF

echo "Published to $DEST:"
ls -lh "$DEST/Build" | tail -n +2
echo "Total: $((TOTAL / 1024 / 1024)) MiB"

# GitHub rejects files over 100 MB in a normal push and warns over 50 MB.
BIG=$(find "$DEST" -type f -size +50M)
if [ -n "$BIG" ]; then
    echo >&2
    echo "warning: files over 50 MB (GitHub refuses over 100 MB; see README, section Git LFS):" >&2
    echo "$BIG" >&2
fi
