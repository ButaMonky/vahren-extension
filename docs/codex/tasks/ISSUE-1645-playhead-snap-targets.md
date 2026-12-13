# #1645 再生線と帯の端・中間点の競合
36326c61 の補足。再生線と帯の端が3px差の実機挙動を試験に追加。既存の帯単独試験は再生線を離して全判定を維持。固定帯の中間点も実測に合わせる。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_snap.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_playhead_snap.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-playhead-snap.md
allow: docs/codex/reports/images/issue-1645-playhead-snap.png
allow: prototypes/09_strategy/tests/editor_issue_1645_layer_snap.gd
```
