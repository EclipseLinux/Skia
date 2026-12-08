#!/usr/bin/env bash
set -euo pipefail

PY=$(command -v python3 2>/dev/null || command -v python 2>/dev/null || echo python)

SRC=${1:?skia source tree}
OUT=${2:?out dir}
PRESET=${3:?preset}
PLATFORM=${4:?platform}
DEST=${5:?dest}
VERSION=${6:?version}

case "$PLATFORM" in
linux-x64 | linux-arm64) EXT='so' ;;
macos-*) EXT='dylib' ;;
windows-*) EXT='dll' ;;
*)
	echo "unknown platform: $PLATFORM" >&2
	exit 1
	;;
esac

rm -rf "$DEST"
mkdir -p "$DEST/include/skia" "$DEST/lib/pkgconfig" "$DEST/lib/cmake/Skia"

cp -R "$SRC/include" "$DEST/include/skia/include"

for f in "$OUT"/*skia*."$EXT" "$OUT"/*raw_ptr*."$EXT"; do
	[ -e "$f" ] && cp "$f" "$DEST/lib/"
done


SKIA_LIB_NAME=
for f in "$DEST/lib"/*skia*."$EXT"; do
	if [ -e "$f" ]; then
		SKIA_LIB_NAME=$(basename "$f")
		break
	fi
done
if [ -z "$SKIA_LIB_NAME" ]; then
	echo "no skia library found in $OUT (looked for *skia*.$EXT)" >&2
	ls -la "$DEST/lib" >&2 || true
	exit 1
fi

case "$PLATFORM" in
linux-*) SKIA_PRIVATE='-lEGL -lGL' ;;
macos-*) SKIA_PRIVATE='-framework OpenGL -framework Cocoa' ;;
windows-*) SKIA_PRIVATE='-lopengl32 -lgdi32' ;;
esac

if [ "$PRESET" = 'graphite' ]; then
	SKIA_PRIVATE="$SKIA_PRIVATE -lvulkan"
fi

MILESTONE=$(printf '%s' "$VERSION" | sed 's/^m//; s/-.*//')
case "$MILESTONE" in
'' | *[!0-9]*)
	MILESTONE=0
	;;
esac
PKG_VERSION="${MILESTONE}.0.0"

cat >"$DEST/lib/pkgconfig/skia.pc" <<PC
prefix=\${pcfiledir}/../..
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: skia
Description: Skia graphics library (mocca $PRESET preset)
Version: $PKG_VERSION
commit=$VERSION
preset=$PRESET
Libs: -L\${libdir} -lskia
Libs.private: $SKIA_PRIVATE
Cflags: -I\${includedir}/skia -I\${includedir}/skia/include
PC

cat >"$DEST/lib/cmake/Skia/SkiaConfig.cmake" <<CMAKE
# Consume this bundle from CMake:
#   find_package(Skia REQUIRED)
#   target_link_libraries(app PRIVATE skia::skia)
get_filename_component(_skia_prefix "\${CMAKE_CURRENT_LIST_DIR}/../../.." ABSOLUTE)

set(SKIA_INCLUDE_DIRS "\${_skia_prefix}/include/skia;\${_skia_prefix}/include/skia/include")
set(SKIA_LIBRARY_DIR "\${_skia_prefix}/lib")

add_library(skia::skia SHARED IMPORTED)
set_target_properties(skia::skia PROPERTIES
	IMPORTED_LOCATION "\${SKIA_LIBRARY_DIR}/$SKIA_LIB_NAME"
	INTERFACE_INCLUDE_DIRECTORIES "\${SKIA_INCLUDE_DIRS}")

set(SKIA_VERSION "$PKG_VERSION")
set(SKIA_COMMIT "$VERSION")
set(SKIA_PRESET "$PRESET")
CMAKE

cat >"$DEST/meson.build" <<MESON
project('skia-prebuilt', 'cpp')

skia_inc = include_directories(['include/skia', 'include/skia/include'])
cc = meson.get_compiler('cpp')
skia_lib = cc.find_library('skia', dirs: meson.current_source_dir() / 'lib')

skia_dep = declare_dependency(
	include_directories: skia_inc,
	dependencies: [skia_lib],
	version: '$PKG_VERSION',
)

meson.override_dependency('skia', skia_dep)
MESON

cp "$SRC/LICENSE" "$DEST/LICENSE"

{
	echo "preset=$PRESET"
	echo "platform=$PLATFORM"
	echo "version=$VERSION"
	echo "commit=${SKIA_COMMIT:-unknown}"
} >"$DEST/skia-version.txt"


"$PY" - "$DEST" <<'CHKSUMS'
import hashlib, pathlib, sys
root = pathlib.Path(sys.argv[1])
lines = []
for p in sorted(root.rglob('*')):
    if p.is_file() and p.name != 'SHA256SUMS':
        lines.append(f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.relative_to(root).as_posix()}")
(root / 'SHA256SUMS').write_text("\n".join(lines) + "\n")
CHKSUMS


command -v du >/dev/null 2>&1 && du -sh "$DEST" || echo "bundle written to $DEST"
