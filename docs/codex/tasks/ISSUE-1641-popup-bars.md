# #1641 #1645 上部とレイヤーの共通メニュー、操作バーA案
#1563 第1段階。dbf207c9、先行仕様 a1df5fe9 を含む。実機表示メニューの行高・書体・配色を上部・レイヤー・配置に共有。作者が選択したA案で既存の上下操作バーを通常時は両方隠し、その他から一緒に開閉する。指定時間への移動で入力欄も使えること。2解像度、実画面比較、独立レビュー、範囲検査。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_popup_style.gd
allow: prototypes/09_strategy/tests/editor_issue_1641_popup_style.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1641-popup-style.md
allow: docs/codex/reports/images/issue-1641-popup-style.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_ruler_menu.gd
```
