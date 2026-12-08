#!/usr/bin/env bash
set -euo pipefail

DIST=${1:?dist dir}
URL_BASE=${2:?url base}
VERSION=${3:?version}

PY=$(command -v python3 2>/dev/null || command -v python 2>/dev/null || echo python)

count=0
for archive in "$DIST"/*.tar.gz; do
	[ -e "$archive" ] || continue
	name=$(basename "$archive" .tar.gz) # skia-<preset>-<platform>
	hash=$("$PY" -c "import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())" "$archive")

	cat >"$DIST/$name.wrap" <<WRAP
[wrap-file]
directory = $name
source_url = $URL_BASE/$(basename "$archive")
source_filename = $(basename "$archive")
source_hash = $hash

[provide]
skia = skia_dep
WRAP
	count=$((count + 1))
	echo "wrote $DIST/$name.wrap"
done

[ "$count" -gt 0 ] || {
	echo "no archives found in $DIST" >&2
	exit 1
}

{
	echo "# Skia builds ($VERSION)"
	echo
	echo "Save the one for your platform as \`subprojects/skia.wrap\`, then:"
	echo
	echo '```meson'
	echo "skia = dependency('skia', version: '>=155')"
	echo '```'
	echo
	for w in "$DIST"/*.wrap; do
		echo "- \`$(basename "$w")\`"
	done
	echo "- \`skia.pc\` — pkg-config alternative (\`PKG_CONFIG_PATH=<bundle>/lib/pkgconfig\`)"
} >"$DIST/README.md"

echo "wrote $DIST/README.md"
