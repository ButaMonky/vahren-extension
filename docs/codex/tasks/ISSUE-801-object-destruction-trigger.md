# ISSUE-801 指定した物が壊れたら戦場イベントを始める

- 担当 Codex、起点 `f5ea6c8690f6dd67d21170f833b8147bf74dc259`、枝 `codex/801-object-destruction-trigger`。関連 #1160。先行 #1416 は区域条件。
- 台本の「物」欄で選んだ特定の配置が戦闘中に破壊されたかを `object_destroyed()` で読む。既存の関数一覧に適用可能な例を掲載する。配置に名前がない、対象を選んでいない、または体力のない物は破壊条件を満たさない。既存の不明・重複名の扱いは維持する。
- 耐久物と景観物の破壊は既存の戦闘状態を使用する。見た目の差し替えや別の物の破壊で発動させない。次の条件判定から既存の待ち時間を適用する。戦闘中に地図が切り替わっても旧配置と混同せず、途中保存から同じ状態へ復帰する。
- 既存の編集欄・保存形式を使う。まず失敗する専用試験を実行し、破壊の対照、挿入・保存、復帰と戦果を確認する。既存関連試験、独立レビュー、範囲検査、PRの検査結果を記録する。

```scope
allow: prototypes/09_strategy/scripts/gimmick_runner.gd
allow: prototypes/09_strategy/scripts/gimmick_trigger.gd
allow: prototypes/09_strategy/scripts/strategy/lua_author_reference.gd
allow: prototypes/09_strategy/tests/check_issue_801_object_destruction.gd
allow: prototypes/09_strategy/tests/check_issue_801_object_destruction.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-801-object-destruction-trigger.md
```
