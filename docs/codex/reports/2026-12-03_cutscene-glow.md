# 灯火や魔法の光を周囲ににじませる

## 1. まとめ

演出の「発光」の帯で、囲んだ範囲の明るい色をその周囲へにじませる。「強さ」「広がり」「しきい値」「縁のぼかし」は時刻ごとにキーで変えられる。「水門の夜」の2場面目ではカメラが水門に寄り、灯りのにじみが広がる。

## 2. 操作

1. タイトルで「水門の夜の見本を遊ぶ」を選び、勢力を選ぶ。水門に寄る2場面目を見る。
2. 編集するときは見本を選んでから「戦略地図を作る」を開く。イベント「水門の夜」の2場面目で「発光」の帯を選ぶ。
3. 「下見で枠を動かす」で灯りの周りを囲む。「しきい値」を上げると明るい所だけが光る。「強さ」はにじみの量、「広がり」は届く距離。
4. 時間で変えたい場合は「項目」を選んでキーを足し、タイムラインの再生線を動かして確認する。

## 3. 決めたこと

- 発光は画面の四角で指定し、場面につき4本まで置ける。帯を無効にしても編集値とキーを保持する。
- 立ち絵や背景を描き、ゆがみ・白黒・発光を処理した後で字幕を描く。演出の参照でも親の範囲と透明度を守る。
- 光のにじみを作る際のしきい値と強さの考え方は、Godotの発光の説明を参照した。実装では演出ごとに範囲と時刻を決める。 [Godotの発光](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html#glow)
- 水門の背景素材は水面のゆがみの見本で作ったものを再利用した。 [水門の夜の制作報告](2026-12-03_cutscene-distortion.md)
- 元の画素がしきい値を超えるかを先に調べ、小さな描画面で光だけを横・縦にぼかす。広がりが大きい場合でも、細い光源の輪郭が離れた場所に繰り返し現れない。複数の発光は共通の明部を読み、帯の順で画面に重ねる。
- 基点は `6fa391b`、作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-glow-dec03`。

![水門の夜の2場面目、灯火の光と水面の波](images/cutscene-watergate-glow.png)

## 4. 確認

| 確認 | 成功 | 失敗 |
|---|---:|---:|
| 発光の値・キー・範囲・保存・参照 | 24 | 0 |
| 1920×1080の画素、3〜8 pxの光源、字幕、透明な演出、巻き戻し・再点灯 | 18 | 0 |
| 画面で編集、保存して開く、展開先から両画面の下見・通常戦闘、同梱見本 | 45 | 0 |
| 既存の演出、合成、ゆがみ、マスク、作品の持ち運び | 256 | 0 |

1920×1080、垂直同期なしで各36フレームを計測。背景を固定して発光の強さを変えた。環境変数 `VAHREN_GLOW_BENCH=1` で再計測できる。

| 発光範囲 | 帯 | 中央値 | 95パーセンタイル |
|---|---:|---:|---:|
| 680×460 | 0 | 9.02 ms | 17.00 ms |
| 680×460 | 1 | 10.09 ms | 15.74 ms |
| 680×460 | 4 | 10.40 ms | 16.55 ms |
| 全画面 | 0 | 7.29 ms | 15.45 ms |
| 全画面 | 1 | 11.44 ms | 21.09 ms |
| 全画面 | 4 | 18.77 ms | 24.11 ms |

カメラも動かす場合（`VAHREN_GLOW_BENCH_CAMERA=1`）の4本は、680×460で中央値17.55 ms、95パーセンタイル48.39 ms、全画面で中央値39.42 ms、95パーセンタイル46.25 ms。広い発光範囲を重ねて動かす場合には描画の負荷が残る。C++と地図の読み書きは変更範囲外のため、演出に関係する試験を実行した。

## 5. 変更範囲の検査

```
OK  docs/codex/reports/2026-12-03_cutscene-glow.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/cutscene-watergate-glow.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/data/strategy/watergate_night.json（許可：prototypes/09_strategy/data/strategy/watergate_night.json）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/shaders/cutscene_region_glow.gdshader（許可：prototypes/09_strategy/shaders/cutscene_region_glow.gdshader）
OK  prototypes/09_strategy/tests/check_cutscene_glow.gd（許可：prototypes/09_strategy/tests/check_cutscene_glow.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_glow.gd（許可：prototypes/09_strategy/tests/editor_cutscene_glow.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_glow_pixels.gd（許可：prototypes/09_strategy/tests/editor_cutscene_glow_pixels.gd）
結果：OK 12 件、NG 0 件
```
