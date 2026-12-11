# CUTSCENE-TEXT-OBJECTS 段階③ フレーム入力 報告（2026-12-11）

## やったこと
- 新規 `cutscene_time_units.gd`：`to_frames` / `from_frames` / `parse`（"1.5"・"1.5秒"・"90f"・"90フレーム"、誤りは NAN）/ `label`（"90f（1.50秒）"、割り切れない値は "約1f（0.01秒）"）。保存は秒のまま。
- `cutscene_message.gd`：本文の `<w30f>`（フレーム指定の待ち）を解釈。小数・負・数なしの `<w…f>` は文字のまま。
- `cutscene_editor.gd`：秒とフレームの欄を横に並べ、片方を変えるともう片方が追従（`_number_with_frames` / `_add_time_pair`）。対象は 開始・終了・演出の長さ・キーの時刻・キーの移動量・目印の下見の待ち。目印の欄の「コマ」は「フレーム」に。フレームで入れた値は フレーム/60.0 の秒で保存（秒欄の刻みで丸めない）。
- 試験：`tests/check_cutscene_time_units.gd`（24 件）、`tests/editor_cutscene_time_units.gd`（18 件：フレーム30→0.5秒で保存・秒欄追従・元に戻す ほか）。
- `tests/editor_cutscene_length_ctrl_save.gd` の欄探し `_spin` を、横並びの行の中の秒欄も見つけるよう直した（欄が行に入ったため）。

## 試験結果
`check_cutscene_*`・`editor_cutscene_*`・`check_battle_cutscene*`・`check_battle_dialogue_pause` の 119 本のうち 86 本合格。
不合格 33 本は、変更前（この段階の前の版）でも同じく不合格（描画付き環境・ユーザーデータ・タイムアウトなど、この環境の制約。`editor_cutscene_background_parallax` は試験側の構文エラー）。この段階で新たに落ちたものは 0（`editor_cutscene_length_ctrl_save` は上の直しで合格）。
描画付き環境で、不合格だった 33 本を再確認する必要がある。

## 気づいたこと
- 「1コマ」「コマ表」（キーの表）の呼び名は目印ではないので変えていない（既存試験が文言で探す）。
- 粒子の寿命キーの時刻は % なので対象外。目印の一覧表示（"%.3f秒"）にフレームは足していない。
