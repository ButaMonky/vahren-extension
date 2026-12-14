# #2074 テスト戦闘の編成画面にかかしを足す

## したこと
- `data/test_units.json`：テスト用の兵種の置き場。かかし（test_scarecrow）を書いた。体力 1000000、ほかの能力は 0、耐性（consti）は書かない＝全部普通、技は無い。
  - 攻撃 0 でも最低ダメージが入るので、攻撃の間隔（cooldown）をとても長くして一度も攻撃しないようにした。
  - 移動の速さは数の move（0）、動き方は movetype（foot）で書いた。新方式（"combat": "vt"）の作品では speed が行動の速さになるので、speed で書くと移動の速さが既定の 1 になってしまう。
- `scripts/test_battle_squads.gd` の `with_test_units`、`scripts/test_battle_picker.gd`：どの戦場を選んでも一覧にテスト用の兵種を足す（戦場に同じ名前の兵種があればそちら）。
- `assets/chips/scarecrow_0.png`・`_1.png`：かかしの絵（32×32、陣営ごとに服の色が違う）。

## 確かめたこと
- tests/check_issue_2058_unit_picker.gd 26 件通過（古い方式・新方式とも速さ 0・攻撃 0、殴られても攻撃し返さず歩かない）。check_determinism の照合値は変わらない。
- 作者の PC の大きなデータでも、作品の隊長と戦わせて 30 秒、相手の体力は減らず、かかしはほぼ動かないことを確かめた（押されて 0.5 マスほどずれることはある）。
