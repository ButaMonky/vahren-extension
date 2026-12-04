# #589（後半）試験戦闘の編成：部隊を足す・前回の編成を覚える

- 担当：Claude
- 起点：59220b6
- ブランチ：claude/test-battle-squads

## 変えたこと
- 編成の窓に「＋ 攻めの部隊を足す」「＋ 守りの部隊を足す」を足した。足した部隊は行ごとに隊長の兵種・兵の兵種・兵数を選べ、「×」で外せる。最大6部隊（上限で足すボタンを押せない）。人数の合計と配置区域の空きの検査は、陣営ごとに足した部隊も含めて数える。
- 読み込み（data_loader.gd の test_battle_stage）に任意の extra_squads を足した。従来の teams の2部隊はそのまま先頭に置き、追加の部隊はその後ろ。extra_squads がない従来の指定は今までどおり。
- 開始したときの編成を user://test_battle_setup.cfg に覚え、次に開いたときに戻す（地図にもセーブにも入れない）。使えない兵種が混ざっていたらその部分は既定のまま。

## 相談として残すこと
- 「作品の人材から選ぶ」：地図エディターは作品（シナリオ）を開いていないため、どの作品の人材を出すかを決める必要がある。

## 変えたファイル
- prototypes/09_strategy/scripts/editor/test_battle_setup.gd
- prototypes/09_strategy/scripts/data_loader.gd（test_battle_stage と上限の定数）
- prototypes/09_strategy/tests/editor_map_test_battle_roster.gd（前回の編成の記録を消してから始め、終わりに戻す）
- prototypes/09_strategy/tests/editor_test_battle_squads.gd（新規）

## 試験（Linux）
- editor_test_battle_squads 10/0（新規）
- editor_map_test_battle_roster 30/0（2回続けて実行しても 30/0）、editor_test_battle_setup_ux 7/0

## 未確認
- Windows 実機、追加の部隊を入れた試験戦闘の実際の起動（読み込みの部隊の並びまでは試験で確認）。
