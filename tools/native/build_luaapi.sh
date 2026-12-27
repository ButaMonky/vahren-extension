#!/usr/bin/env bash
# Godot LuaAPI（Lua 5.4 の GDExtension、MIT）を、決めた版のソースから作り直す。
# 作るもの：prototypes/09_strategy/addons/luaAPI/bin/ の Linux 用 .so と Windows 用 .dll（どちらも x86_64、release）。
# 使い方：bash tools/native/build_luaapi.sh <作業フォルダー>
# 要るもの：git, python3, scons, gcc/g++, mingw-w64（x86_64-w64-mingw32-g++）, strip, objdump。Linux（または WSL）で動かす。
#
# 元の版との違いは tools/native/luaapi/lua-jitnumbers.diff だけ（Lua 本体への小さな足し）。
# Lua の状態ごとに「小数で整数の値を "3.0" でなく "3" と書く」（LuaJIT・AviUtl2 と同じ書き方）を選べるようにし、
# debug.setjitnumbers(真偽) で切り替える。既定は切（今までの Lua 5.4 と同じ）なので、カットシーンのスクリプト制御
# （cutscene_script_control.gd が VM を作る時に入れる）のほかの Lua は何も変わらない。
set -euo pipefail

LUAAPI_COMMIT=edf4afe   # github.com/WeaselGames/godot_luaAPI v2.1-beta11
GODOT_CPP_COMMIT=78ffea5b136f3178c31cddb28f6b963ceaa89420  # LuaAPI のサブモジュールと同じ（godot-cpp 4.2）
LUA_COMMIT=cf08915d62e338c987b71c078b148490510e9fe7        # LuaAPI のサブモジュールと同じ（Lua 5.4.5）

work=${1:?作業フォルダーを指定してください}
repo=$(cd "$(dirname "$0")/../.." && pwd)
out="$repo/prototypes/09_strategy/addons/luaAPI/bin"
patch_file="$repo/tools/native/luaapi/lua-jitnumbers.diff"
jobs=$(nproc 2>/dev/null || echo 4)
mkdir -p "$work"
work=$(cd "$work" && pwd)

fetch() {
	local dir=$1
	if [ ! -d "$dir/.git" ]; then
		git clone --quiet https://github.com/WeaselGames/godot_luaAPI "$dir"
	fi
	git -C "$dir" checkout --quiet "$LUAAPI_COMMIT"
	git -C "$dir" submodule update --init --depth 50 external/godot-cpp external/lua
	git -C "$dir/external/godot-cpp" checkout --quiet "$GODOT_CPP_COMMIT"
	git -C "$dir/external/lua" checkout --quiet "$LUA_COMMIT"
	git -C "$dir/external/lua" checkout --quiet -- .
	git -C "$dir/external/lua" apply "$patch_file"
	# 足しの C の旗（LUAAPI_EXTRA_CCFLAGS）を Lua 本体と LuaAPI の両方に渡せるようにする。
	git -C "$dir" checkout --quiet -- external/SConscript
	python3 - "$dir/external/SConscript" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace("configure(env)\n", "configure(env)\nimport os\nenv.Append(CCFLAGS=os.environ.get('LUAAPI_EXTRA_CCFLAGS', '').split())\n", 1)
open(p, "w").write(s)
PY
}

build() {
	local platform=$1 dir="$work/$1"
	fetch "$dir"
	if [ "$platform" = windows ]; then
		(cd "$dir" && scons platform=windows use_mingw=yes target=template_release arch=x86_64 -j"$jobs")
	else
		# 古い glibc でも読めるように、数学の関数を古い版の記号に結ぶ（luaapi/glibc_compat.h）。
		local compat="$repo/tools/native/luaapi/glibc_compat.h"
		(cd "$dir" && LUAAPI_EXTRA_CCFLAGS="-include $compat" \
			scons platform=linux target=template_release arch=x86_64 -j"$jobs")
	fi
}

build linux
build windows
mkdir -p "$out"
install -m 644 "$work/linux/project/addons/luaAPI/bin/libluaapi.linux.template_release.x86_64.so" "$out/"
install -m 644 "$work/windows/project/addons/luaAPI/bin/libluaapi.windows.template_release.x86_64.dll" "$out/"
strip --strip-unneeded "$out/libluaapi.linux.template_release.x86_64.so"
x86_64-w64-mingw32-strip --strip-unneeded "$out/libluaapi.windows.template_release.x86_64.dll"
# 古い glibc の記号だけを使っているか確かめる（2.17 より新しい記号があれば止める）。
if objdump -T "$out/libluaapi.linux.template_release.x86_64.so" | grep -oE "GLIBC_2\.(1[89]|[2-9][0-9])" | grep -q .; then
	echo "Linux 用の部品が新しい glibc の記号を使っています" >&2
	exit 1
fi
(cd "$out" && sha256sum libluaapi.* > SHA256SUMS)
echo "Godot LuaAPI を作りました：$out"
