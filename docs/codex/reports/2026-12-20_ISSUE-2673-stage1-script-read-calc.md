# #2673 段階1 報告：スクリプト制御の読む・計算する関数

- 仕様書：docs/codex/tasks/ISSUE-2673-stage1-script-read-calc.md
- 変更：`cutscene_script_control.gd`（Lua の関数と頭書きの読み手）、`cutscene_object_motion_effects.gd`（帯の開始・段・効果の並びを渡す、12行）、試験 `tests/cutscene_script_control_api.gd`（新規）

## できたこと
- obj の変数一式（sx・sy・sz・id・frame_s・frame_e など）と、sx・sy を物の拡大率・縦横比へ戻す換算
- rand（種が正なら物ごと、負なら共通）・rand1、getvalue（数・track.名前・3つ組・zoom・layerN・効果名と項目名）、getinfo・getoption・getpoint の既定値、interpolation（カトマル・ロム）
- RGB・HSV（3つの形）、OR・AND・XOR・SHIFT・bit ライブラリ、rotation、print・debug_print（1回100行まで）、global（全部の文で共用、1000項目まで）
- 頭書き `--track@` `--track0:` `--check@` `--color@` `--file@` `--select@` `--value@` `--dialog:` の既定値を変数へ。値は実行せずに読む
- 文から見える math・string・table・bit は読み取り専用（文の書き換えが次の文に残らない）
- 文の中の pcall で命令数の上限を握りつぶせないようにした（独立レビューの気づき）

## まだの所
- getvalue の「時刻・区間」の指定は今の値で代用。自分以外の段の値は nil
- `global` を演出の頭で空にする配線（`clear_global()` は用意済み、呼び出しは段階2で）
- 乱数は AviUtl2 と同じ値にはしない（作者方針：おおよそ同じ機能があればよい）

## 試験（Godot 4.7.2、Linux xvfb）
- cutscene_script_control_api：成功 107 失敗 0
- cutscene_script_control_draw：成功 30 失敗 0
- cutscene_object_motion_effects：成功 237 失敗 0（修正前の版で確認）
- 独立レビュー：承認
