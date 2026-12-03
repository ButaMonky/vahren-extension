# 戦略・戦闘の演出に水面のゆがみを足す

## 1. まとめ

演出の「ゆがみ」で、指定範囲の絵を波で揺らせる。揺れの大きさ・波長・速さ・向き・ぼかしにキーとイージングを設定できる。地図ギミック、戦闘、戦略の再生で同じ演出を使う。「水門の夜」の見本では、灯りが揺れる水面から既存の「鐘が鳴る前に」の章へ進む。

## 2. 決めたこと

- 適用範囲は演出の画面上の四角。立ち絵と背景を描いた後に波をかけ、字幕をその上に描く。画面の表示順で帯を最大4本重ねる。無効の帯や揺れが0の帯は描画に使わない。
- 波の時刻は帯の始まりから数える。再生線を前後に動かすと同じ時点で同じ絵になる。速さ0で止まり、負の値で逆向きに流れる。
- 演出の表示範囲だけを参照し、波が届く矩形と補間に使う周囲2画素をコピーする。入れ子の演出は透明度を保つ。 [Godotの画面参照シェーダー](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html)
- Moho 12の同梱『Moho 12 Users Manual』PDF 249〜251ページでは、絵を三角形の網に結び、網を動かして絵の一部を変形する操作を確認した。今回の見本には水面を囲む四角と、時間で変えられる波を使った。三角形の網を編集する機能は未実装。

## 3. 操作

1. タイトルで「水門の夜の見本を遊ぶ」を選び、勢力を選ぶと見本が始まる。
2. 編集する場合は、見本を選んだあと「戦略地図を作る」からイベントを開く。「ゆがみ」の帯を選び、「素材と時間」で波の数値を変える。
3. 「下見で枠を動かす」を有効にして水面を囲む。「項目」でキーを加えて再生線を前後に動かす。

## 4. 素材

「水門の夜」の背景 `watergate-night.png` はこの作業で新規生成した。依頼した画題は、架空の中世の水門、黄昏の石造りの街、川に映る灯りを描いた横長のドット絵。生成ツールの内蔵モードを使用した。

![水門の夜で水面に映る灯りが揺れる](images/cutscene-watergate-night.png)

## 5. 確認

| 試験 | 成功 | 失敗 |
|---|---:|---:|
| 波の時刻、キーと値の範囲、保存、入れ子の上限 | 23 | 0 |
| 波の画素、重ね順、透明度、余白、逆再生 | 15 | 0 |
| 編集、保存と再読込、別フォルダーへの移動、真上と斜めの下見、通常戦闘、同梱見本 | 34 | 0 |
| 既存の演出、マスク、粒子、口の動き、戦闘の演出、作品の持ち運び | 256 | 0 |

1920×1080の描画範囲で680×460の波を重ね、垂直同期を切って各36フレームを計測した。

| 波の数 | 中央値 | 95パーセンタイル |
|---|---:|---:|
| 0本 | 3.28 ms | 4.47 ms |
| 1本 | 3.55 ms | 4.73 ms |
| 4本 | 4.33 ms | 5.57 ms |

- 基点は `09dc748`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-distortion-dec03`。
- C++と地図の読み書きは変更範囲外。全試験と照合値は今回の対象外。
- 収録見本の再生と次章への参照を確認した。追加した見本で既存章の結末まで改めて遊ぶことは確認に含めていない。

## 6. 変更範囲の検査

```
OK  docs/codex/reports/2026-12-03_cutscene-distortion.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/cutscene-watergate-night.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/data/strategy/art/watergate-night.png（許可：prototypes/09_strategy/data/strategy/art/watergate-night.png）
OK  prototypes/09_strategy/data/strategy/watergate_night.json（許可：prototypes/09_strategy/data/strategy/watergate_night.json）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/scripts/strategy/strategy_main.gd（許可：prototypes/09_strategy/scripts/strategy/strategy_main.gd）
OK  prototypes/09_strategy/shaders/cutscene_region_ripple.gdshader（許可：prototypes/09_strategy/shaders/cutscene_region_ripple.gdshader）
OK  prototypes/09_strategy/tests/check_cutscene_distortion.gd（許可：prototypes/09_strategy/tests/check_cutscene_distortion.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_distortion.gd（許可：prototypes/09_strategy/tests/editor_cutscene_distortion.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_ripple_pixels.gd（許可：prototypes/09_strategy/tests/editor_cutscene_ripple_pixels.gd）
結果：OK 14 件、NG 0 件
```
