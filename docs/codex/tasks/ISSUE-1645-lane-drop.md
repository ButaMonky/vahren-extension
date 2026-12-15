# #1645 単独の帯の別段への配置
第1段階 wave1226 954446f1。別段移動時は実機の前後の空き位置を比較。単独帯のドラッグと上下キーのガイド・確定を合わせる。押下中の段入れ替え、同段、複数選択の扱いは維持。境界・隙間・先頭・延長と取消・実画面2解像度を確認。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_lane_drop.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_lane_drop.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-lane-drop.md
allow: docs/codex/reports/images/issue-1645-lane-drop.png
```
