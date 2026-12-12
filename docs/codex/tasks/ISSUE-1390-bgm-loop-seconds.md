# ISSUE-1390 共通BGMの秒単位A/B設定

- 担当 Codex。起点 `7a1c9cb046431af636fb9c4b07b87213769bf618`、枝 `codex/1390-bgm-loop-seconds`。先行 #1387。関連 #1160。
- 共通BGMで任意の秒の `loop_seconds` を受け付け、正しい指定がある場合に小節指定に優先する。既存の小節指定・無効化・全曲ループを扱う。名前付き区間を解除すると元のA/Bへ戻る。
- 同じ合成音源で、曲頭の初回再生、実際のB→Aの周回、曲の長さを越える指定と現在位置の整合を確認する。専用の画面と作品への保存は別作業。

```scope
allow: prototypes/09_strategy/scripts/audio/audio.gd
allow: prototypes/09_strategy/tests/check_audio_loop_crossfade.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1390-bgm-loop-seconds.md
```
