# Issue #1447 巻き戻しの技を「発動時に保存・倒れたら1回戻る」に作り直す

- ブランチ：claude/project-thread-3c1jb4（起点 2d44077c）
- 仕様：docs/codex/tasks/BATTLE-REWIND.md（書き直し）
- 担当：architect（実装）、implementer（試験の追加）、reviewer（独立レビュー：承認）、親（報告・PR）

## 作者の言葉と決定
- 「巻き戻しの技は発動時にクイックセーブを行い、その人物が倒れた時に一度だけ時間を戻してクイックセーブ時に戻す。常にセーブをし続ける必要は多分ない」
- 勝敗が決まる刻みに倒れたときは戻さない（勝敗が先、作者がカードで選択）。
- 保存の後に区切りが起きたら自動で保存し直す（おすすめ案で実装。`RESAVE_AFTER_CUT` の1か所で「消える」に変えられる）。

## したこと
- 1秒ごとの記録をやめ、使い手ごとに保存を1つ持つ形に。かけたとき・命中時の Lua の `rewind_save()` で保存、`rewind_saved()` で確認。使い手が倒れた刻みの最後に1回だけ戻り、保存は使い切り。
- 戻った時より後に取ったほかの人の保存は消える。同じ刻みに2人倒れたら、いちばん古い保存へ1回。撤退した人は戻らない。
- `battle_rewind(秒)` 系の3関数と、間隔・保持・回数の設定は削除（作品ではまだ使われていない）。設定は `memory_mb` だけ。
- 文字は「◀◀ 時が戻った」。
- 途中保存（ファイル）には巻き戻しの保存を入れない（重いので）。読み込むと保存は消える。

## 試験
- check_battle_rewind 80/0（撤退した使い手・勝敗が先の試験を追加）、check_battle_rewind_lua 34/0、render_battle_rewind 12/0、check_battle_objectives_2 50/0、check_ally_buff_skill、check_skill_hit_lua、check_target_select_lua、check_growth_lua、editor_lua_author_reference、check_battle_checkpoint：失敗0。check_strategy の照合値は不変。
- 大きな戦場（1920体）で保存1回 4.4ms、戻す1回 13.2ms。

## 残り
- 区切りの扱いは作者の答え待ち（今はおすすめの「保存し直す」）。
