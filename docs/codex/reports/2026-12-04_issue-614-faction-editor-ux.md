# #614 勢力の画面

- 担当：Claude
- 起点：b60eeef
- ブランチ：claude/faction-editor-ux

## 変えたこと
- 「行動順の値」（0〜999）、「初期のお金」、「最初に遊ぶ人が選んでいる勢力」（1つだけ。付けるとほかの勢力の印が外れる）、「中立（行動しない・遊ぶ人は選べない）」を画面で直せるようにした。それぞれツールチップで意味を書いた。中立・最初の勢力は外すと項目ごと消す（保存の形を増やさない）。
- 「外す」を「削除…」にし、確認の窓の題名・ボタン・文を「削除」にそろえた（使われている勢力は従来どおり消せない）。
- 一覧（選択欄）の各勢力に色の印を付け、色を変えると印も変わる。
- 窓を広げた（560×420）。

保存の形（factions の initiative・money・player・neutral）は変えていない。左に一覧・右に設定の形にするのは #508（データベース窓）で他の画面とまとめて行う。

## 変えたファイル
- prototypes/09_strategy/scripts/strategy/scenario_faction_editor.gd
- prototypes/09_strategy/tests/check_strategy_new_project.gd（押すボタンの名前を「削除…」に）
- prototypes/09_strategy/tests/editor_faction_fields.gd（新規）

## 試験（Linux）
- editor_faction_fields 10/0（新規、画面ありで画像確認）
- check_strategy_new_project 22/0、check_strategy_project_inspector 32/0

## 未確認
- Windows 実機での見た目。
