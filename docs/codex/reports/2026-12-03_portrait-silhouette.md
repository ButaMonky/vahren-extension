# 立ち絵を影絵にする演出

## 1. まとめ

立ち絵の「影絵の強さ（%）」をキーフレームで変えられる。0%は元の色、100%では黒い輪郭になる。透明な穴や別の立ち絵、背景は元の状態を保つ。枠から上にはみ出す絵、骨と四隅で動かす絵にも使える。

「水路の街」の終盤で、見張りが影絵から色つきに戻る編集可能な見本を入れた。

![水路の街で見張りを影絵にした例](images/portrait-silhouette.png)

## 2. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 影絵の制作、PNGと骨付き素材、再生・保存・実画素（1920×1080） | 14 | 0 |
| 立ち絵の枠 | 14 | 0 |
| 範囲の白黒 | 21 | 0 |
| 戦略イベントの四隅変形 | 7 | 0 |
| 戦略演出の時間評価 | 9 | 0 |
| 戦略イベント | 10 | 0 |
| 水路の街の通し試作 | 24 | 0 |

追加前は同じ操作で影絵の項目が見つからず失敗した。追加後は100%で黒くなり、キーを巻き戻すと元の色へ戻った。PNG、透明部分のある四隅付き素材、ゲーム内の再生で確認した。

## 3. 変更したファイル

- `cutscene_sample.gd` で影絵の初期値と強さを検査・補間する。古い演出の初期値は0%。
- `cutscene_editor.gd` に割合の入力とキーの表示を追加。
- `cutscene_canvas.gd` が立ち絵の色を暗くする。透過や枠は従来の描画を共用。
- `city_workshop.json` に編集できる影絵の場面を追加。
- `editor_portrait_silhouette.gd` で画面操作と画素を確認。

## 4. 画面で確かめる

1. 「水路の街を遊ぶ」の編集画面で、終盤の見張りが出る演出を開く。
2. 「立ち絵」の項目「影絵の強さ（%）」を選び、再生位置を前後に動かす。
3. 好きな時刻に「再生位置にキーを足す」を選び、影絵になる時刻を調整する。

作業元 `97e822f`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-authoring-roundtrip-dec03`。

## 5. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_portrait-silhouette.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/portrait-silhouette.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/data/strategy/city_workshop.json（許可：prototypes/09_strategy/data/strategy/city_workshop.json）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/tests/editor_portrait_silhouette.gd（許可：prototypes/09_strategy/tests/editor_portrait_silhouette.gd）
結果：OK 7 件、NG 0 件
```
