# #1173 台詞に合わせた話し手の動き

仕様：`docs/codex/tasks/CUTSCENE-DECIDED-2026-12-24.md` の「共通の決まり」と「5. #1173」。

## 変えたこと（`prototypes/09_strategy/`）
- 新規 `scripts/strategy/cutscene_line_motion.gd`：今出ている台詞の動きを集める計算、型の検査、設定欄。
- `cutscene_sample.gd`：`line_motion` の検査、立ち絵の姿への反映、`expression_axes` に動きの一覧を渡す引数。
- `cutscene_canvas.gd`・`cutscene_object_geometry.gd`：絵と選択枠に同じ動きを渡す。
- `cutscene_editor.gd`：テキストの設定に呼び出し1行。
- 保存の形は、テキスト帯の `line_motion`（動きを選んだときだけ）。「動かす立ち絵」だけ選んだ状態は作品に書かない。

## 試験（Linux、Godot 4.7.2、xvfb）
| 試験 | 成功/失敗 |
|---|---|
| check_cutscene_line_motion（新規） | 19/0 |
| editor_cutscene_line_motion（新規） | 22/0 |
| editor_cutscene_text_objects | 8/0 |
| check_cutscene_text_objects | 48/0 |
| check_cutscene_text_waits | 27/0 |
| check_portrait_expression | 10/0 |
| check_named_portrait_expression_controls | 25/0 |
| editor_named_portrait_expressions | 36/0 |
| check_expression_bone_emitter | 7/0 |
| check_dialogue_resume_by_text | 64/0 |
| check_event_view_click_wait | 17/0 |
| check_cutscene_run_during_wait | 15/0 |
| check_cutscene_scene_waits | 71/0 |
| check_cutscene_bone_emitter | 25/0 |
| check_cutscene_object_geometry | 10/0 |

- `tools/run_tests.ps1`（全部の試験）は、PowerShell が無いので未実施。
- 画面の画像は、親の指示により付けていない。

## 残り（仕様で対象外）
- 場面を使わない簡易の「会話」は対象外。
- 骨に付けた粒子は、この動きには付いて行かない（設定欄にも書いた）。
