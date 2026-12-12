# 合図 H1：合図の係と出来事の合図（#1539）

- 仕様 docs/codex/tasks/BATTLE-HOOKS.md の段階 H1。
- 新規 `scripts/battle_hooks.gd`（見張りの帳面。登録の上限256、持ち越し1024、1刻み64回）。技の欄 `hooks` と種類 `passive`、Lua の `watch`・`unwatch` と `hook_*`。
- 使える合図は H1 では6つ：倒れた・敵を倒した・攻撃を受けた・攻撃を当てた・召喚した・レベルが上がった。条件の欄と `statuses` は H2・H3 で広げる（H1 では検査で誤り）。
- 処理の順：C++ の出来事 → Lua の `unit_damage` → 召喚 → レベル上げ。持ち越しを先に動かし、合図の Lua の中で起きた出来事は次の刻みへ回す（連鎖の暴走防止）。
- `watch` は付けた刻みの後の出来事から（実質次の刻みから）効く。
- 巻き戻し：見張りと使った回数は戻らない（倒れて外れた見張りも戻らない）。持ち越しは捨てる。戻る直前の Lua の `watch` は戻った後に効く。
- 途中保存：合図の欄があるときだけ版9（CHECKPOINT_VERSION 9）。印・封印の検査は「版8以上」に。版8以下も読める。壊れた欄は拒否。
- 合図の Lua のチャンネルは 512＋n（既存の 256・257 と別）。

## レビューでの直し
- 見張りも常に効く合図も持ち越しも無ければ出来事を集めない。見張られている人だけ出来事を作る（大乱戦で軽く）。
- 兵種に直接書いた `hooks` は読まない（仕様 §12-3：兵全員には付けない）。技経由の `hooks` は隊長の型にだけ付く。
- 持ち越しを捨てた警告の印は途中保存の読み込みで戻す。
- 仕様 §2.2・§3.3 に上の決まりを記入。

## 試験
- check_battle_hooks 110/0。回帰：check_battle_checkpoint 26・check_battle_timers 89・check_battle_rewind 101・check_battle_rewind_lua 88・check_rewind_bomb_sample 39・check_skill_hit_lua 39・check_growth_lua 43・check_summon_wave 11 ほか（すべて失敗0、SCRIPT ERROR なし）。
- check_strategy の照合値 9d4e0516a15f36f1 変更なし。

## 残り
- H2（様子の合図）、HA（C++：技を使った・踏みとどまる・時間で切れない状態。別スレッドの C++ の PR #1490 の後）、H3、H4、H5。
