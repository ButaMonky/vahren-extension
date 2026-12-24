# #2720 戦闘中のマップ切替で召喚光だけ消え、到着後に旧座標へ召喚される

## 作者の決定（2026-12-24）
切替の時に召喚の光が出ている途中の召喚は「取り消す」（持ち越さない）。地図切替は場面の切り替えで、旧地図の座標を新しい地図へ写す決まりが無いため。
持続弾や設置物も切替で消えるのと揃える。

## 原因
C++ の地図切替（`native/core/battle_terrain.cpp` の `Battle::switch_map`）は原作式の技の弾（召喚の光を含む）を消すが、
召喚の光が着くのを待つ注文（`classic_summon_orders`）を残していた。期限が来ると、新しい地図で旧地図の予約座標に召喚していた。

## 直し方
- `switch_map` で、弾と一緒に `classic_summon_orders` を消す。呼び手が発動の時に数えた分（`classic_summons`、弾から出た召喚は `classic_chain_summons`）は、
  注文の数だけ戻す（出なかった召喚は数えない。刻みの終わりに置けなかった分を戻すのと同じ考え方）。
- 保存形式は変えていない。この修正の後に作った途中保存には、切替で消した注文は入らない（修正前の版で光の途中に作った保存を読むと、今までどおり旧座標に出る）。
- 同梱の `bin/libbattle.linux.x86_64.so` と `bin/libbattle.windows.x86_64.dll` を組み直した。

## 試験
- 新しい C++ 試験 `native/core_tests/issue_2720_switch_summon_test.cpp` 7/7（修正前は3件失敗）：切替なしなら光が着いた後に出る（対照）、
  切替で注文と光が消える、呼んだ数が戻る、切替の後に旧座標へ召喚されない。
- `core_tests/run_all.sh`：成功 34・失敗 1（classic_battle_test の召喚1件は変更前からの既知の失敗）。
- Godot（Linux、組み直した .so）：check_issue_2243_classic_summon_flash 22/0、check_classic_summon 20/0、check_summon_options 55/0、
  check_durable_map_switch 37/0、check_battle_checkpoint 26/0、check_issue_2770_switch_classic 18/0、check_issue_2722_switch_arrive 8/0、check_issue_1892_classic_knock 21/0。

## 残り
- 必殺技（special 1〜99）の召喚を光の途中で取り消したとき、使用回数・MP・待ち時間は戻らない（置けなかった分を戻す今の処理と同じ扱い）。戻すなら注文に技の番号を持たせる必要がある。
- 弾から出た召喚（chain）の注文を切替で取り消す場面は試験していない（同じ処理で戻す）。
- 神の城などの実際のステージでの見た目（画面）は確かめていない。
