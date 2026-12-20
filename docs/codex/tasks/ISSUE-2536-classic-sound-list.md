# ISSUE-2536 原作式の効果音を候補から一つ選んで鳴らす

- 担当5番。起点 `9c3883236185d830080138cdd829a3d49c413e7d`、枝 `dot/2536-classic-sound-list`。親 #1491。
- 原作式の弾がカンマ区切りで複数のSEを指定したとき、個別の登録済み候補から1件を選ぶ。単一IDと、完全一致で登録された既存のカンマを含む別名は従来どおり。空欄・未登録は安全に戻る。空候補の確率や待機終了の発音は別票（#2262 #2534）。通常の `Audio.se` と音量・素材・保存は変更しない。
- 戦闘コアが発した効果音イベントが表示側Audioへ届き、登録候補の1件だけが再生要求になること、単一・空欄・欠落・既存別名をWindows Godotで確認する。出音・音量の実機確認は別。

```scope
allow: prototypes/09_strategy/scripts/audio/audio.gd
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/tests/check_issue_2536_classic_sound_candidates.gd
allow: prototypes/09_strategy/tests/check_issue_2536_battle_sound_route.gd
allow: docs/codex/tasks/ISSUE-2536-classic-sound-list.md
allow: docs/codex/reports/2026-12-20_ISSUE-2536-classic-sound-list.md
```
