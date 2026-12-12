# 合図 H4：合図から戦闘のイベントを呼ぶ入口（#1603）

- 仕様 docs/codex/tasks/BATTLE-HOOKS.md の H4（§4・合図「イベントが終わった」・§6・§9 H4、実装の決まりは §14）。H3（C++ が要る）は別スレッドの C++ の PR #1599 の後なので、ファイルの順番だけの依存だった H4 を先にした。
- Lua：`battle_event("名前")`。合図の Lua の中だけで使え、1回の実行で1件。外で使う・2回目・名前が1〜64バイトでないと Lua のエラー（戦闘は止まらない）。
- battle_sim.gd：`battle_event_requested`、`auto_finish_battle_events`（既定は真＝おまかせ・試験・戦略の自動戦闘は止まらない）、`battle_event_waiting()`、`finish_battle_event(seq)`、`battle_event_reannounce()`。待っている間の `step()` は進めない（警告1回）。列は最大16件。勝敗が決まった刻みの要求は捨てる。巻き戻しでは消えない。
- 合図 `event_done`（イベントが終わった）：終えた次の刻みに、要求したときの `hook_unit` に動く。条件の欄は `event`（省略＝どれでも）。
- 途中保存：版9のまま、待っている要求があるときだけ `battle_events`・`battle_event_seq` を入れる。地図切替の記録が違う保存を読む道でも要求を移す（レビューで直した）。通し番号は下げない。
- main.gd：待つ間は刻みを進めず、HUD に「イベント：名前」。外から受け手を差し込む口 `battle_event_handler`。差し込まれていなければ仮の受け手が1フレーム後に終える（名前ごとに警告1回。イベント側への接続 H6 は Codex のイベントエディター作業の後）。ギミックの会話が先。
- 試験：check_battle_event_entry 74/0、editor_battle_event_pause 合格（本物のキー入力）、既存の戦闘・保存・会話の停止・地図切替の保存の試験も合格。check_strategy の照合値 9d4e0516a15f36f1 不変。
- 気づいたこと：`editor_lua_author_reference` は取り込み前の基準でも2件失敗（件数31が合わない）。H5 で件数を直すときに合わせて直す。
- 残り：F5 の本当のファイル保存の確認、H3・HA・H5・H6。
