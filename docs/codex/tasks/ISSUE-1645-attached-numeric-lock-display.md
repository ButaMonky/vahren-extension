# ISSUE-1645 付加効果の数値入力を拒否したときの表示を戻す

対象は、通常の［＋］から追加した既存の付加効果の数値欄のみ。同じ組の別帯が施錠され、入力を既存の判定が拒否したとき、記録された値を欄に再表示する。施錠判定、作品・再生位置・履歴、同じ組を解錠した後や別組を施錠した場合の通常編集とUndoを変えない。色やファイルの欄、Canvas、保存形式、確認版は対象外。

Windowsの描画あり作者画面で、2解像度の［＋］→色調補正→別帯を施錠→彩度へEnterを通す。切り替え以前の値100、試行74、履歴・時刻の不変を試験する。解錠後の77とUndo、別組の施錠後の71を対照とする。

起点 087d665fe62be288c0b8baee2bb653c5855ac914、枝 dot/1645-attached-numeric-rejected-display。正式管理記録 #1645 comment-7882094099 / #228 comment-7882094256。

```scope
allow: docs/codex/tasks/ISSUE-1645-attached-numeric-lock-display.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_attached_effect_rows.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_attached_effects.gd
```
