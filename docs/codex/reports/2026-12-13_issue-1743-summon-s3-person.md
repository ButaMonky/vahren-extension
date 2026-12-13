# #1743 召喚 S3：人材を呼ぶ（写し）報告

担当：Claude Duet ／ 仕様：docs/codex/tasks/BATTLE-SUMMON-SKILLS.md §2・§6・§9.1・§12 S3

## 作ったもの
- **技の `summon.persons`**：人材IDか 1〜8 件の配列。並べた全員を1人ずつ、並べた順に出す（重なりは重なった数）。`unit`・`level` は書けない。`count` は書かないか人数と同じ。`alive_cap` の既定は人数。
- **写しの作り**：隊長1人だけの部隊。型は人材の兵種＋技＋本人の補正＋装備＋見た目（`SquadAuthoring.apply_person` と同じ欄）。後から型を足す土台（S1 の `form_type`）で足し、途中保存の `late_types` には人材ID の頭に `@` を付けて記録する。強さはその人材のレベル（戦闘に本人がいればその時の値）と成長の上書き。
- **C++ の印**：写しの `person` は -1 のまま。本人と写しに `origin`（元の人材の番号）を付ける。番号は人材の一覧の順。C++ の保存に入らないので、読み込み・巻き戻しのたびに入れ直す。
- **Lua**：`summon_person{person, squad, place, x, y, near, follow, seconds, vanish_with_caster, side}`（`summon_unit` と合わせて1回の実行で4回・24体まで）、`unit_origin(u)`、`unit_is_copy(u)`、`select_units` の `origins = {人材ID...}`・`same_origin = 番号`。
- **合図「触れた」**：`origin`・`same_origin` に写しも入る。
- **⑥ place・③ follow の person**：本人が居なければ番号の小さい写し。
- **人材の一覧（戦略から渡す）**：人材を呼ぶ技か `summon_person` を書いた技・状態がある作品だけ、`growth`・`growth_pct`・`growth_max`・`equipment`（装備の表で引いた後の定義）・`leader_motion` を足す。
- **途中保存**：`origins = [[unit, 人材ID], ...]`（写しがあるときだけ）。保存の版は上げない。

## 仕様にないので決めたこと（あとで変えやすい方を選んだ）
- 写しの型の材料は、戦闘に出ている本人なら出撃時の部隊、いない人なら人材の一覧の行。
- 人材の一覧に無い ID（データ・Lua とも）は出さず、1戦闘1回だけ警告する。
- 人材を呼ぶ技の C++ の型には、使い手の型の代わりに最初の型の番号を入れる（出す物は戦闘の係が決めるので使われない）。
- 戦闘に居ない人材を `origins` に書くと誰にも当たらない。
- 写しは出た時から本人のそばにいることが多く、そのときは写しの側では「触れた」が起きない（出た時が基準のため）。作者の例は本人の側の合図で書ける（試験 6）。写しに技を付ける `grant` は S5。

## 試験
- 新規 tests/check_summon_person.gd：50 成功 / 0 失敗（§12 S3 の 1〜6。6 は本人の常に効く技の合図で、途中保存から再開しても同じ）
- 召喚・合図・巻き戻し・途中保存・Lua・人材の一覧・覚醒まわりの既存試験 40 本以上：失敗 0
- tests/editor_lua_author_reference.gd：一覧の件数を 43 → 45 に更新（22 / 0）
- 照合値（check_strategy・check_determinism）は変わらない。C++ の変更なし。
- エディターの「召喚」の欄で persons の技を開く画面は S7 で作る（今はデータで書く）。
