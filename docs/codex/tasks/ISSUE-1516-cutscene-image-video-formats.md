# ISSUE-1516 演出の画像・短い動画の取り込み形式を増やす

担当 Codex。起点 ade12e74、枝 codex/1516-cutscene-image-video-formats。関連 #1160、#1480、#1515、#228。

- 既存のドロップと背景・立ち絵の素材選択で、Godotが読めるJPEG・WebP・BMP・TGA・SVGを元ファイルのまま扱う。従来のPNGと動きの文書を保つ。
- AVI・ASF・FLV・MPEG系・3GPなどの短い動画を既存のフレーム取り込みに加える。音声単体・PSD・長尺動画は別作業。
- 混在ドロップ、下見、元素材の拡張子と内容を保持した移設、既存の短い動画の再生を実ファイルで確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_import.gd
allow: prototypes/09_strategy/tests/editor_cutscene_media_drop.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1516-cutscene-image-video-formats.md
```