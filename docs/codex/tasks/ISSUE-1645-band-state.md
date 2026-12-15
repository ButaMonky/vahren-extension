# #1645 帯を右クリックしたときの対象
第1段階 #1563。実機 2.1.21a で組の外の単独帯を右クリックすると整列・グループ化・解除は灰色。Ctrlドラッグ用の追加対象は右クリックに含めず、整列の子も同じ対象を使う。選択内の既存動作は維持。
同じ組に鍵があれば名前とチェック操作も保護し、開いた後の施錠も確認。実機のレイヤー施錠と本作の帯の鍵は区別する。
専用試験と既存試験、画像、独立レビューで確認。再生処理は変更しない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_state.gd
allow: docs/codex/reports/images/issue-1645-band-state.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-band-state.md
```
