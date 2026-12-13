# #1779 移植 S6b：ずっと数える召喚の限度数（span: forever）

Claude Duet 担当。#1482 の召喚・技の移植の段階 S6 の後半（前半は #1773）。

## 作ったもの
- 召喚の限度数の行（`summon.limits`）と Lua の `summon_count{...}` で `span: "forever"` を使える。`alive` と `forever` の組は誤り。知らない span も誤り。
- 新規 `scripts/summon_forever.gd`：戦略の保存での数えの表 `{what: {枠: 数}}` の検査・足し算。
  - 人材の `summon_forever`：枠 `caster`・`squad`（その人材が隊長の部隊）・`skill:技ID`。
  - 勢力の `summon_forever`：枠 `side`。
  - 作品全体（戦略の保存の一番上）の `summon_forever`：枠 `field`。
- 戦闘（`battle_summons.gd`）：ステージの `_summon_forever` から戦闘の前までの数えを読み、この戦闘で増えた分を別に持つ。上限は「前までの数え＋この戦闘の分」で見る。戦闘の途中保存には増えた分だけを `summon_forever` として入れる（巻き戻しでは戻らない。battle の数えと同じ）。
- 戦略（`strategy_battle.gd`・`core.gd`）：出撃のステージへ数えと「陣営の番号 → 勢力ID」を渡し、戦果の `summon_forever` を人材・勢力・作品全体へ足す。倒れた人材の分も足す。
- 保存の版は上げない。無い欄は 0 として読み、崩れた枠（負の数・知らない枠・数でない値）は読み込みで捨てる。
- スキルエディター：限度数の行に「この戦闘の中だけ／ずっと（戦闘をまたぐ）」を足した。「今いる数」にすると「ずっと」は外れ、選べなくなる。

## 決めたこと（BATTLE-SUMMON-SKILLS §15-8 の推奨案）
- `skill`・`caster` は人材ごと、`squad` は隊長の人材ごと、`side` は勢力ごと、`field` は作品全体で数える。
- 使い手が本人の人材（写しでない元の隊長）でないとき、forever の行は見ない（上限にも数えにも入れない）。`summon_count{span = "forever"}` は 0。
- 技IDの無い Lua の召喚は、`skill` の forever には数えない（ほかの by には数える）。

## 試験
- 新規 `tests/check_summon_limits_forever.gd`：成功 21、失敗 0（3つの戦闘で 1・1・0 回、人材でない使い手、summon_count、途中保存、戦略の反映・保存・古い保存・崩れた枠）。
- `tests/check_summon_limits.gd` の「forever は S2 では誤り」を、forever を受け付ける形に直した：成功 45、失敗 0。
- `tests/editor_summon_options.gd`（実際のクリックと下矢印・Enter）に「ずっと」の行を足した：成功 21、失敗 0。
- 照合値は変わらない：check_strategy hash=9d4e0516a15f36f1、check_determinism CHECKSUM cb28a9fe94cc8b20。
