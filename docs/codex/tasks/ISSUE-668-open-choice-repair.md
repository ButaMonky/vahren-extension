# ISSUE-668 保存済みの選択肢の参照切れを制作画面で復旧する

担当 Codex。基準 `50d342bea4abf2a362e1a3b87947225478046863`、枝 `codex/668-open-choice-repair`。作者の継続承認で実施。前提 #1404 は本線へ取り込み済み。

- 制作の「ファイル → 開く…」では、選択肢の行き先が空でない文字列で、その場面だけが存在しない作品を編集用に開ける。通常の「作品の検査」を使って、各行の既存の「選んだ先」を直す。
- 型の誤り、空欄、重複ID、開始点や選択肢以外の無効参照は従来どおり拒否。「開く」だけで元ファイルを書き換えない。
- 修復前の通常保存、書き出し、試遊、通常プレイ用の読込は拒否する。修復した作品は通常の検査・保存・再読込・書き出しを通る。既存の画面と作品形式で進める。戦場素材の復旧は #1137 で扱う。
- 専用試験で通常の「開く」から欠落作品を選び、通常保存・配布・試遊の拒否、一覧からの行き先修正、別名保存、厳格な再読込、修復後の配布と再検査を通す。型の誤りを含む対照を確認し、既存の修復・イベント検査を回帰確認する。

## 変更範囲

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_event.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_authoring.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_668_open_choice_repair.gd
allow: prototypes/09_strategy/tests/editor_issue_668_open_choice_repair.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-668-open-choice-repair.md
```
