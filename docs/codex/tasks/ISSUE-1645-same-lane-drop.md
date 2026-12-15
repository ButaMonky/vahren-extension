# #1645 同じ段で隣を越す移動
第1段階 wave1226 700629e5。AviUtl2 2.1.21aの同段移動を実測。単独・複数とも吸着後の近い空きに置く。矢印後に元段に戻る試験は手前に収まる位置と通過する位置の両方を確認。伸縮、分割制約、素材追加、複写は維持。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_same_lane_drop.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-same-lane-drop.md
allow: docs/codex/reports/images/issue-1645-same-lane-drop.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_lane_drop.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_horizontal_edge_scroll.gd
```
