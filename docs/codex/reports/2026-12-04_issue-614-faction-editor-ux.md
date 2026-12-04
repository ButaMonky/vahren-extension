# #614 勢力の画面

- 担当：Claude
- 起点：b60eeef
- ブランチ：claude/faction-editor-ux

## 変えたこと
- 「行動順の値」（0〜999）、「初期のお金」（1単位、端数を丸めない。どちらも欄の上限を超える既存の値をそのまま出し・直せる）、「中立（行動しない・遊ぶ人は選べない）」を画面で直せるようにした。それぞれツールチップで意味を書いた。中立は外すと項目ごと消す（保存の形を増やさない）。
- 「最初に遊ぶ人が選んでいる勢力（player）」の欄は出さない。タイトル画面（strategy_main.gd）が player を参照せず、選んだ勢力で上書きするため、動作を決めてから #591 の後に扱う。
- 「外す」を「削除…」にし、確認の窓の題名・ボタン・文を「削除」にそろえた。確認の文に使っている所の件数（拠点・人材・開始イベント）を出す（使われている勢力は従来どおり消せない）。
- 一覧（選択欄）の各勢力に色の印を付け、色を変えると印も変わる。
- 窓を広げた（560×420）。

保存の形（factions の initiative・money・player・neutral）は変えていない。左に一覧・右に設定の形にするのは #508（データベース窓）で他の画面とまとめて行う。

## 変えたファイル
- prototypes/09_strategy/scripts/strategy/scenario_faction_editor.gd
- prototypes/09_strategy/tests/check_strategy_new_project.gd（押すボタンの名前を「削除…」に）
- prototypes/09_strategy/tests/editor_faction_fields.gd（新規）

## 試験（Linux）
- editor_faction_fields 13/0（新規。欄の上限を超える既存の値（行動順1250・お金10000001）を隠さず出して直せる、端数のあるお金・1単位の入力・削除の確認の件数を含む）
- check_strategy_new_project 22/0、check_strategy_project_inspector 32/0

## 未確認
- Windows 実機での見た目。
