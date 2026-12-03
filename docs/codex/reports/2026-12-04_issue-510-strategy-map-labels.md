# #510 戦略地図の名前の重なりと拠点の欄

- 担当：Claude
- 起点：3fecd10
- ブランチ：claude/strategy-map-labels

## 変えたこと
- 拠点の名前の札を、下・上・右・左の順に空いている場所へ置くようにした。選んでいる拠点の札を先に置く。画面の端からはみ出す場所は使わない。どこにも入らない札は描かず、拡大して間が空けばまた出る（密集した地図で札が重ならない）。
- 右の欄を「作品」（シナリオ名）と「拠点」の見出しに分けた。
- 拠点のIDは「ID：base_1」と小さく薄く出し、ツールチップで用途を説明する。
- 地方は入力欄の横に「選ぶ ▾」を付け、ほかの拠点で使っている地方を拠点の数つきで選べるようにした。新しい地方は今までどおり名前を打てば作れる。

保存の形は変えていない。

## 残り（この PR では未着手、#510 は開いたまま）
- 戦う地図の名前と小さい絵の表示。
- シナリオ名を「作品の設定」メニューへ移すこと（#506 のメニュー化と同じファイルなので、その順番に合わせる）。

## 変えたファイル
- prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
- prototypes/09_strategy/tests/editor_strategy_map_labels.gd（新規）

## 試験（Linux）
- editor_strategy_map_labels 12/0（新規。密集16拠点・拡大で再表示・画面の端を含む）
- editor_strategy_map_history 19/0（画面あり 20/0、画像で名前が重ならないことを確認）、editor_strategy_quick_save 6/0、check_strategy_person_editor 18/0、editor_blank_project_campaign 62/0、check_authored_scenario_roundtrip 19/0、check_portrait_expression 10/0、check_strategy_project_inspector 30/0、editor_story_route_inspector 9/0、editor_scenario_equipment 23/0

## 未確認
- Windows 実機での見た目。Windows での密集条件。
