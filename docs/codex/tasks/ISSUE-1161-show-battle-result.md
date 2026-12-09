# #1161：決着時に戦果を覆う全画面演出を終了

統合先：prototypes-02-09
基準：52a4fd6061b4d5252847fdb45399d0a10ea1a987
提出先：codex/issue-1161-show-battle-result

```scope
allow: prototypes/09_strategy/scripts/main.gd
allow: prototypes/09_strategy/scripts/gimmick_view.gd
allow: prototypes/09_strategy/tests/battle_cutscene_result.gd
allow: docs/codex/reports/2026-12-10_issue-1161.md
```

通常の戦略出撃で勝敗が付いたら、結果を覆う既存の不透明な全面演出だけ停止・非表示にし、演出の音を止める。勝敗とEnter案内を直ちに出す。部分演出・下見・戦果・セーブには変更を加えない。
通常出撃の回帰、部分演出を維持し、結果反映の二重化がないことを確認。既存試験を変更しない。