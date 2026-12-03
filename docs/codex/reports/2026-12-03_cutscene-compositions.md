# 演出を参照して組み合わせる

## まとめ

戦略イベントで「演出の参照」を追加すると、同じ作品の別の演出を1本の帯として重ねられる。帯の時刻、参照元の開始位置、不透明度を決める。作った場面がさらに別の演出を参照していても、その時点の絵と音を再生する。参照元の名前と中身を編集したら使用先へ反映される。

![1920×1080で演出の参照を編集し、親の背景と2階層の絵を確認](images/cutscene-compositions.png)

- 再生線の押下・ドラッグ・解放を通して、移動先の絵に更新されることを確認した。巻き戻すと子の絵が消え、同じ名前の別々の音も止まる。動いている絵の端の画素でも更新を確認した。
- 戦闘地図の取り込みでは、その時点の演出を子の階層ごと取り込む。地図と作品を書き出して別の場所へ移し、元の素材を隠してから、戦略イベントと通常戦闘で同じ絵と音を確認した。真上・斜めの2画面でも地図の表示範囲に合う。
- 子の白黒効果はその子の画面だけにかける。親と子の透明度や重ね順は実際の画素で確認した。
- 参照が循環する、元の場面が見つからない、入れ子を含む上限を超える場合は理由を表示する。参照切れの草稿は画面で開き、検査から使っている場面へ戻れる。

## 試験と測定

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080で制作・ドラッグ・2画面・移動した作品の戦略と通常戦闘 | 33 | 0 |
| 時刻と値の評価、参照の検査と書き出し | 34 | 0 |
| 既存の演出、波形、口パク、粒子、旧作品、持ち運び、検査 | 202 | 0 |
| 別計測で重ね順、透明度、部分白黒、音声位置 | 13 | 0 |

| 1920×1080の条件 | 中央値 | 95%点 | 最大 |
| --- | ---: | ---: | ---: |
| 動く絵を含む2階層を再生位置の変更で96フレーム測定 | 8.54ms | 21.80ms | 26.77ms |
| 静止した参照を9つ重ねる、静止画面の再描画を省く前 | 19.22ms | 30.47ms | |
| 同じ9つの参照、最終版で再計測 | 16.59ms | 17.07ms | |

### 決めたこと

- 作品内では現在の参照元を使う。戦闘地図へは取り込んだ時点の内容を保存し、更新するときは取り込み直す。
- 参照先は4段、展開した合計は512トラックを上限とする。同時に表示する子の内部画面は1080pの4面分を上限にして、必要に応じて内部の解像度を下げる。
- 不透明度のキーは絵に使い、音の大きさは参照元の音トラックで調整する。

作業元は `81f9b53`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-compositions-dec03`。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-03_cutscene-compositions.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/cutscene-compositions.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/battle_cutscene.gd（許可：prototypes/09_strategy/scripts/battle_cutscene.gd）
OK  prototypes/09_strategy/scripts/editor/tool_gimmick.gd（許可：prototypes/09_strategy/scripts/editor/tool_gimmick.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_composition.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_composition.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_authoring.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_authoring.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_event_view.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_event_view.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_main.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_main.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_map_editor.gd）
OK  prototypes/09_strategy/tests/check_cutscene_composition_refs.gd（許可：prototypes/09_strategy/tests/check_cutscene_composition_refs.gd）
OK  prototypes/09_strategy/tests/check_cutscene_compositions.gd（許可：prototypes/09_strategy/tests/check_cutscene_compositions.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_compositions.gd（許可：prototypes/09_strategy/tests/editor_cutscene_compositions.gd）
結果：OK 19 件、NG 0 件
```
