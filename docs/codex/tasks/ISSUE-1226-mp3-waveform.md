# ISSUE-1226 カットシーンのMP3波形
Codex、起点 cc0fed80、枝 codex/1226-mp3-waveform、親 #1160。
Godotの内蔵デコーダーで音を出さずに解析し、既存の時間目盛りに表示する。台詞の途中開始・同素材の共有・無音と発音・解析失敗を確認。既存試験のMP3非対応の期待を無音波形の確認に更新し、WAV・再生・保存不変も検査。変換ファイル生成、UI配置と操作、配布形式の変更はしない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd
allow: prototypes/09_strategy/tests/editor_cutscene_waveform.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1226-mp3-waveform.md
```
