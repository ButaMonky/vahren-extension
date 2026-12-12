# ISSUE-1452 選べない空欄は作品検査の経路から除外する

- 担当 Codex。起点 `798ed2ad`、枝 `codex/1452-hidden-choice-routes`。関連 #533・#1160・#1399。
- 本編が表示しない空欄の選択肢（半角・全角空白を含む）は、作品検査で実際に進める経路に数えない。行き先の参照自体は従来どおり検査する。
- 空欄からしか結末へ行けない作品を案内し、作者画面の書き出しを拒否する。他に選べる結末がある作品では従来の注意を保ち、書き出せる。保存済みデータ、再生、画面の配置・操作は変更しない。
- 専用回帰、影響する既存試験と範囲検査、独立レビュー、報告。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/tests/check_issue_1452_hidden_choice_routes.gd
allow: prototypes/09_strategy/tests/check_issue_1452_hidden_choice_routes.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1452-hidden-choice-routes.md
```
