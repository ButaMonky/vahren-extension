#!/bin/bash
# 試作06 以降の C++ 部分（GDExtension）を組み立てる（作業用の Linux 環境で使う）。
#   必要なもの：g++、mingw-w64（Windows 用の .dll を作る）、scons、godot-cpp（4.5 の版）
#   使い方：tools/build_native.sh prototypes/06_native
# できるもの：<プロジェクト>/bin/libbattle.linux.x86_64.so と libbattle.windows.x86_64.dll
set -e
PROJ="${1:-prototypes/06_native}"
GODOT_CPP="${GODOT_CPP:-$HOME/godot-cpp}"
PROFILE="$(cd "$(dirname "$0")" && pwd)/godot_cpp_build_profile.json"
if [ ! -d "$GODOT_CPP" ]; then
  git clone --depth 1 -b 4.5 https://github.com/godotengine/godot-cpp "$GODOT_CPP"
fi
cd "$PROJ/native"
export GODOT_CPP
scons platform=linux target=template_release build_profile="$PROFILE" -j"$(nproc)"
scons platform=windows use_mingw=yes target=template_release build_profile="$PROFILE" -j"$(nproc)"
ls -la ../bin
