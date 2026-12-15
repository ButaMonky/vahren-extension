# #1645 分割した音声の別段への移動
第1段階。wave1226 f47c33c2。#2200 で別段の分割片が重なるため旧境界停止の期待値を改め、位置、元の片、音声の読み始め、キー、再生ID、取消と再実行を検証する。実装変更なし。
```scope
allow: prototypes/09_strategy/tests/editor_cutscene_timeline_pointer.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-audio-overlap.md
```
