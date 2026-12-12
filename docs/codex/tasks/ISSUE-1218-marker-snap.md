# #1218 帯の移動・伸縮時に目印と待ちに合わせる
起点a40b2d35、親 #1563。#1571 の673de8a1・d2ed4effを引き継ぐ。Shiftで8px以内なら目印優先、通常は目盛り。Altで解除。ドラッグガイド、確定、Undo、鍵、複数選択との整合を検証。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_marker_snap.gd
allow: prototypes/09_strategy/tests/editor_cutscene_band_marker_snap.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_marker_snap.gd.uid
allow: prototypes/09_strategy/tests/editor_cutscene_band_marker_snap.gd.uid
allow: docs/codex/reports/2026-12-13_ISSUE-1218-marker-snap.md
```
