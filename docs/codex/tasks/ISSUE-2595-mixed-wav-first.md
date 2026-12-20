# ISSUE-2595 混在時に選択中のPCM WAVの初波形を先に表示

担当5番、起点 `c85a13dcc3817a69ba608ceabbbe2e6ee2e8160d`、隔離 `codex/2595-mixed-wav-first`。#2349の独立課題。#2513旧版は持ち込まない。

未完圧縮音声が先行している時、選択中で表示可能、準備済みで先頭から始まるPCM WAVだけを既存フレーム予算の一部で先に進める。圧縮所有者の保持・退役・参照同一性、ワーカー1・準備4、最終ピーク・PCM/再生、他トラック、トリム、保存形式を変えない。通常混在の実画素、WAV非表示、単体、4MP3、削除や切替、PCMを前後比較する。

```scope
allow: docs/codex/tasks/ISSUE-2595-mixed-wav-first.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_mixed_wav_first.gd
```
