# #1983 原作式の技：当たった時の光を、当たった相手の所に出す

## したこと
- 原作（0x551177 → 0x576F10）どおり、flash の光を当たった相手の所に出す。当たらずに消えた弾は光らない。
- C++：部品に `flash_hit`。当たりの処理で知らせ EV_CLASSIC_FLASH（a＝当たった相手、value＝部品の番号）を出す。見た目だけで、戦闘の計算・照合値は変わらない。
- battle_sim.gd：知らせを `classic_hit_flashes` に積む（表示側が読んで空にする。読まれなければ 512 件で古いものから捨てる）。
- battle_view.gd：消えた弾の所ではなく、`classic_hit_flashes` の相手の所に光を出す。

## 確かめたこと
- check_issue_1983_flash_hit（成功 4）、check_classic_shot_looks（成功 51）、check_classic_skill（成功 164）、check_classic_missile（成功 20）、check_battle_dialogue_pause（成功 13）、check_determinism（cb28a9fe94cc8b20）
