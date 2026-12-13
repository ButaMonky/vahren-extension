# #1956 原作式の技：send_image_degree と rotate

## したこと
- 原作を解析した（仕様 CLASSIC-SKILL.md §2.31）。send_image_degree が on の部品は、次の部品を絵の角度の向きへ出す。
  絵の角度は出たときの進む向きから始まり、rotate（度／コマ）を毎コマ足す。
- C++：部品に rotate・send_image_degree、弾に image_angle（途中保存の版35の終わり）。`spawn_next` で向きを選ぶ。
- GDScript：`native_part` が send_image_degree と数の rotate を渡す。

## 確かめたこと
- C++ の classic_shot_test（#1956 の2件を足した。すべて ok）。
- check_issue_1915_classic_homing（渡す欄の2件を足した）と、原作式の技・途中保存・照合値の試験。

## 仮のところ
- 回さない絵（rotate 0）の絵の角度は、進む向きと同じとした（d360 の技はこれで原作と同じ）。
