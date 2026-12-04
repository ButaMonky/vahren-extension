# 作業報告　#668 人材と戦闘の技を往復する

- 作業者 Codex
- 日付 2026-12-04
- 作業ブランチ `codex/person-combat-skill-handoff`、対象 `prototypes-02-09`
- 開始点 `d09f41d254182e25b260d581414c53bc600ded5f`
- [今回の範囲](https://github.com/ButaMonky/vahren-extension/issues/668#issuecomment-7405040278)

## 1. まとめ

人材の画面から、選んだ人材と割当済みの技を引き継いで「戦闘の技」を開けるようにした。技の画面を閉じると、同じ人材と検索条件に戻る。同名の人材は技の画面でIDを添えて区別する。

## 2. 画面と結果

| 操作 | 確認したこと |
|---|---|
| 人材の追加 | 追加前の下書きではボタンを無効にし、追加した直後から本人の技へ進める |
| 技への移動 | 同名の二人目を選ぶと、その人材と割当済みの技が選択済みになる |
| 未適用の入力 | 既存の確認で編集を続ける・変更を捨てる・適用して進むを区別し、確認中は人材の画面にとどまる |
| 技から戻る | 技を割り当てた後、同じ人材と検索・選択が戻り、次回は更新後の技が選ばれる |
| 通常の制作メニュー | データメニューから開く技の画面と、空の作品から通常戦闘・章の結末へ進む既存手順を試験した |

## 3. 変更したファイル

| ファイル | 変更 |
|---|---|
| `prototypes/09_strategy/scripts/strategy/scenario_person_editor.gd` | 人材の操作欄に「戦闘の技…」を置き、既存の下書き確認を通して人材と技のIDを渡す |
| `prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd` | 既存の技の画面を指定した人材と技で開き、人材の窓へ戻す |
| `prototypes/09_strategy/scripts/strategy/combat_skill_editor.gd` | 同名の選択肢にIDを添える |
| `prototypes/09_strategy/tests/editor_person_combat_skill_handoff.gd` | 制作メニューから人材と技を往復する試験 |

## 4. 試験

Godot 4.7.2、Windows、AMD Radeon Graphics。

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| `editor_person_combat_skill_handoff.gd` 画面なし | 15 | 0 |
| 同、1920×1080の実描画 | 17 | 0 |
| `editor_person_pending_draft.gd` 画面なし | 15 | 0 |
| `editor_skill_workspace.gd` 画面なし | 12 | 0 |
| `editor_blank_project_campaign.gd` 画面なし | 62 | 0 |

実装前は、新しいボタンが無いため専用試験が失敗した。実装後は画面のボタンと確認の信号を送り、同じ名前で別IDの二人、新規追加直後の人材、検索と選択の復元を点検した。1920×1080では人材と技の両方の画面を撮影し、ボタンと人材IDの表示を目視確認した。

`tools/check_scope.py` はIssueの予約を一時仕様にして実行し、**OK 7件、NG 0件**。

- [同名の二人目を選んだ人材画面](person-skill-person.png)
- [本人と割当済みの技を開いた画面](person-skill-assignment.png)

## 5. 手で確かめる方法

1. 戦略地図の「データ」から「人材…」を開き、保存済みの人材を選ぶ。
2. 「戦闘の技…」を押し、技の画面で選択中の人材と技を見る。未適用の入力があれば確認が出る。
3. 技を選んで割り当て、「人材に戻る」を押す。元の人材と検索が戻ることを確かめる。

## 6. 今回の範囲

保存済み人材から技を開く入口を対象にした。人材は既存の画面、技は既存の技画面で編集する。他の参照元や戦場・章との画面遷移は #668 の別の確認に引き継ぐ。

## 7. 実装

- `338beba` 人材から選んだ人の戦闘の技へ移り同じ人材に戻る。
