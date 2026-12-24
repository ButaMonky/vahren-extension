# ISSUE-2248 スービエ本人の登録名に氷の初回縮小補正を接続

担当：6番。元ブランチ `prototypes-02-09`、開始点 `ca898e5e6f127ed57ab4de6ab5bb175b1becd805`。作業枝 `codex/2248-subier-equipped-alias`。関連 #2248、#2563、#228。着手前に起点・他担当の差分を再確認し、衝突時は共有側へ書き込まない。現用配布は触らない。

`hk_sp_subier__subier#sp_subier` だけを既存の完全一致の参照に追加する。既存の形状・数値・厳密フラグを保持し、解決した部品の複製にのみ既存初回縮小を適用する。別名一般・子・通常弾・ヒトカゲ・位置・当たり・HP・音・寿命・保存・画像/audio素材・Native/DLL・共有配備は変更しない。

確認：旧版で本人の追加期待値が不合格、対象修正後に合格。68等の試験数を目標値にせず、基礎・本人・無関係な別名、数値やフラグを変えた既存陰性の期待値を維持。旧別名対照は同形状の対象外の別名で同じ拒否条件を検証する。既存の寸法・尾・餅の回帰を同じWindows公式成果物で確認し、再現時の通常発動と回帰の結果は分けて報告。原作自然戦・GPU・Linuxを実行していない場合はそのまま記録。check_scopeでNG0、既存保護対象の変更なし、報告書とPRを用意して独立レビューへ。取り込みは担当外。

```scope
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/tests/check_issue_2248_subier_phase.gd
allow: docs/codex/tasks/ISSUE-2248-subier-equipped-alias.md
allow: docs/codex/reports/2026-12-22_ISSUE-2248-subier-equipped-alias.md
```
