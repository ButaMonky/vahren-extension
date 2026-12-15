# #1645 複数移動の吸着と衝突

第1段階 #1563。1px/コマで再生線159と379からA・Bを選びBを右12pxへ動かしたとき、実機で19・20コマ移動する。AとCで間にBがあるときの4px吸着・12px衝突も照合する。保存結果とドラッグ中の見え方を別に検査。差が確認されたガイド表示のみ修正する。専用試験、既存試験、実機画像、独立レビューで確認する。

## 追加照合

通常の再生線吸着試験で倍率20（2px/コマ）の+9pxに8件失敗した。実機の各コマ左側で押す場合と右側で押す場合を分け、左右8・9・10pxと移動・伸縮を試験する。倍率18の8px境界とAlt解除も維持する。

```scope
allow: prototypes/09_strategy/tests/editor_issue_1645_playhead_snap.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_ctrl_snap.gd
allow: docs/codex/reports/images/issue-1645-ctrl-snap.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-ctrl-snap.md
```
