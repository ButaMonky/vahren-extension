# タイムラインの帯の順番を変える

## 1. まとめ

タイムラインの「上へ」「下へ」で、選んだ帯を一つずつ移せる。同じ描画の層では一覧の下にある帯が手前に重なる。背景・立ち絵・字幕などの層の順番は固定。再生位置、選んだ項目、イージング、マスクと素材はそのまま使える。

## 2. 操作

1. 戦略地図からイベント編集を開き、演出の場面を選ぶ。
2. タイムラインで対象の帯を選び、「上へ」か「下へ」を押す。「帯」「項目のキー」「コマ表」のいずれからも使える。
3. 再生位置を動かさず下見の重なりを確認し、作品を保存する。

![青い立ち絵の帯を上、赤い立ち絵の帯を下にした直後](images/cutscene-track-order.png)

## 3. 確認

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 1920×1080でボタンを操作、同じ位置での画素、キー、保存、移動した作品の再生 | 15 | 0 |
| 空の場面・3種類の表示と選択・再生位置・編集通知の追加確認 | 16 | 0 |

基点は `81e248d`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-track-order-dec03`。担当Issueは #231。

## 4. 変更範囲の検査

```
OK  docs/codex/reports/2026-12-03_cutscene-track-order.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/cutscene-track-order.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_track_order.gd（許可：prototypes/09_strategy/tests/editor_cutscene_track_order.gd）
結果：OK 4 件、NG 0 件
```
