#!/usr/bin/env bash
set -euo pipefail

PLATFORM=${1:?platform}
PRESET=${2:?preset}
shift 2

if [ "$PLATFORM" != "${PLATFORM#linux-}" ]; then
	true
else
	echo "dependency check is linux-only (ldd); skipping for $PLATFORM"
	exit 0
fi

allowed='^(linux-vdso|ld-linux.*|libc|libm|libstdc\+\+|libgcc_s|libdl|libpthread)\.so'
allowed="$allowed"'|^libEGL\.so|^libGLESv2\.so|^libGLdispatch\.so'
allowed="$allowed"'|^libpng[0-9]*\.so|^libz\.so|^libraw_ptr\.so'

if [ "$PRESET" = 'graphite' ]; then
	allowed="$allowed"'|^libvulkan\.so'
fi

status=0
for lib in "$@"; do
	if ldd "$lib" >/dev/null 2>&1; then
		deps=$(ldd "$lib" | awk '{print $1}' | sed 's|.*/||' | sort -u)
	else
		echo "::warning::cannot read dynamic deps of $lib (expected on macOS/Windows)"
		continue
	fi

	echo "--- $lib"
	echo "$deps" | sed 's/^/    /'

	for dep in $deps; do
		if ! echo "$dep" | grep -Eq "$allowed"; then
			echo "::error::unexpected dependency in $lib: $dep"
			status=1
		fi
	done
done

if [ "$status" -ne 0 ]; then
	echo
	echo "A dependency crept back in. The usual suspect is skia_use_fontconfig:"
	echo "skia_enable_fontmgr_fontconfig=false alone still links //third_party:fontconfig."
fi

exit "$status"
