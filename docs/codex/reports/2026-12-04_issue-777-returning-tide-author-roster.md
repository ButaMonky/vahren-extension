# 作業報告：「返し潮の灯台」の人材と技を空の作品から作る

- 仕様：Issue #777（親 #758）。担当 Codex。
- 作業枝：`codex/returning-tide-author-roster`。起点：`f4d358c`。
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-lua-author-reference-671`。

空の作品から戦略地図を作り、人材17人、兵種4種類、戦闘の技10種類を制作画面で作成した。所属・配置先・初期兵数・配下の兵種・初期戦略技能を設定し、潮見の番衆の最初の指揮役にオサギを選んだ。作業文書を開き直し、別フォルダーへ移した配布用の作品でも、見本と同じ配属・能力値・技の設定を確認した。

![作り直した4兵種と「灯台城の指揮兵」の足元の半径0.56マス](images/2026-12-04_issue-777-returning-tide-author-roster.png)

| 通常戦闘 | 確認したこと |
|---|---|
| 汐杭の舟組から葦の渡り | サヤと西の巡回隊の出撃編成を照合。「櫂返し」の槍が発動し、決着後に戦略に戻る |
| 岬守の烽火隊から火打ち原 | トマと東の巡回隊の出撃編成を照合。「三灯の矢」の貫通弾が発動し、決着後に戦略に戻る |

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 空の作品から制作・書き出し・東西の野戦、ヘッドレス | 249 | 0 |
| 同じ確認、Windows 1920×1080、画面記録込み | 250 | 0 |
| 既存の地図再制作試験、ヘッドレス | 68 | 0 |

- `tests/editor_returning_tide_geography.gd` の地図操作・書き出し手順を再利用し、`tests/editor_returning_tide_author_roster.gd` を追加した。
- 拠点・勢力・兵種・技の生成IDは対応表で比較した。参照用の見本JSONを読み、画面の設定へ入力した。作品への反映は制作画面で行った。
- 製品コードの変更はないため、照合値7本の個別実行は対象外。通常戦闘へ入る際は、移動した作品に設定された地図、編成、技を使った。
- 未確認は同じ作品の10章・80場面を作り、Lua・浮上演出・勝敗分岐とつないで両勢力の結末まで進むこと。親 #758 で継続する。

## 範囲検査

```
OK  docs/codex/reports/2026-12-04_issue-777-returning-tide-author-roster.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-777-returning-tide-author-roster.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/tests/editor_returning_tide_author_roster.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_author_roster.gd）
OK  prototypes/09_strategy/tests/editor_returning_tide_geography.gd（許可：prototypes/09_strategy/tests/editor_returning_tide_geography.gd）
結果：OK 4 件、NG 0 件
```
