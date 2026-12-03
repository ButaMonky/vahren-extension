# 空の戦略作品で戦闘の場面を足すときの案内

## 1. まとめ

拠点を1つも作っていない作品で「戦闘」の場面を足すと、空の拠点一覧を読んでエラーになった。出撃先が無いときは「先に出撃先の拠点を作ってください。」を表示し、編集中のイベントの内容を保つ。

## 2. 再現と確認

1. 戦略地図の「新規」で空の作品を作る。
2. 「イベントを作る」からイベントを足し、場面の種類で「戦闘」を選ぶ。
3. 「場面を足す」を押す。修正前にはインデックス0のエラーが出た。修正後は案内を表示し、最初の会話と結末はそのまま残った。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 新しい戦略作品と勢力 | 22 | 0 |
| 結末ごとの次章 | 14 | 0 |
| 戦略イベント | 10 | 0 |

`scenario_event_editor.gd` に出撃先の確認を追加し、`check_strategy_new_project.gd` に実際の場面追加の回帰試験を足した。開始時点は `73d2c82`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-authoring-roundtrip-dec03`。

## 3. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_empty-battle-node-guard.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/tests/check_strategy_new_project.gd（許可：prototypes/09_strategy/tests/check_strategy_new_project.gd）
結果：OK 3 件、NG 0 件
```
