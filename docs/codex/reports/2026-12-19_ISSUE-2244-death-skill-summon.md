# #2244（一部）倒れたときの技からの召喚

## 変えたこと
- C++（native/core）
  - `ClassicShot.death_line`：倒れたときの技（death_skill、原作の break）から出た弾とその後続（next・afterhit・collision・飛んでいく回復）に受け継ぐ印。
  - 召喚の注文（`ClassicBridge::summon_child`）：持ち主が倒れていれば呼ばない決まりはそのまま。ただし `death_line` の弾は倒れた後でも呼ぶ（原作の JOKER の break → joker_resummon。研究 REF_UNIT_EXP_SUMMON §18.7）。
  - 注文の実行（`resolve_classic_summons`）：予約が済んだ注文は、出る前に呼び手が倒れても取り消さない（原作 0x54F490〜0x54F71F・0x574F7C は親の生存を見ない。同 §18.1）。
  - `fire_classic_part(..., death_skill)`：倒れたときの技として撃つ。途中保存は版35のまま、弾の記録に `death_line` を足した。
- GDScript
  - `battle_sim.gd`：倒れたときの技を `death_skill=true` で撃つ。技の組を作るとき兵種の表を渡す（今までは渡しておらず、召喚の兵種が抜けて何も出なかった）。召喚を含めば、呼ばれたユニットの強さを入れる係を動かす。
  - `classic_skill.gd`：`fire_graph` に兵種の表（省略可）を足した。

## 元
作者 PC の Dot の未保存の変更（死亡時の技の系統）を、運営ユニット専用の条件（「止めを刺した afterhit の子孫だけ」）なしの一般の形にまとめ直した。保存の版上げ（36）はしない。

## 試験
- 新規 `check_issue_2244_death_summon` 5/0（直しを外すと「倒れた後に呼ぶ」が失敗することを確認）
- `check_issue_2034_death_skill` 6/0、`check_classic_afterdeath` 14/0、`check_classic_summon` 20/0、`check_classic_chain_summon` 31/0、`check_issue_2243_classic_summon_flash` 22/0、`check_opening_summon`・`check_test_death_grants` 失敗0、`check_classic_shot_looks` 71/0
- 照合値 cb28a9fe94cc8b20 / cff916ab0a8e1e91 不変。C++ 単体試験は既知の「32px」1件のみ失敗（変更前から）。

## 残り
- #2244 の本題（break と afterdeath の区別）は別。
- 途中保存から戻した直後は、倒れたときの技の召喚の強さの係が次の倒れたときの技まで動かない（呼ばれたユニットのレベルが素のまま）ことがある。
- Lua の fire（`_apply_fire_requests`）も兵種の表を渡していない（同じ抜け、別に直す）。
