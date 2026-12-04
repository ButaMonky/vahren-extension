# TASK-120：フィルタオブジェクト（AviUtl 式）と、範囲の効果の移し替え
- 元 Issue：#630（演出の土台）。AviUtl の「フィルタオブジェクト」を作り、今の範囲の効果（ゆがみ・白黒・発光）をその上に移す。
- 前提：TASK-118（フィルタを帯に積む仕組みと最初のフィルタ）の取り込み後に着手。TASK-119 とは別の所を触るが、`cutscene_canvas.gd` を共に触るので TASK-119 の後。
- 元：`prototypes-02-09`（TASK-119 の取り込み後）。決まりは今まで通り（#228 の流れ）。
- ファイルの場所：`scripts/`・`shaders/`・`data/`・`tests/` は `prototypes/09_strategy/` の中。`docs/` はリポジトリの直下。

## 今の作り（調べた結果）
- 範囲の効果は帯の種類が3つ：`region_distortion`（ゆがみ：amount・wavelength・rate・angle・feather）、`region_grayscale`（白黒：strength）、`region_glow`（発光：strength・radius・threshold・feather）。どれも `region`（x・y・width・height の四角）と `enabled` を持ち、各4本まで。
- 描き方（`cutscene_canvas.gd`）：ゆがみ＝`_sync_ripples`（`BackBufferCopy`＋`cutscene_region_ripple.gdshader`）、白黒＝`_sync_grayscale`（`BackBufferCopy`＋`cutscene_region_grayscale.gdshader`）、発光＝`_sync_glows`・`_render_glow_scene`（画面全体を子画面に描き直し、明るい所を取り出して横・縦にぼかして足す、`cutscene_region_glow.gdshader`）。
- TASK-116 で、ゆがみと白黒は「その段より奥だけ」にかかるようになり、発光だけは字幕以外の全部にかかる例外のまま。

## 1. フィルタオブジェクト（新しい種類 `filter_object`）
```json
{"id": "heat", "kind": "filter_object", "start": 0, "end": 6,
 "mask": {"kind": "rectangle", "enabled": true, "invert": false},
 "properties": {"mask_x": 640, "mask_y": 360, "mask_width": 640, "mask_height": 360, "mask_feather": 24},
 "filters": [
   {"type": "wave_warp", "enabled": true, "properties": {"wave": "sine", "height": 12, "width": 80, "speed": 0.7, "angle": 0}},
   {"type": "monochrome", "enabled": true, "properties": {"color": "#ffffffff", "strength": 60, "keep_luminance": true}}
 ]}
```
- その段より上の段（奥、TASK-116 の順）で描かれた絵の全部に、`filters` を上から順にかける（AviUtl のフィルタオブジェクトと同じ）。下の段（手前）にはかからない。
- かける範囲は**マスク**で決める（TASK-117 のマスク：四角・楕円・PNG、縁のぼかし、反転）。マスクが無ければ画面全体。マスクの外は元の絵のまま。
- 透明度（`opacity`）：フィルタをかけた絵と元の絵の混ぜ具合（0 で元のまま、1 で全部かかる）。キーが打てる。
- 位置・回転などの基本の項目は持たない（画面全体にかかる物なので）。マスクの位置は今のマスクの項目で動かす。
- 作り（2026-12-05 に変更）：上の段（奥）をまとめて子画面に描き（TASK-118 のフレームバッファと同じ作り）、その絵を **Claude の部品 `scripts/strategy/cutscene_filters.gd`** の `Filters.setup(絵, filters)` に渡し、毎コマ `update(帯の中の時刻)`。`output` を、マスクと透明度で元の絵と混ぜてその段の位置に置く。**シェーダーを新しく作らない**（`cutscene_filters.gd` と `shaders/cutscene_filter_*.gdshader` はさわらない。足りない所は報告書に書く）。
- 同時に見えるフィルタオブジェクトは 8 個まで（超えたら検査でエラー）。
- `CHANNELS`（`opacity` とマスクの項目だけ）・`KINDS`・検査・エディターの「物を追加」に足す。

## 2. ラスター（AviUtl の「ラスター」）は部品の波形ワープで作る
- 新しい種類は作らない。部品の `wave_warp`（波形ワープ）を使う：`wave: "sine"`、`height` ＝振幅（px）、`width` ＝波の長さ（px）、`speed` ＝1秒あたりの波の数、`angle` ＝波の進む向き（0 で波が縦に進み、各行が横に揺れる＝AviUtl の横ラスター。90 で縦ラスター）。
- 画面の「＋」の一覧では、AviUtl の呼び名「ラスター」で `wave_warp` を出してよい（言葉の表 `terms.json`：`filter.wave_warp`＝AviUtl：ラスター、AE：波形ワープ）。
- 今の `cutscene_region_ripple.gdshader` と見た目が違う所（揺れの向き・位相）は、変換の時に数値を合わせ、合わない所は報告書に書く。

