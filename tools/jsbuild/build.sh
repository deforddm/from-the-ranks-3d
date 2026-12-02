#!/bin/bash
# Stage Book One's source from the original game and this host glue, then compile it all into the game's data/js.
# Usage: tools/jsbuild/build.sh /path/to/from-the-ranks/src
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="${1:?give the original game's src folder}"
OUT="$HERE/../../data/js"
cd "$HERE"
[ -d node_modules ] || npm ci --silent
rm -rf stage && mkdir stage
for f in $(cat b1files.txt); do cp "$SRC/$f" stage/; done
cp host/*.js stage/
rm -rf "$OUT"
node compile.mjs stage "$OUT" $(cat b1files.txt) $(cd host && ls *.js)
rm -rf stage
