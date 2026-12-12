# #1629 ウィンドウのタブ化
Codex 144b4f32。親 #1563。配置メニューから1枚のグループを作成。同一エリアのグループだけ追加候補にする。追加したタブを選択、左クリックで切替、タブ右クリックは配置に直通。外すと元の並びに復帰し単独タブも維持。台本・選択・履歴を保つ。既存3パネルで2解像度を描画検証。別窓と名前付き保存は別作業。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_panel_layout.gd
allow: prototypes/09_strategy/tests/editor_issue_1629_panel_tabs.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1629-panel-tabs.md
```
