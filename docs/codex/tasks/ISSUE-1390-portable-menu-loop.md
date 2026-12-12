# ISSUE-1390 配布ゲームのタイトルBGMにA/B点を同梱

- 担当 Codex。起点 `e8f5c0392301321697714105ca6e480d513fa8e9`、枝 `codex/1390-portable-menu-loop`。先行 #1469。関連 #1160。
- 配布ゲームの `game.json` で、既存の `music_path` に任意の秒単位の `music_loop_seconds` を指定できる。設定を曲と一緒に移せる。古いゲームと曲のないゲームを読める。
- 書き出し・登録で区間を検査する。既存のタイトルBGMの音量と共通C++再生を利用し、移設先のファイルとA/Bを使う。同一ゲームで曲設定が変わった時だけ、新しい曲設定を読み直す。
- 新規の専用画面、演出・戦闘・戦略用の曲選択への接続は扱わない。

```scope
allow: prototypes/09_strategy/scripts/audio/audio.gd
allow: prototypes/09_strategy/scripts/strategy/portable_game.gd
allow: prototypes/09_strategy/scripts/strategy/game_catalog.gd
allow: prototypes/09_strategy/tests/check_portable_game.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1390-portable-menu-loop.md
```
