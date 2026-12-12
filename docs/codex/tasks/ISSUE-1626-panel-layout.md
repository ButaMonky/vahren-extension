# #1626 カットシーンのウィンドウ配置
Codex 835ccffd。親 #1563。AviUtl2 2.1.21a の実測は #1626 のコメント参照。既存のプレビュー編集・レイヤー編集・オブジェクト設定を対象に、左右列を全高、上・中央・下をその間に配置。境界で縦横を調整。右クリックのウィンドウ配置で5エリア間の移動、同一エリアの順序変更を可能にする。境界越えでの同一列内の交換も確認。表示内容と編集中の選択・履歴を維持。1920×1080と別解像度で検証。タブ、分離、別パネル追加、保存は別途。画面全体の完成とは区別。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1626_panel_layout.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1626-panel-layout.md
```
