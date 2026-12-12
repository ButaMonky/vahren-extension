# #1642 オブジェクト設定のスクロール
#1563 第1段階。実機2.1.21aに合わせて時間帯48pxを固定し、見出しと本文をスクロール。右端の幅20pxにつまみと矢印を配置。ホイールと矢印の移動量・ドラッグ・折り畳み・別窓・2解像度を確認。設定欄の直接の親を参照している操作と試験を更新。
起点でも#1595の右欄幅が不足する。右側がオブジェクト設定単独の2列配置では既定で370pxを確保し、手動調整は妨げない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1640_object_inspector.gd
allow: prototypes/09_strategy/tests/editor_cutscene_particle_bursts.gd
allow: prototypes/09_strategy/tests/check_issue_1595_cutscene_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1642_inspector_scroll.gd
allow: docs/codex/reports/images/issue-1642-inspector-scroll.png
allow: docs/codex/reports/2026-12-13_ISSUE-1642-inspector-scroll.md
```
