# #1223 未記入の選択肢がプレイヤーに空白のボタンとして出る

## 決めたこと
- `scenario_event.gd` に `empty_choice_rows()`（文字が空・空白だけの選択肢を「場面ID・何行目」で返す）を足した。`validate()` では止めない（下書きとして保存・読み込みでき、古い作品も開いて直せる）。
- **作者画面**：選択肢の文字の欄に「プレイヤーに見せる文字（必須）」の薄い字。空の行の下に「⚠ この選択肢の文字が空です…」。
- **作品の検査**：「選択肢の場面『ask』の 3 行目の文字が空です…」を、場面へ飛べる形で出す。
- **下見**：空の行があると下見を始めず、その場面を選んで行番号を知らせる。
- **遊ぶ画面**：古い作品で空の行が残っていても、空白のボタンは出さない。
- Lua値が空の正常な選択肢、冒頭へ戻す分岐、行き先は変えない（自動で書き換えない）。

## 変えたファイル
- `scripts/strategy/scenario_event.gd`・`scenario_project_inspector.gd`・`scenario_event_editor.gd`・`scenario_event_view.gd`
- `tests/editor_event_empty_choice.gd`（新しい試験）

## 試験
editor_event_empty_choice 8/0、check_strategy_project_inspector 32/0、editor_event_preview_entry 22/0、editor_event_duplicate 15/0、editor_event_insert_scene 17/0、check_portable_scenario 27/0、check_authored_scenario_roundtrip 54/0、editor_strategy_event_trigger 31/0 ほか。同梱データに空の選択肢はない（検査を確認）。
