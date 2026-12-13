# #1915 原作式の技：homing の言葉と撃ち手にくっつく弾、center=end

## 何をしたか
- 原作（Vahren.exe の読み込み 0x59B2FB、弾の毎コマ 0x54C57C・0x54CE5D）を読み、homing の言葉（on・fix・hold・origin）を数にした。今までは言葉を 0（追いかけない）として扱っていたので、homing=on などの技が追いかけなかった。
- origin（負）は撃ち手の方へ向く（戻ってくる弾）。
- 速さ 0 で homing のある弾は撃ち手にくっつく（振る技・まとう技など）。fix はずれを保ち、hold は撃ち手の向きへ回る。
- center=end は絵の向きへ h の半分前に出す。
- start_degree_fix：homing2 で向きを直し始めるコマ（原作 0x54D03F）。
- start_degree_turnunit：弾を出すとき撃ち手をその向きへ向ける（原作 0x548C65）。
- resize_x・resize_y：resize_w・resize_h の別名だった（原作 0x59D7E1）。今まで「位置の変化」として効いていなかった（約750個の技）。
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.26。

## 決めたこと
- くっつく弾は、原作の movetype の印のない（まっすぐの）弾だけにした。原作もこの分かれ道の前で movetype の印を見ている。
- center=off の d360 の弾の出る位置（原作は条件の印 [esp+0x4f] が未確認）は今回変えていない。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ の classic_shot_test（#1915 の 7 件を追加） | すべて ok |
| check_issue_1915_classic_homing（新しい） | 9 / 失敗 0 |
| 回帰：check_classic*・check_issue_18*・check_issue_19*・check_battle_checkpoint*・check_vt*・check_on_hit_status・check_combat_skill*・golden* | 失敗 0 |
