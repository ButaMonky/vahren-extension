# 布の端を固定して中央を曲げる格子のピン

## 1. まとめ

「ボーン・動き」の画像パーツに「格子で変形（3×3）」を追加。9点を個別にドラッグし、それぞれを骨につなげる。同じ骨を3点の列にまとめて設定できる。左端を固定し、中央と右だけを曲げた自作の旗を保存し、戦略の演出と通常戦闘中の演出で描いた。

![自作の旗の中央をピンで曲げる](images/motion-mesh-studio.png)

## 2. 決めたこと

- 1点を1本の骨に結ぶ。選択中の骨と同じ接続を列へ適用できる。ずれは画像の幅・高さに対する割合で入力する。格子と四隅を切り替えると、角の設定を引き継ぐ。動かしたピンや切り替えは元に戻せる。
- 接続を変更したときは組み立て時の位置を保つ。骨にキーフレームを足し、既存のイージングでピンを動かす。ピンにつながった骨を削除する前には付け替えを案内する。
- 3×3の格子を4つの四角、計8個の三角形として描く。戦略と戦闘の演出で、カメラ・枠内と上のはみ出しを同じ描画で扱う。単独で戦場を動く部隊の通常描画は従来の四隅・パーツ描画を使用する。複数の骨の影響度を1点で混ぜる編集も今後の作業。
- 作業元 `d97c5f9`。作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-motion-mesh-pins-dec03`。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080でピンのドラッグ・列の骨指定・数値・保存・巻き戻し | 14 | 0 |
| 1920×1080の戦略と通常戦闘中の演出・枠と画素・巻き戻し | 21 | 0 |
| スタジオの四隅 | 16 | 0 |
| 四隅の計算／演出 | 16／7 | 0 |
| 演出の白黒／粒子／戦闘での演出取り込み | 21／35／24 | 0 |

1920×1080でメッシュを使う立ち絵を24トラック（同時192三角形）並べ、読み込み後に再生位置を前後に240回動かした。操作から描画完了まで中央値5.26ms、95パーセンタイル6.94ms、最大8.11ms。Godot 4.7.2 Compatibility、AMD Radeon、VSyncなし。計測場面は旗のみで、戦闘や別の効果の負荷は含まない。

1. 「ボーン・動き」の「組み立て」でPNGを選び、「格子で変形（3×3）」をオンにする。
2. 中央のピンを別の骨に結ぶ。同じ骨で右列を動かすなら「右列」を押す。
3. 「動き」で骨にキーを置き、タイムラインを前後へ動かす。保存した文書は演出で「立ち絵」の素材に選べる。

## 4. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_motion-mesh-pins.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/motion-mesh-studio.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/editor/motion_rig_canvas.gd（許可：prototypes/09_strategy/scripts/editor/motion_rig_canvas.gd）
OK  prototypes/09_strategy/scripts/motion_rig.gd（許可：prototypes/09_strategy/scripts/motion_rig.gd）
OK  prototypes/09_strategy/scripts/motion_rig_art.gd（許可：prototypes/09_strategy/scripts/motion_rig_art.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_mesh_pins.gd（許可：prototypes/09_strategy/tests/editor_cutscene_mesh_pins.gd）
OK  prototypes/09_strategy/tests/editor_motion_mesh_pins.gd（許可：prototypes/09_strategy/tests/editor_motion_mesh_pins.gd）
結果：OK 10 件、NG 0 件
```
