# ISSUE-1645 付加画像の選択を拒否したときの表示を戻す

通常の付加［画像］または［パターン画像］に限る。既存の施錠・対象判定がファイル選択や解除を拒否したとき、ボタンのファイル名とツールチップを作品に記録されたパスに合わせる。数値・色・独立の画像効果・ダイアログの用途名と絞り込み、保存形式・描画と共有施錠判定は変更しない。

Windows作者画面の2解像度で、同組の別帯だけを施錠し、既存画像を別画像へ変更・解除しても作品値・表示・履歴・再生時刻が同じことを確認する。解錠後の選択とUndo、別の組の施錠、取消、通常解除、独立画像は既存どおり。現用・配備は対象外。

管理記録 #1645 comment-7882196304 / #228 comment-7882196463。起点 614ddd81621ae053a53de8e7d7e1c6762b953ecb。枝 dot/1645-attached-image-lock-display。

```scope
allow: docs/codex/tasks/ISSUE-1645-attached-image-lock-display.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_options.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_attached_image_lock_display.gd
```
