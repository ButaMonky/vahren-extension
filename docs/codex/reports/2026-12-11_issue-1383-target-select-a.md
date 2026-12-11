# Issue #1383 成長⑤a：共通の対象選びと補助の技の発動（C++）

- ブランチ：claude/project-thread-3c1jb4（起点 d901b902）
- 仕様：docs/codex/tasks/BATTLE-TARGET-SELECT.md（§2・§6・§8 ⑤a）
- 担当：architect（実装）、reviewer（独立レビュー）、親（指摘の修正・試験・PR）

## したこと
- `battle_core` に対象を選ぶ関数を1か所だけ作った（基準×形×絞り込み×選び方、Lua で選ぶ口つき）。
- 補助の技 `resolve_ally_buffs` を回復の直後に動かす。補助の技が無い戦闘は今までと同じ処理順・乱数の消費。
- GDExtension に登録・選ぶ・通知を読む口を足した。
- 途中保存を版29に（人材の番号がある戦闘だけ。無ければ版28以下のまま）。復元のとき、保存しない型の値（対象選び・補助・目印・friendly_fire）は登録し直した今の値を残す。
- Linux .so と Windows .dll（MinGW）を作り直した。

## レビューで直した点
1. 復元で `friendly_fire` が 0 に戻っていた（以前からの問題）。登録し直した値を残すようにした。
2. `without_status` に名前の無い状態が来たら誰も選ばない（with_status と同じ扱い）。
3. GDExtension の引数検査（整数以外・int を越える値、無限・巨大な座標）。

## 仕様との違い（レビューで妥当と判断）
- `set_unit_person` は bool を返す（範囲外は偽）。
- 範囲を省いたときは reach＋射程の補正（今の回復と同じ）。
- 番号の -1 は「使わない」、それ以外の負は「名前が無い＝誰も当てはまらない」。⑤b では名前の無いものを -2 で渡す。
- 耐性で完全に防がれる人は「もうかかっている人」と同じ扱い（同じ人を選び続けないため）。

## 試験
- C++ 単体：target_select_test 66件成功・失敗0。unit_growth_test、friendly_fire_test、arrive_facing_test も成功。
- 変更前と変更後の C++ で回復役を含む戦闘を種3つで回し、照合値が同じ。
- Godot：戦闘・途中保存・成長の18本は失敗0。check_* 277本を基準と比べた結果は PR に書く。

## 残り
- 作者に Windows での起動確認を頼む（.dll が 2.21MB → 2.51MB に増えた。設定は template_release のまま）。
- ⑤b データと戦闘、⑤c スキルエディター、⑤d Lua。
