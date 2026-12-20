# ISSUE-2444 選択済みの帯の端を押して離すときの停止

対象は、選択と表示済み設定欄が変わらない単独の普通文字／PNG立ち絵で、タイムライン帯の左端／右端を押し、開始・終了・段を変更せずに離す経路のみ。既存の設定欄再利用の条件と選択状態を照合して、設定欄の再構築を省く。選択・再生時刻の同期は従来どおり。キー・台詞・連結・複数選択・別帯への切替・帯の実伸縮・再生方式・作品データ・保存は変更しない。

管理記録: #2444 comment-7880852711 / #228 comment-7880852873。開始 718471049a327dea17f5fa725db2718cabf989dd。

```scope
allow: docs/codex/tasks/ISSUE-2444-same-edge-click.md
allow: docs/codex/reports/2026-12-20_ISSUE-2444-same-edge-click.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_2444_same_edge_click.gd
```
