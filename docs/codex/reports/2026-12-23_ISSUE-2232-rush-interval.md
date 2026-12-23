# #2232 連射の間隔の既定5と、連射の角度

## 原作の決まり（Issue と研究 PR #54・#90・#94・#127 から）
- rush_interval：書かない・0 は 5、−1・off は 0（同じ更新で全部出す）、−2 以下はそのまま（1更新に1発）。正の数はそのまま。
- 角度：rush_degree が 0 でなければ固定間隔の角度だけを使い、rush_random_degree は使わない（0x550223–288）。中央補正は整数 trunc(rush_degree×(rush−1)/2)。
- 固定角が無いときの乱数角は trunc(乱数×幅) − 幅/2（整数）。幅120 なら −60〜+59 度（0x5502A8–2E4）。Ex は ±幅（約2倍）だった。

## 直し方
- `scripts/classic_skill.gd`：`rush_interval_value` を足し、C++ へ渡す前に上の読み方で直す。編集画面の説明文も更新。
- `native/godot/battle_native_classic.cpp`・`native/core/classic_core.h`：既定値を 5 にし、負の値を受け取る。
- `native/core/classic_core.cpp`：負の間隔は1コマに1発。印の無い一般の部品も、固定角があれば乱数角を引かない・中央補正を整数にする。撃つ順（回る向き）は変更前の Ex のまま（`vt_chain` などの互換の枝とは逆。原作の実戦でどちらが正しいかは未確認で、別に照合する）。乱数角は原作の式で、固定角の無い `vt_chain`・放射の中継・射程端の部品にも効く（幅が半分になる）。

## 作品への影響
- これまで rush_interval を書かずに、または 0 と書いて連射していた部品（Lua の shot も含む）は、同時発射から 5 コマおきに変わる。同時に出したいときは −1（または off）を書く。リポジトリ内の見本データに該当する部品は無かった（試験の1件 `classic_shot_test` の follow は明示の 0 に直した）。
- 乱数角の幅が半分になる。固定角と乱数角を両方書いた部品は、乱数角が効かなくなる。

## 確かめたこと
- 新しい試験：`native/core_tests/issue_2232_rush_interval_test.cpp`（間隔4件・角度2件）、`tests/check_issue_2232_rush_interval.gd`（読み方13件）。
- C++ 単体試験 31 成功 / 1 失敗（`classic_battle_test` の召喚の位置、変更前からの失敗）。
- check_classic_* 全30本、連射を使う check_drop_relay・check_joint_reverse・check_radial_clock・check_issue_1883_classic_shot_ids など、照合値の7本（check_determinism ほか）が成功。
- `.so`／`.dll` は作り直した。
- 未確認：連射中に術者が動いたときの発射位置（Issue の別の受入）、原作の実戦との見比べ、Windows 実機。
