# ISSUE-668 選択肢の行き先を個別に修復する

担当 Codex。起点 `261e0f3171cc6b37b26a7ad79a1a71f5ec8a4689`。枝 `codex/668-choice-link-repair`。作者の継続承認の対象。#1385 と #1403 の確認を引き継ぐ。

## 受入条件

- 編集中の作品で、同名の選択肢が同じ欠落IDを参照していても、「作品の検査」に行ごとの指摘を出す。警告から該当する既存の「選んだ先」を表示し、選択する。
- 一覧を作った後に並べ替えても同じ選択肢を開く。参照を直した場合や選択肢を削除した場合は、古い結果から他の選択肢を開かず一覧を更新する。変更欄以外の選択肢は保存する。
- 診断には編集中の選択肢の同一性と診断時の行き先を使う。画面構成、作品形式、読込規則は従来のものを使う。参照切れのある外部文書の復旧用読込と戦場素材は別の確認単位。
- 通常検査を使う専用試験を先に作る。同名、並べ替え、誤った行の保護、削除、修復後の再検査を確認し、既存のイベント検査を回帰。独立レビューを受ける。

## 実装順

1. 同名の2行で本線の集約を再現する。
2. 診断を再照合する既存経路で選択肢と行き先を照合する。現在の行番号を使い、既存の編集欄へ移る。
3. 選択・修正・再検査の専用試験と関連既存試験を実行する。

## 変更範囲

```scope
allow: prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
allow: prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_668_choice_links.gd
allow: prototypes/09_strategy/tests/editor_issue_668_choice_links.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-668-choice-links.md
```
