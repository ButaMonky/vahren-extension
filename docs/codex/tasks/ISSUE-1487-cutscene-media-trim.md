# ISSUE-1487 GIF・動画の映像帯を切り詰める

担当 Codex。起点 `32b3d1a8`、枝 `codex/1487-cutscene-media-trim`。関連 #1480、#1160、#228。

- 既存の開始・終了の切り詰めボタンを、コマ送り素材の帯にも適用する。
- 分割処理を共有し、素材を複製せずコマの再生時刻、帯のID、Undo/Redoを保つ。
- 音声帯との連動、帯端のドラッグ動作、画面配置はこのIssueの範囲外。
- 既存のドロップ試験にGIFの開始側とMP4の終了側を追加する。切り詰めた状態で保存・再読込・移設し、章再生と音声の読込を確認する。既存のテキスト切り詰め試験も実行する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_cutscene_media_drop.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1487-cutscene-media-trim.md
```
