# ISSUE-1480 GIF・動画を演出に取り込む

担当 Codex。起点 `c9096e74`、枝 `codex/1480-cutscene-media-drop`。関連 #793、#1160、#228、先行 #1477 と別枝。

- 同じドロップ操作でPNG、GIF、短い動画を扱う。既存のフォルダー取り込みと自然順を保つ。
- 取り込み時はFFmpegとffprobeを利用し、既存のコマ送り帯と音声帯に変換する。透過と各コマの長さを保持し、動画に音声があれば同じ開始位置へ置く。一般的なコンテナを扱う。再生側は変換済み素材と既存の再生経路を利用できる。
- 負の経路は変換できない素材、取り込み制限、ファイルを開き直した際の古い変換結果。帯の追加は一括でUndoできる。
- 試験はGIFと動画の生成、ドロップ、編集、下見、別名保存と移設、元ファイルなしの読込を確認。今回の作業は短尺向けで、長尺向けには圧縮素材のストリーミング方式を扱う。

```scope
allow: prototypes/09_strategy/scripts/editor/image_drop_paths.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_import.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_import.gd.uid
allow: prototypes/09_strategy/tests/editor_cutscene_media_drop.gd
allow: prototypes/09_strategy/tests/editor_cutscene_media_drop.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1480-cutscene-media-drop.md
```
