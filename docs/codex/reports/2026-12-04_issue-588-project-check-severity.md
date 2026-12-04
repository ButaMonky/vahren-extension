# #588（前半）作品の検査：重さと種類・件数・絞り込み

- 担当：Claude
- 起点：bdf5434
- ブランチ：claude/project-check-severity

## 変えたこと
- 各行の頭に重さ（［誤り］＝遊べなくなる所、［注意］＝遊べるが直した方がよい所）と種類（拠点・勢力・人材・兵種・装備・技・イベント・演出）を出し、誤りは赤・注意は黄の文字にした。文が種類の名前で始まるときは、種類を重ねて書かない。
- 見出しを「確認する項目 6 件（誤り 2・注意 4）」のように分けた。
- 右上に「すべて／誤りだけ／注意だけ」の絞り込みを足した。絞り込んだ一覧でも、ダブルクリック・「問題の場所へ」は選んだ行の場所へ移る。
- 重さは、演出の時間の検査（track を持つもの）を注意、それ以外を誤りとした。演出の時間の検査の結果に severity: warning を入れた。欠落素材の修復の一覧は今までどおりの表示。

## 残り（#588 は開いたまま）
- 窓を閉じずに使える欄にし、場所へ移っても一覧を残す・もう一度検査。戦略エディターのメニュー化（#506）の後に行う。
- 保存・試遊の前に誤りがあれば知らせる。

## 変えたファイル
- prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
- prototypes/09_strategy/tests/editor_project_check_severity.gd（新規）

## 試験（Linux）
- editor_project_check_severity 9/0（新規）
- check_strategy_project_inspector 32/0（画面ありで画像確認）、editor_scenario_asset_repair 44/0、editor_story_route_inspector 9/0、editor_cutscene_timeline_diagnostics 22/0

## 未確認
- Windows 実機での見た目。
