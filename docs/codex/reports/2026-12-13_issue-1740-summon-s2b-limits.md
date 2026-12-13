# #1740 召喚 S2b：召喚の限度数（⑨）報告

担当：Claude Duet ／ 仕様：docs/codex/tasks/BATTLE-SUMMON-SKILLS.md §1.4 ⑨、§9.1、§12 S2（試験10〜12）

## 作ったもの
- **A 技の限度数**：`summon.limits` に最大8行。1行は `{what, by, span, max}`。
  - `what`：`uses`（使った回数）／`spawned`（出した数）／`alive`（今いる数）
  - `by`：`skill`／`caster`／`squad`／`side`／`field`
  - `max`：0〜9999 の整数、または `{stat, percent, add}`（stat は level・hp・atk・def・speed。percent の既定 100、add の既定 0）
  - `uses` の行は上限に届くと発動しない。ほかの行は「上限 − 今の数」の一番小さい値まで出す。
- **B Lua で数を読む**：`summon_count{what, by, span, unit, skill}`。発動条件の Lua と当たりの Lua で使える。
- **C 上限の増減**：状態の効果 `summon_limit`（最大4行 `{add, what?, skill?}`、重ね数ぶん掛ける）と Lua の `summon_limit_add(u, n[, {what, skill}])`（n は −99〜99、1回の実行で64件まで）。増減の合計は ±999 で止める。
- **途中保存**：`summon_counts` `[[what, by, key, count]]` と `summon_limit_adds` `[[unit, n, what, skill]]`。空のときは書かない。保存の版は上げない。

## 仕様にないので決めたこと（あとで変えやすい方を選んだ）
- 「技ごと」の鍵は技の ID（人材の戦闘技 `battle_skill` を部隊の `leader_skill_id` に入れ、`summon_options.skill` に書く）。ID がない技は `#種類番号`。
- Lua の `summon_unit` で出した召喚は、その Lua を持つ技の種類で数える。
- 今までの `alive_cap` は A の1行目（alive・skill）として読む。C++ 側の上限は 24 にして、数は GDScript 側で決める。
- 召喚の技は必ず発動条件の確認を通す（Lua がなくても限度数を見る）。
- 古いライブラリ（7番目の引数がない）では召喚の技を使わず、警告を1回だけ出す。
- Lua での増減は巻き戻しで戻さない（ほかの Lua の結果と同じ扱い）。
- `forever` は S6 の後で使えるようにする（今は入力の誤りとして知らせる）。

## 試験
- 新規 tests/check_summon_limits.gd：45 成功 / 0 失敗（試験10〜12：使った回数・出した数・今いる数の各範囲、能力値からの上限、2行の組み合わせ、Lua の数読み、状態と Lua での増減、巻き戻し、途中保存）
- 召喚・合図・巻き戻し・途中保存・Lua まわりの既存試験 32 本：すべて失敗 0
- tests/editor_ally_buff_skill.gd：合図の追加ボタン（#1608 から全部の技に付く）を回復の欄の期待に足した。本線でも同じ1件が失敗していた。
- 照合値（check_strategy・check_determinism）は変わらない。C++ の変更なし。
