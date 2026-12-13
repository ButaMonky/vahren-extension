# 召喚と技 S5a：Lua の技の付け替えと変身（#1750）

仕様：docs/codex/tasks/BATTLE-SUMMON-SKILLS.md §4・§5.1・§5.2・§9・§12 S5。C++ の `transform_unit` と後から足す型（`form_type`）は段階 SA・S1 で入れ済み。

## 変えたこと
- `scripts/battle_unit_skills.gd`（新規）：戦闘の中の技の持ち方の係。
  - 今の姿（兵種と攻撃の技）は型から読む（出撃時に型ごとに記録）。別の表は持たない。
  - 付与・削除・変身の受け付け（`accept`）と、Lua が終わったあとの適用（`apply`。書いた順）。
  - ずっと残る変身（人材ごと）を覚え、途中保存の `lua_lasting_forms` に出し入れする。
- `scripts/skill_hit_lua.gd`：`unit_skills`・`skill_grant`・`skill_remove`・`skill_copy`・`transform`。受け付けると true。1回の実行で技の要求は16件まで。範囲は `"battle"`（省略）・`"permanent"`、日本語の `"戦闘中"`・`"ずっと"` も読む。
- `scripts/battle_sim.gd`：
  - 姿が替わったときの合図 `unit_form_changed`。巻き戻しで型が戻った人にも出す。
  - `returning_awakening`：Lua のずっと残る変身も戦果に入れる（覚醒と Lua のうち後に起きた方が残る）。
  - 途中保存に `lua_lasting_forms`（あるときだけ。版は上げない＝#1482 の開発中の保存方針）。
- `scripts/main.gd`：姿が替わった人の絵を覚醒と同じ方法で描き直す。
- `scripts/strategy/lua_author_reference.gd`：Lua 関数の一覧に5件足した（45→50）。
- 試験：`tests/check_skill_grant_battle.gd`（34件）・`tests/check_lua_transform.gd`（26件）。

## 仕様に書いていない点の決め方（あとで変えやすい方）
- 今の技は型から読むので、途中保存の `unit_skills` 欄（§9.1）は足していない。型（後から足した型を含む）が保存に入るので、読み込むと同じ技になる。
- 戦闘中の付け替えは巻き戻しで戻る（§9.2。型が戻るため）。`permanent` の変身は巻き戻しの区切り。
- まだ受け付けず false を返すもの（1回だけ警告）：
  - 常に効く技の付け外しと、常に効く技を持つ人の攻撃の技の付け替え（S5b）。
  - ずっと残る技の付与・削除（S6、作者の判断待ち）。
- 召喚物（写しを含む）・倒れた人・同じ姿への変身は false（C++ の `transform_unit` の決まりと同じ）。
- `transform` の `permanent` は人材の本人（その人材の部隊の隊長）だけ。人材でない兵は false。
- `skill_copy` は `from` が持っている技だけ写せる（省略すると `from` の攻撃の技）。`from` からは外れない。

## 確かめたこと
- 新しい試験 34/0・26/0。Lua 関数一覧のエディター試験 22/0。
- 照合値：check_strategy `9d4e0516a15f36f1`、check_determinism `cb28a9fe94cc8b20`（変化なし）。
- 回帰：補助の技・合図・召喚・巻き戻し・途中保存・対象選び・見本・覚醒・保存の足し算の試験はすべて成功。
- `editor_lasting_awakening`・`editor_awakening_keeps_person_bonuses` はこの環境では「空のクイックセーブ」で失敗するが、取り込み前の本線でも同じに失敗する（今回の変更とは関係なし）。
