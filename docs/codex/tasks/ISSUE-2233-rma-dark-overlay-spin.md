# ISSUE-2233 RMAの暗色2枝の回転を表示だけ直す

担当4番、起点 `66993d8955a592b008480ed54b00b5aaf5db742c`、隔離 `dot/2233-dark-overlay-spin`。

実参照と生定義が完全一致する2枝だけに、既存表示辞書のコピー経路を再利用する。画像の正負回転のみ対象。Native入力・DLL、弁当等の既存適用、サイズ・色/α・足元、弾の軌道・当たり・HP、素材/配備と保存形式は変更しない。通常発動の左右・非対象・元の角度と表示-only変更、試験用素材のみの回帰、戦闘時系列の一致を確認する。

```scope
allow: docs/codex/tasks/ISSUE-2233-rma-dark-overlay-spin.md
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/tests/check_issue_2233_dark_spin.gd
```
