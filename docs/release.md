# 配布の作り方（#1140）

作者の決定（2026-12-11）：**今は「フォルダーごと」配る。遊ぶだけの小さな PCK 版は後で作る。**

## なぜフォルダーごとか
Godot の普通の書き出し（EXE＋PCK）では中身が読み取り専用になる。今のコードは
- 作った地図・素材を `res://library` などへ保存する
- 絵や曲を `Image.load_from_file` などで元のファイルのまま読む（約38か所）

ので、PCK 版では「作る」の保存と、それらの読み込みが失敗する（作業用の環境で書き出して確かめた）。
フォルダーごとなら、今の `遊ぶ.bat` と同じ動き（Godot 本体＋作品のフォルダー）で、遊ぶ・作るの両方がそのまま使える。

## ZIP の中身
```
vahren-extension-<版>/
  遊ぶ・作る.bat     … godot\Godot_v4.7.2-stable_win64.exe --path game で起動
  はじめに.txt       … 使い方・借りた部品
  godot/             … Godot 4.7.2 公式版（MIT）と LICENSE.txt（Godot と、その部品のライセンス）
  game/              … prototypes/09_strategy（tests・tools・native・*.bat・手元の曲 data/audio/local は除く）
    .godot/          … 取り込み済みの絵（無いと起動時に絵が読めない）
    licenses/        … C++ の部品（miniaudio・stb_vorbis・Signalsmith・Bullet）と luaAPI のライセンス
```
リポジトリに入っているファイルだけを `git archive` で取り出すので、手元だけの曲や MMD は入らない。

## 作り方（作業用の環境＝Linux）
1. Godot の Windows 版 `Godot_v4.7.2-stable_win64.exe.zip` を公式（GitHub の godotengine/godot のリリース）から用意する。
2. `tools/release/build_release.sh <その zip> [出力先]` を動かす（既定の出力先は `build/release/`）。
3. 出てきた `vahren-extension-<版>.zip` を配る。

## PCK 版（後で）
`prototypes/09_strategy/export_presets.cfg` に Windows と Linux の書き出し設定を入れてある。
PCK 版にするには、保存先をユーザーのフォルダー（`user://`）へ移し、元のファイルのまま読む所を直す必要がある。
