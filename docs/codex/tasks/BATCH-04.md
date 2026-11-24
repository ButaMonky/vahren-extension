# BATCH-04：モードで切り替わる画面・真上の画面・真横の断面の窓（036 → 037 → 038）

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` にこの文書を入れたコミットがあること）
- 設計の元：Claude Docs ではなく、この文書と各仕様書（D-04 をユーザーと決めた内容）。設定項目の棚卸しは `docs/codex/reports/ui-inventory.md`（PR #24）。

## 今回から進め方が変わります（大事）
- **見本の差分（.diff）はありません。** 仕様書に書いた「データの形・関数の名前と引数・画面の決まり」の通りに、**Codex が自分で実装します**。
- **合格の試験も Codex が書きます。** 各仕様書の「試験で確かめること」の項目を**1つ残らず**試験にしてください（1 項目 = 1 つ以上の check）。項目を減らしたり、ゆるめたり（期待値を結果に合わせて書き換える）してはいけません。
- 書いた試験と、今までの全部の試験と照合値が通るまで、自分で直してください。通らない理由が「仕様書どおりにすると矛盾する」なら、直さずに止まって報告してください（1 章の 5）。
- 仕様書に書いていないことを自分で足さない。迷ったら、いちばん小さく素直な作り方にして、報告書の「決めたこと」に書く。

## 0. やること
| 順 | 仕様書 | 作業ブランチ | 元にするブランチ |
|---|---|---|---|
| 1 | `TASK-036_modes.md` | `codex/TASK-036-modes` | `prototypes-02-09` |
| 2 | `TASK-037_top-view.md` | `codex/TASK-037-top-view` | `codex/TASK-036-modes` |
| 3 | `TASK-038_section.md` | `codex/TASK-038-section` | `codex/TASK-037-top-view` |

## 1. 決まり（BATCH-03 と同じ所は短く）
1. 1 作業 = 1 ブランチ = 1 PR = 1 報告書。2 番目からは前の作業のブランチから作り、PR の行き先も前の作業のブランチ。PR の本文の最初の行に `BATCH-04 の n 番目`。
2. 各作業の「確認の手順」を全部やり、出力をそのまま報告書に貼る。`check_scope.py` の `--base` は元にしたブランチ。
3. 試験の出力に `ERROR`・`SCRIPT ERROR`・`WARNING: ... leaked`・「できませんでした」・「いいえ」・`NG` が出たら、終了コードが 0 でも失敗。**自分で書いた試験が原因なら自分で直してよい**（試験で作った部品は最後に `free()` か `queue_free()` する。木に入れない Window・Popup・MenuButton は必ず消す）。
4. 試験が `library/` や `data/maps/` に作った一時ファイルは消す。コミットに入れない。
5. 仕様書どおりに作ると今までの試験が通らない、仕様書の中で矛盾がある、などで先へ進めないときは止まる。報告書に何が起きたかを書いて push し、題に `【停止】` を付けた PR を作る。
6. 今までの道具の番号（`ed.tools` の並び）と、今までの試験は変えない（`tests/` の今あるファイルは変えてはいけない）。
7. 最後に、3 つの PR の番号と、各作業の照合値・成功数の行を 1 つの表にして返事に書く。

## 2. 照合値（どの作業の後でも変わらないもの）
`check_determinism` `cb28a9fe94cc8b20`／`check_switch` `cff916ab0a8e1e91`／`check_strategy` `dcedb91280542acf`／`check_climb` `13ab8986ad71cb77`／`check_effects` `82ce807572a4cf71`／`check_terrain_effects` `e98d8714e5bed192`／`check_move_types` `e451754a4e21329a`

## 3. 今までの試験（各作業の確認の手順で全部動かす）
画面あり：`editor_contours`（21）`editor_mask`（24）`editor_height_fix`（22）`editor_height_brush`（29）`editor_height_tools`（29）`editor_map_settings`（39）`editor_tile_import`（56）`editor_tile_make`（43）`editor_terrain_panel`（42）`editor_effects_panel`（38）`editor_history`（34）`editor_authoring`（34）`editor_check` `editor_marks` `editor_objects` `editor_gimmick` `editor_fort` `editor_codex_01`（OK 40）
画面なし：上の照合値の 7 本と `check_effect_data`（31）`check_structures`
