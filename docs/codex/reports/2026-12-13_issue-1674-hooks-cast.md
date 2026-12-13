# 合図 H3：技を使った・踏みとどまった・常にかかる状態（#1674、Claude Duet）

仕様：`docs/codex/tasks/BATTLE-HOOKS.md` §1 の H3・§2.1 の `statuses`・§5 の GDScript 側・§9 H3。C++ 側は HA（#1668、PR #1670）。

## 変えたこと
- `scripts/battle_hooks.gd`：合図 `cast`（技を使った）・`endured`（踏みとどまった）。`cast` の条件の欄 `skill`（1〜64バイト、省略＝どれでも）。
- `scripts/skill_hit_lua.gd`：`watch` で上の2つと `skill` の欄を書けるようにした。
- `scripts/combat_skill.gd`：`passive` の `statuses`（`[{"id", "stacks" 1〜16}]`、1〜8件、同じ状態の重なりは誤り、状態は `on_hit_effect_ids` と同じ条件）。`statuses` があれば `hooks` は空でもよく、無ければ今までどおり1件以上。`passive` 以外の技の `statuses` は誤り。型には `passive_statuses` として写す。
- `scripts/effect_data.gd`：状態の欄 `endure` は true か false（作品の状態の検査）。
- `scripts/battle_sim.gd`
  - 出来事 7（技を使った）・8（踏みとどまった）を合図にする。順番は C++ の出来事の順（§3.1 の (a)）。
  - Lua の `unit_damage` で踏みとどまった分は、C++ の出来事の後ろに足されるので、Lua の体力の変更の行（(b)）の後ろで拾う。
  - 常にかかる状態：戦闘の始め（最初の `_pull` の後、様子の合図の記録を取る前）と `deploy_reserve` の後に、時間で切れない形でかける。
  - 状態の `endure` を C++ に登録し直す（`set_effect_def_endure`）。戦闘の始めと、空の戦闘へ途中保存を読み込んだ後（地図切替のある戦闘の候補）。
  - 古い戦闘ライブラリでは、使う作品のときだけ1戦闘1回警告する。
- `scripts/strategy/combat_skill_hooks_panel.gd`：合図の一覧に「技を使った」（技IDの欄）と「踏みとどまった」を足した。
- `scripts/strategy/lua_author_reference.gd`：合図の一覧の説明に2つを足した。
- 新規 `tests/check_battle_hooks_cast.gd`。

## 決めたこと（仕様に書いていない点。あとで変えやすい方）
- 「技を使った」の技の ID（`hook_detail()` と `skill` の欄）は、型の ID（`type_ids`）。「攻撃を受けた・当てた」の技の ID と同じ決まりにそろえた。人材の技では隊長の兵種 ID になる。
- 「技を使った」は、誰かが聞いているとき（技の欄の合図か `watch`）だけ、技から作った型に付ける。聞く人がいない戦闘では C++ も出さない（照合値 `9d4e0516a15f36f1` は変わらない）。常に効く技（`passive`）の型には付けない。
- `endure` は状態の既定の欄（`EFFECT_DEFAULTS`）には足していない。足すと、エディターで作る新しい状態の保存に `"endure": false` が増えるため。H5b のチェックで入れる。
- 状態の画面の「踏みとどまる」のチェックと、常に効く技の「常にかかる状態」の行は H5b で作る。

## 試験
- 新規 `check_battle_hooks_cast`：成功 39、失敗 0（検査・技を使った（攻撃・条件の欄・watch・補助）・普通の兵では出ない・誰も聞かなければ出ない・常にかかる状態が切れない・踏みとどまる（C++ と Lua の両方）・statuses だけの passive・遅れて着いた部隊・途中保存）。
- 既存：`check_battle_hooks` 110・`check_battle_event_entry` 74・`check_battle_timers` 89・`check_battle_rewind` 101・`check_battle_rewind_lua` 88・`check_skill_hit_lua` 39・`check_extended_skill_hit_lua` 50・`check_target_select_lua` 35・`check_ally_buff_skill` 31・`check_growth_lua` 58・`check_summon_wave` 11・`check_battle_checkpoint` 26・`check_battle_objectives_2` 50・`check_b04_skill_sample` 26・`check_hooks_sample` 7・`check_rewind_bomb_sample` 39・`check_effect_data` 31・`check_export_skill_lua` 10・`check_effects` 22・`check_battle_timed_reserve` 16・`check_durable_map_switch` 37 すべて失敗 0。`check_battle_awakening_scene`・`check_classic_skill`・`check_determinism` は終了コード 0。`check_strategy` の照合値 `9d4e0516a15f36f1` は変わらない。
- 描画あり：`editor_skill_hooks` 19・`editor_skill_hit_lua` 47・`editor_lua_author_reference` 22・`editor_b04_skill_sample` 28 すべて失敗 0。`editor_classic_skill_tree` は終了コード 0。
- 古い戦闘ライブラリの警告は、古いライブラリが手元に無いので試していない。

## 残り
- H5b：状態の画面の「踏みとどまる」チェック、常に効く技の「常にかかる状態」の行、見本「踏みとどまる真の姿」。
