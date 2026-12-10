# #1140 配布用の形を作る（フォルダーごとの ZIP）

## 決めたこと（作者と相談 12/11）
- 配布は **1つの ZIP、起動するとタイトルで「遊ぶ／作る」**（制作ツールとゲームは今は一体）。
- Godot の普通の書き出し（EXE＋PCK）を試したところ、タイトルまでは動いたが、中身が読み取り専用になり「作る」の保存と、元のファイルのまま読む絵・曲（約38か所）が失敗した。作者と相談して **今は「フォルダーごと」配り、PCK 版は後で直して作る** ことにした。

## 作ったもの
- `tools/release/build_release.sh`：リポジトリの `prototypes/09_strategy` を取り出し、取り込み（`.godot/imported`）を作り、Godot 4.7.2 公式の Windows 版と、起動用の `遊ぶ・作る.bat`・`はじめに.txt`・ライセンス一式をまとめて ZIP にする。
- `tools/release/はじめに.txt`、`docs/release.md`（作り方と理由）。
- `prototypes/09_strategy/export_presets.cfg`：後の PCK 版のための Windows・Linux の書き出し設定（今は使わない）。
- `.gitignore` に `/build/`。

## 確かめたこと（作業用の環境）
- 作った ZIP（124 MB）の中の `game/` を、Linux 版の Godot で `--path` 起動：タイトル画面（ゲームを選ぶ）が出る。曲・絵の元ファイルが読め、`res://library` に書け、C++ の部品（PaintNative・AudioNative）と LuaAPI が読み込める。
- 同じ `game/` に試験を写して動かした：editor_new_map_dialog 6/0、editor_map_tabs 86/0（新しい地図・タブ・保存）。soak_strategy_ui（戦略の通し）は、ZIP 版も本線も最後の「戦闘画面で1回戦う」所で20分以上進まなかった（本線でも同じなので ZIP の問題ではない。別に調べる）。
- Windows の実機での起動はまだ（作業用の環境に Windows が無い）。作者に試してもらう。

## まだのもの
- PCK 版（遊ぶだけの小さな版）。保存先の移動と読み方の修正が要る。
- 版を上げたときに、作者が game/ の中で作ったものを引き継ぐ手順（今は「はじめに.txt」で写してから入れ替えるよう案内）。
