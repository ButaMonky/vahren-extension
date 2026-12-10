#!/bin/bash
# 配布用の ZIP を作る（作者の決定 12/11：今は「フォルダーごと」配る。後で PCK 版も作る）。
# 中身：
#   遊ぶ・作る.bat              … ダブルクリックで起動（タイトルで「遊ぶ／作る」を選ぶ）
#   はじめに.txt                … 使い方と、借りている部品の説明
#   godot/                      … Godot 本体（MIT ライセンス。改造していない公式版）
#   game/                       … このリポジトリの prototypes/09_strategy（試験・道具・C++ の元は除く）
# 使い方：tools/release/build_release.sh <Godot の Windows 版 zip> [出力先フォルダー]
# 作業用の環境（Linux）で動かす。中で godot（Linux 版）を使って取り込み（.godot/imported）を作る。
set -euo pipefail
GODOT_WIN_ZIP="${1:?Godot_v4.7.2-stable_win64.exe.zip を指定してください}"
OUT="${2:-$(pwd)/build/release}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
VERSION="$(cd "$ROOT" && git describe --always --dirty)"
NAME="vahren-extension-${VERSION}"
STAGE="$OUT/$NAME"
rm -rf "$STAGE" && mkdir -p "$STAGE/game" "$STAGE/godot"

# 1) 作品のフォルダー（リポジトリに入っているファイルだけ。手元の曲などは入らない）
(cd "$ROOT" && git archive HEAD prototypes/09_strategy) | tar -x -C "$STAGE"
mv "$STAGE/prototypes/09_strategy/"* "$STAGE/game/" && rm -rf "$STAGE/prototypes"
# C++ の部品（bin/ の .dll）が借りている部品のライセンスは、元（native/）を消す前に licenses/ へ写す
mkdir -p "$STAGE/game/licenses"
T="$STAGE/game/native/third_party"
cp "$T/README.md" "$STAGE/game/licenses/借りた部品の一覧.md"
cp "$T/miniaudio/LICENSE" "$STAGE/game/licenses/miniaudio_stb_vorbis_verblib.txt"
cp "$T/signalsmith/LICENSE_stretch.txt" "$STAGE/game/licenses/signalsmith_stretch.txt"
cp "$T/signalsmith/LICENSE_linear.txt" "$STAGE/game/licenses/signalsmith_linear.txt"
cp "$T/bullet/LICENSE.txt" "$STAGE/game/licenses/bullet.txt"
cp "$STAGE/game/addons/luaAPI/LICENSE" "$STAGE/game/licenses/luaAPI.txt"
(cd "$STAGE/game" && rm -rf tests tools native *.bat recent.json data/audio/local)

# 2) 取り込み（.godot/imported）を作っておく。無いと起動時に絵が読めない。
godot --headless --path "$STAGE/game" --import > "$OUT/import.log" 2>&1 || true
rm -rf "$STAGE/game/.godot/editor" "$STAGE/game/.godot/shader_cache"
test -f "$STAGE/game/.godot/global_script_class_cache.cfg" || { echo "取り込みに失敗しました（$OUT/import.log）"; exit 1; }

# 3) Godot 本体と、そのライセンス
unzip -q -o "$GODOT_WIN_ZIP" -d "$STAGE/godot"
GODOT_EXE="$(cd "$STAGE/godot" && ls Godot_v*_win64.exe | head -1)"
cat > "$OUT/license_dump.gd" <<'GD'
extends SceneTree
func _initialize() -> void:
	var text := "Godot Engine のライセンス\n\n" + Engine.get_license_text() + "\n\n---- Godot が使っている部品 ----\n"
	for part: Dictionary in Engine.get_copyright_info():
		text += "\n" + String(part.name) + "\n"
		for item: Dictionary in part.parts:
			text += "  " + ", ".join(item.copyright) + "（" + String(item.license) + "）\n"
	var licenses := Engine.get_license_info()
	for key: String in licenses:
		text += "\n==== " + key + " ====\n" + String(licenses[key]) + "\n"
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(text)
	quit()
GD
godot --headless --script "$OUT/license_dump.gd" -- "$STAGE/godot/LICENSE.txt" > /dev/null 2>&1
test -s "$STAGE/godot/LICENSE.txt"

# 4) 起動用の bat と説明
printf '@echo off\r\ncd /d "%%~dp0"\r\nstart "" "godot\\%s" --path "game"\r\n' "$GODOT_EXE" > "$STAGE/遊ぶ・作る.bat"
cp "$ROOT/tools/release/はじめに.txt" "$STAGE/はじめに.txt"
sed -i "s/{VERSION}/$VERSION/" "$STAGE/はじめに.txt"
sed -i 's/$/\r/' "$STAGE/はじめに.txt"

# 5) ZIP
(cd "$OUT" && rm -f "$NAME.zip" && zip -qr "$NAME.zip" "$NAME")
echo "$OUT/$NAME.zip"
