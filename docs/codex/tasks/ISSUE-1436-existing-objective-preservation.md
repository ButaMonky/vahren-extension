# #1436 拠点の既存の勝ち条件を守る
既に作品にある destroy / take / hold を、拠点の勝ち条件欄で『目印の部隊を倒す』として編集させない。実際の種類・対象・勝利側を読み取り専用で表示し、従来の削除は残す。defeat の追加・人材／目印編集・削除を変えない。
編集画面への入口は通常の拠点選択。対象の作成UI、シナリオ形式、読み込み、書き出し、戦闘での判定は変更しない。許可: strategy_map_editor.gd、editor_issue_1436_existing_objective_preservation.gd。既存4条件が4条件のまま戦闘入口に渡ること、defeat の通常操作を回帰で確認する。
管理: #1436 comment-7881446256、#228 comment-7881446409。

基点: dad0211501c2fa3c62bdd864e5dead1412c1a57a。枝: dot/1436-preserve-existing-objectives。本仕様だけ管理担当の保護文書例外。

```scope
allow: docs/codex/tasks/ISSUE-1436-existing-objective-preservation.md
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1436_existing_objective_preservation.gd
allow: docs/codex/reports/2026-12-20_ISSUE-1436-existing-objective-preservation.md
```
