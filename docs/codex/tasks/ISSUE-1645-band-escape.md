# #1645 Ctrl右クリックのEsc取消

第1段階 #1563。CtrlでAとBを明示選択し、Ctrlを押したまま帯のメニューを開く。Ctrlを離してから親をEscで閉じた後に複製すると元の設定対象Bだけが増える。選択内外とCtrl解放の時期を実機で照合。
実測追記。Ctrlを保持してEscで閉じた場合はAとBの選択が残る。Ctrlを離してから親をEscで取り消したときだけ明示選択を解除する。子だけ閉じたとき・操作を実行したとき・通常のhideでは解除しない。主対象、作品、履歴、再生位置は維持する。実キー相当の入力、複製結果、既存のCtrl右クリック試験と独立レビューで確認。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_band_escape.gd
allow: docs/codex/reports/images/issue-1645-band-escape.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-band-escape.md
```
