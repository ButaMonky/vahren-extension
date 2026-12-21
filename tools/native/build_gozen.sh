#!/usr/bin/env bash
# GDE GoZen（動画を変換せずに読む GDExtension、LGPL-2.1）を、決めた版のソースから作る。
# 作るもの：prototypes/09_strategy/addons/gde_gozen/bin/ の Linux 用 .so と Windows 用 .dll（どちらも x86_64、release）。
# 使い方：bash tools/native/build_gozen.sh <作業フォルダー>
# 要るもの：git, python3, scons, cmake, make, gcc/g++, mingw-w64（x86_64-w64-mingw32-g++）, strip。Linux（または WSL）で動かす。
set -euo pipefail

GOZEN_COMMIT=fa01fc6128f8a6d08162c2b5ee28501f45a44bc1   # github.com/VoylinsGamedevJourney/gde_gozen（2026-11-21）
FFMPEG_COMMIT=5a1f107b                                   # FFmpeg release/7.1（GoZen のサブモジュールと同じ）
GODOT_CPP_COMMIT=b0e3b1e4b78a606f48d162898afb5eeda533d2a9 # godot-cpp（GoZen のサブモジュールと同じ）

work=${1:?作業フォルダーを指定してください}
repo=$(cd "$(dirname "$0")/../.." && pwd)
out="$repo/prototypes/09_strategy/addons/gde_gozen/bin"
jobs=$(nproc 2>/dev/null || echo 4)
mkdir -p "$work"
work=$(cd "$work" && pwd)

# FFmpeg は読むだけの部品にする。書き出し・ネット・外部ライブラリ（GPL のものも含む）は入れない。
FFMPEG_FLAGS=(--disable-shared --enable-static --enable-pic --disable-asm --quiet
	--disable-programs --disable-doc --disable-avdevice --disable-avfilter --disable-postproc
	--disable-encoders --disable-muxers --disable-network --disable-hwaccels
	--disable-bzlib --disable-lzma --disable-iconv)

fetch() {
	local dir=$1
	if [ ! -d "$dir/.git" ]; then
		git clone --quiet https://github.com/VoylinsGamedevJourney/gde_gozen "$dir"
	fi
	git -C "$dir" checkout --quiet "$GOZEN_COMMIT"
	git -C "$dir" submodule update --init --depth 50 ffmpeg godot_cpp
	git -C "$dir/ffmpeg" fetch --quiet --depth 50 origin "$FFMPEG_COMMIT" 2>/dev/null || true
	git -C "$dir/ffmpeg" checkout --quiet "$FFMPEG_COMMIT"
	git -C "$dir/godot_cpp" checkout --quiet "$GODOT_CPP_COMMIT"
	# 公式の SConstruct は libvpx・libaom・TLS もつなぐ。ここでは入れないので外す。
	python3 - "$dir/SConstruct" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('    env.Append(LIBS=["tls", "ssl", "crypto", "vpx", "aom"])\n\n    if arch != "arm64":', '    if arch != "arm64":', 1)
s = s.replace('    env.Append(LINKFLAGS=["-static"], LIBS=LIBS_COMMON)\n\n    env.Append(LIBS=["vpx", "aom"])', '    env.Append(LINKFLAGS=["-static"], LIBS=LIBS_COMMON)', 1)
s = s.replace('"mfuuid", "strmiids"],', '"mfuuid", "strmiids", "pthread"],', 1)
open(p, "w").write(s)
PY
}

build_linux() {
	local dir="$work/linux"
	fetch "$dir"
	(cd "$dir/ffmpeg" && rm -rf bin && ./configure --prefix="$dir/ffmpeg/bin" --enable-pthreads --extra-cflags=-fPIC \
		--disable-vaapi --disable-vdpau --disable-libdrm --disable-vulkan --disable-xlib --disable-libxcb --disable-sdl2 \
		"${FFMPEG_FLAGS[@]}" && make -j"$jobs" && make install)
	(cd "$dir" && scons platform=linux target=template_release arch=x86_64 -j"$jobs")
	install -m 755 "$dir/test_room/addons/gde_gozen/bin/libgozen.linux.template_release.x86_64.so" "$out/"
	strip --strip-unneeded "$out/libgozen.linux.template_release.x86_64.so"
}

build_windows() {
	local dir="$work/windows"
	fetch "$dir"
	(cd "$dir/ffmpeg" && rm -rf bin && ./configure --prefix="$dir/ffmpeg/bin" --arch=x86_64 --target-os=mingw32 \
		--enable-cross-compile --cross-prefix=x86_64-w64-mingw32- --extra-libs=-lpthread --extra-ldflags=-static \
		--extra-cflags=-fPIC "${FFMPEG_FLAGS[@]}" && make -j"$jobs" && make install)
	(cd "$dir" && scons platform=windows use_mingw=yes target=template_release arch=x86_64 -j"$jobs")
	install -m 755 "$dir/test_room/addons/gde_gozen/bin/libgozen.windows.template_release.x86_64.dll" "$out/"
	x86_64-w64-mingw32-strip --strip-unneeded "$out/libgozen.windows.template_release.x86_64.dll"
}

mkdir -p "$out"
build_linux
build_windows
(cd "$out" && sha256sum libgozen.* > SHA256SUMS)
echo "GDE GoZen を作りました：$out"
