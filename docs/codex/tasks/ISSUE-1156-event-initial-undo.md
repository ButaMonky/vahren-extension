# #1156 未編集の長文欄で本文を消さない

- 承認：2026-12-09、リポジトリ所有者から実行指示を受領。今回の割当のみ。
- 担当：Dot。起点：prototypes-02-09 の 52a4fd6061b4d5252847fdb45399d0a10ea1a987。
- 作業枝：dot/1156-event-initial-undo-report。既存 Draft PR #1157 を更新する。
- 目的：長文の初期表示を Undo 履歴に入れず、その後のユーザー入力の Undo/Redo は保持する。変更箇所は共通 _multiline の初期表示だけ。単行欄、保存形式、他 Issue の変更は対象外。

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/tests/editor_scenario_initial_undo.gd
allow: docs/codex/reports/2026-12-09_issue-1156.md
```

## 合格条件
1. 台詞・質問・出撃前文・結末の日本語2行の本文を開き、未編集の Ctrl+Z で画面と作業データが変わらない。
2. 確定文字を入力し、通常の Undo/Redo が効く。別の場面を開いて戻った後、古い履歴を持ち込まない。残る欄の値は変わらない。
3. 一意の試験用ファイルへ別名保存し、新規文書として厳格に再読込したとき全欄が完全一致する。
4. Windows の Godot で同一テストの修正前失敗と修正後合格、既存の隣接試験、変更範囲と作業ツリーを確認する。IME変換中は合格と主張しない。独立レビュー後に引き渡し、本線マージはしない。
