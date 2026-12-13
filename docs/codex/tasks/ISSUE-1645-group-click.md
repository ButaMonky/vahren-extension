# #1645 レイヤーのクリック時グループ選択

#1563 第1段階。開始 acce4172。2.1.21aのレイヤー編集の空白・時間目盛・横倍率にある共通設定でグループの自動選択を切り替える。既定オン。オフは単独選択とCtrl追加選択、選択した帯の移動と編集に反映。設定操作だけでは作品や履歴を変更しない。組の鍵と従来の端連動を維持。プレビュー設定とは分離。2解像度・独立レビュー・範囲検査。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_groups.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_group_click.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-group-click.md
allow: docs/codex/reports/images/issue-1645-group-click.png
```
