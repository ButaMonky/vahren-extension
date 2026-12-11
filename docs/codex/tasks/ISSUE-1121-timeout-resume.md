# ISSUE-1121 時間切れの戦果と結末を登録ゲームから再開する受入

- 担当 Codex、起点 `530d84d774bb9f88a7417197a2877db77c471717`、枝 `codex/1121-timeout-resume-acceptance`。親 #1160、先行 #1151、関連 #1132。製品コードの変更は対象外。
- 「返し潮の灯台」の西・東の野戦を含む作品を既存の登録形式で書き出し、移設先から新規登録する。元の作品と通常の見本は保持し、試験作品の両野戦だけ制限を2秒にする。
- ゲーム選択・通常タイトル・通常出撃を通じて時間切れを起こす。戦果でF5を使い、通常タイトルから同じ枠を2回開く。保存なしの対照と領有・帰還先・兵数・経験値・資金・専用の会話と結末を比較する。
- ユーザーデータは試験専用の子プロセスに分離し、変更箇所、試験、独立レビュー、範囲検査をPRに記録する。時間切れ以外の分岐を含む #1121 全体は既存の報告書と別途照合する。

```scope
allow: prototypes/09_strategy/tests/check_issue_1121_timeout_resume.gd
allow: prototypes/09_strategy/tests/check_issue_1121_timeout_resume.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1121-timeout-resume.md
```
