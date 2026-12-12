# ISSUE-533 分岐図と作品検査の接続を共通化する

- 担当 Codex。起点 `85532082`、枝 `codex/533-shared-story-routes`。先行 #1453・#492、関連 #1160。画面の配置、矢印操作と保存方法は作者と相談中。
- 章IDと場面IDの対を使って経路を表す。見える選択肢の行、条件・戦闘結果の欄、章共通を継承する出口と個別指定の出口を識別する。明示終了と次章なし、リンク先を解決できない出口を区別する。
- 作品検査が共通の経路を使い、開始点から到達でき、結末に行けない最初の場所を従来どおり案内する。空欄の選択肢、未指定の戦闘結果、別章の同一場面ID、参照切れの別診断を保つ。
- 内部データと検査への接続、専用回帰と関連試験のみ。画面・操作、実行時の分岐、保存形式は変えない。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_routes.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_routes.gd.uid
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/tests/check_issue_533_story_routes.gd
allow: prototypes/09_strategy/tests/check_issue_533_story_routes.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-533-shared-story-routes.md
```
