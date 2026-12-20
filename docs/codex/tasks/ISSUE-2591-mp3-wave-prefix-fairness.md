# ISSUE-2591 複数の長尺MP3の先頭波形を先に出す

担当5番、起点 `b66f6883161b55ddfb8461f27a153dbfe5640043`、隔離 `codex/2591-mp3-wave-prefix-fairness`。#2349、#2587、#2590の後続課題。

既存のMP3先頭解析を通常の4本ドロップ時にも公平に起動し、同時ワーカーを最大1にする。最終ピーク、再生資源とPCM、他形式、トリム、保存形式は変えない。単体・120秒4本の実画素および画面応答、長尺と短尺、WAV/Ogg、削除・Undo・場面切替・再ドロップで古い結果を混ぜないことを確認する。

```scope
allow: docs/codex/tasks/ISSUE-2591-mp3-wave-prefix-fairness.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_mp3_multi_prefix.gd
```