## 3. 今の範囲の効果を移す（古い演出は読み込み時に変換）
- `cutscene_sample.gd` に `static func upgrade_region_effects(shot: Dictionary) -> Dictionary`（複製を返す）。TASK-116 の `upgrade_layer_order` の**後**に、同じ3か所（エディターで開くとき・遊ぶ側・`cutscene_canvas.gd` の `present`）で呼ぶ。入れ子のシーンの中も変換する。
- 変換の表：
| 古い帯 | 新しい帯 |
|---|---|
| `region_distortion` | `filter_object`＋四角のマスク（`region` → mask_x・mask_y・mask_width・mask_height、`feather` → mask_feather）＋`wave_warp`（wave sine、amount → height、wavelength → width、rate → speed、angle は向きを合わせて変換） |
| `region_grayscale` | `filter_object`＋四角のマスク（縁のぼかし 0）＋`monochrome`（色 白、keep_luminance true、strength → strength） |
| `region_glow` | `filter_object`＋四角のマスク（feather → mask_feather）＋`glow`（strength、radius → range、threshold） |
- 帯の id・start・end・段の位置・`enabled`（false ならフィルタの `enabled` を false に）・キー（項目名を上の表のとおり付け替え）を引き継ぐ。
- **発光の段の位置**：古い演出の発光は「字幕以外の全部」にかかっていたので、変換するときは、その発光の帯を「字幕のすぐ上（字幕より奥で、ほかの全部より手前）」の段に移す。TASK-116 の変換で固定の順に並んでいるので、ふつうはもうその位置にある。
- 見た目：古い演出の見本は、作業の前と後で画素の差が 2/255 以内。単色化・グローの式が今の白黒・発光と違う所は、今の式に合わせる（今のシェーダーの計算を移す）。差が出る所は報告書に書く。
- 変換した後は、古い3つの種類の帯はデータに残らない。`KINDS` からは消さずに「読み込み専用」として残し（古いファイルを読むため）、エディターの「物を追加」の一覧からは外す。4本ずつの上限の検査は、変換前の古い帯にだけ使う。
- 今の描き方の関数（`_sync_ripples`・`_sync_grayscale`・`_sync_glows`・`_render_glow_scene` など）は、変換後は使われなくなる。フィルタオブジェクトの描き方に中身を移し、使われなくなった関数と試験は消してよい（消したものを報告書に一覧で）。

## 4. 画面
- 「物を追加」に「フィルタオブジェクト」。設定欄は、透明度・マスク・フィルタの一覧（TASK-118 の「＋」の欄と同じ作り）。
- 下見でマスクの四角をつかんで動かせる（今の範囲の効果の枠の操作を、マスクの枠の操作として移す）。
- 時間軸で、フィルタオブジェクトの段には印（例：段の名前の前に「◇」）を付け、tooltip「この段より上の段に効果がかかります」。

## さわってよいファイル
- `scripts/strategy/cutscene_sample.gd`（`filter_object`・`upgrade_region_effects`・検査）
- `scripts/strategy/cutscene_canvas.gd`（フィルタオブジェクトの描き方、範囲の効果の描き方の移し替えと削除）
- `shaders/`：新規は無し。今の region の3つのシェーダーは、変換後に使われなくなったら消してよい（`cutscene_filter_*.gdshader` はさわらない）
- `scripts/strategy/cutscene_editor.gd`（4 章。範囲の効果の専用の設定欄は、使われなくなったら消してよい）
- `data/system/terms.json`（言葉を足すだけ）
- 今ある範囲の効果の試験（`tests/` の region・glow・grayscale・ripple 関係）：新しい形に合わせて直すか、同じことを確かめる新しい試験に置き換える（置き換えた対応を報告書に）
- 試験（新規）：`tests/check_cutscene_filter_object.gd`、`tests/cutscene_filter_object_pixels.gd`、`tests/editor_cutscene_filter_object.gd`
- `docs/editor-guide.md`（範囲の効果の説明をフィルタオブジェクトの説明に書き換え）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-630-filter-object.md`

さわらない：`keyframes.gd`、カメラ（TASK-119）、マップギミックや戦闘の効果（別の仕組み）。

## 合格の試験
1. `check_cutscene_filter_object.gd`（計算）
   - `upgrade_region_effects`：3種類を表のとおりに変換。id・時刻・段の位置・enabled・キーを引き継ぐ。入れ子の中も変換。新しい形はそのまま。
   - `filter_object` の検査（位置・回転の項目はエラー、9個でエラー）。ラスター（`wave_warp`）の項目の変換。
2. `cutscene_filter_object_pixels.gd`（xvfb）
   - **今ある演出の見本すべて**（範囲の効果を使う物を含む）が、作業の前と後で画素の差 2/255 以内（0.5 秒ごと）。
   - フィルタオブジェクトを背景のすぐ下に置くと背景だけ、一番下に置くと全部にかかる（白黒で確かめる）。
   - マスクの外は元のまま。縁のぼかしで境目がなだらか。透明度 0.5 で半分かかる。
   - ラスター（`wave_warp`）の振幅 0 で元のまま。向き 0 と 90 で揺れる向きが変わる。
   - フィルタを2つ積んだ順番で結果が変わる。
3. `editor_cutscene_filter_object.gd`
   - フィルタオブジェクトを足し、フィルタを積み、マスクを下見で動かし、保存・読み込み・Undo。
   - 古い範囲の効果を持つ演出を開くと、フィルタオブジェクトに変わっていて、保存すると新しい形で残る。
   - 「物を追加」に古い3種類が出ない。
   - xvfb で設定欄と時間軸の画像を書き出し、報告書に貼る。
4. 今ある演出・イベントの試験がすべて通ること（本数、置き換えた試験の対応）。`bench_cutscene_surface_reuse.gd` の前と後。

## 確認できないこと（報告書に書く）
- AviUtl のラスター・フィルタオブジェクトと、項目の効き方が同じか。作者が比べて違えば直す。
