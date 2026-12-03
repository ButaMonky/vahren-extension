# 立ち絵と演出にマスクを付ける

## まとめ

戦略の演出で立ち絵や「演出の参照」にマスクを付け、四角・楕円・PNGの透明度で見せる範囲を決める。反転、位置、幅と高さに対応する。四角と楕円の縁はぼかせる。下見の枠を動かし、時刻ごとの位置・大きさ・ぼかしをキーで指定できる。

![参照した演出を、透明・半透明・不透明のPNGで切り抜いた1920×1080の編集画面](images/cutscene-masks.png)

- 立ち絵の部品は重ねてから一度だけ切り抜く。半透明の部分で部品が重なっても濃さが変わらないことを確認した。
- 画面でPNGを選び、立ち絵の四角い範囲をドラッグしてキーを更新した。真上と斜めの2画面、別の場所へ移した作品の戦略と通常戦闘で、同じ部分が透けることを確認した。
- PNGから図形へ切り替えたり無効にしたりしても、戻すための設定と使っていたPNGを保存する。選び直した画像は同じファイル名でも読み直す。通常の草稿で素材参照が失われた場合、「作品の検査」から使っている場面を開ける。
- 受け取った作品の同梱PNGが足りないときは、開く時点で不足を知らせる。

## 試験と測定

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080の編集、ドラッグ、持ち運び、2画面、戦略と戦闘 | 53 | 0 |
| 形・時刻・既定値の計算、PNG素材の参照 | 36 | 0 |
| 既存の入れ子、編集、戦闘、作品の検査と持ち運び | 268 | 0 |
| 別の画素試験（半透明、反転、重ね順、切替、縮小表示、骨の動き） | 21 | 0 |

| 1920×1080の条件 | 中央値 | 95%点 | 最大 |
| --- | ---: | ---: | ---: |
| 動く絵を含む2階層に2種類のマスクをかけ、96フレームの下見を変更 | 9.41ms | 26.85ms | 31.93ms |
| 静止した絵のマスクを動かす別計測（立ち絵6面と参照4面） | 11.92ms | 12.42ms | |

静止した絵でマスクだけを動かしたとき、元の絵の描き直しは0回。合成用の画面は合計8,291,620ピクセルで、1080pの4面分の上限内だった。

## 決めたこと

PNGは画像の透明度を使い、図形のぼかしは輪郭の内側に掛ける。反転は画面全体で、見える範囲と見えない範囲を入れ替える。

作業元は `f8a44af`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-masks-dec03`。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-03_cutscene-masks.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/cutscene-masks.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/battle_cutscene.gd（許可：prototypes/09_strategy/scripts/battle_cutscene.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_project_inspector.gd）
OK  prototypes/09_strategy/shaders/cutscene_layer_mask.gdshader（許可：prototypes/09_strategy/shaders/cutscene_layer_mask.gdshader）
OK  prototypes/09_strategy/tests/check_cutscene_mask_assets.gd（許可：prototypes/09_strategy/tests/check_cutscene_mask_assets.gd）
OK  prototypes/09_strategy/tests/check_cutscene_masks.gd（許可：prototypes/09_strategy/tests/check_cutscene_masks.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_masks.gd（許可：prototypes/09_strategy/tests/editor_cutscene_masks.gd）
結果：OK 13 件、NG 0 件
```
