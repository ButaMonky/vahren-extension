# #2817 地図を切り替えた後の保存で、保存に入らない型の欄が既定値に戻る

## 再現
新しい試験 `tests/check_issue_2817_switch_type_fields.gd`（#1992 の「HP が減ると逃げる」と同じ自作の組み）。地図を切り替えた後の途中保存を
別の戦闘で読み戻すと、逃げる兵種（retreat_hp_pct 90）が逃げなかった（x 12.9）。切替の無い保存では逃げる（対照）。

## 原因
地図切替の後の保存を読むときは、開始時の状態から新しい計算（`battle_sim.gd` の `_checkpoint_candidate`）を作る。新しい計算の C++ は
途中保存から型を読むが、途中保存に入らない型の欄（逃げる・押し合いの半径・召喚の上限・friendly_fire・合図 HA・召喚 SA の deferred など）は既定値になる。
ふつうの読み戻しは C++ の `restore_checkpoint` が「今の値を残す」で写しているが、新しい計算には写す元の値が無かった。

## 直し方
- C++：`restore_checkpoint` の中の「今の値を残す」欄の写しを `Battle::keep_registered` に分け、同じ欄を写す `Battle::adopt_registered(from)` を足した
  （型・状態は新しい計算にある数だけ。規則の新方式の欄・動き方の調整値も写す。目印は新しい計算が登録し直すので写さない）。欄の一覧は1か所なので、今後欄を足すときも両方に効く。
- GDScript：`BattleNative.adopt_registered_from(other)` を `_checkpoint_candidate` で、開始時の状態を読んで原作式の技を登録し直した直後に呼ぶ。
- 原作式の技の表（部品の並び）は写さない（#2770 の呼び出しの繰り返しのまま。後から足した型の部品と番号がずれないように）。
- レビューの指摘で、写す欄に兵の強さ（兵種の strength、`army_strength`）を足した。これはふつうの読み戻しでも以前から漏れていた。
- 保存形式は変えていない。同梱の `bin/libbattle.linux.x86_64.so` と `bin/libbattle.windows.x86_64.dll` を組み直した。

## 試験
- check_issue_2817_switch_type_fields 8/0（修正前は1件失敗）。
- `core_tests/run_all.sh`：成功 34・失敗 1（classic_battle_test の召喚1件は変更前からの既知の失敗）。
- Godot（Linux、組み直した .so）：check_issue_2770_switch_classic 18/0、check_issue_2672_learn_skills 68/0、check_issue_2530_checkpoint 16/0、
  check_battle_checkpoint 26/0、check_durable_map_switch 37/0、check_checkpoint_objects 16/0、check_battle_rewind 101/0、check_summon_options 55/0、
  check_issue_1992_retreat 4/0、check_vt_status 44/0、check_battle_hooks_cast 39/0、check_issue_2722_switch_arrive 8/0。

## 残り
- 試験で確かめた欄は「逃げる」だけ（ほかの欄は同じ一覧で写す）。
- 範囲外で見つけた全軍の撤退の閾値の件は別の Issue に分けた。
