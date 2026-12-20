# ISSUE-1203 新しいマークリストに種別を表示

- 既存 #1203 および #228 の承認範囲。#1203 comment-7883315782 / #228 comment-7883316039。比較基準 f21486c1。
- 新マークリストの行描画のみ。既存の時刻と名前の間に「［通過］」または「［クリック待ち］」を描く。幅が狭い場合も名前より時刻・種別を優先する。色やアイコンの差だけに頼らない。
- 通常選択、再生停止・続行、作品、時刻、履歴、旧ダイアログ、保存、編集履歴は変更しない。
- Windowsの作者画面で同名の長い名前、同じ1秒の2行を選択・再生。種別テキストの領域に実画素が存在し、前置きが既存の描画幅に入ることを確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/tests/acceptance/author_1203_marker_list_kinds.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1203-marker-panel-kinds.md
```
