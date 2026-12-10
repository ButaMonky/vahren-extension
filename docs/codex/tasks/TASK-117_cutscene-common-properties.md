# TASK-117：演出の「どの物にも同じ基本の項目」（AviUtl の標準の項目）
- 元 Issue：#630（演出の土台）。作者の指示（2026-12-04）：移動・回転・透明度などの基本の項目は必ず。AviUtl の基本の機能は全部作り直す。
- 前提：TASK-116（重ね順を自由に）の取り込み後に着手（`cutscene_canvas.gd` を共に触るため）。
- 元：`prototypes-02-09`（TASK-116 の取り込み後）。決まりは今まで通り（#228 の流れ）。

- ファイルの場所：`scripts/`・`shaders/`・`data/`・`tests/` は `prototypes/09_strategy/` の中。`docs/` はリポジトリの直下。
## 今の作り（調べた結果。`cutscene_sample.gd` の CHANNELS ほか）
| 種類 | 位置 | 拡大 | 透明度 | 回転 | 合成モード | マスク |
|---|---|---|---|---|---|---|
| 背景 `background` | x・y（左上） | scale | ○ | × | × | × |
| 立ち絵 `portrait` | x・y（足元） | scale | ○ | rotation | 通常・加算・乗算・スクリーン | ○（四角・楕円・PNG） |
| コマ送り `frame_clip` | x・y | scale | ○ | rotation | × | × |
| シーン `composition` | x・y（中心） | scale | ○ | rotation | 4種 | ○ |
| 字幕 `caption` | x・y | × | ○ | × | × | × |
| パーティクル `particle` | x・y（出る所） | size（粒） | ○ | × | 通常・加算 | × |
| 色の効果 `effect` | 画面全体 | × | ○ | × | × | × |
- 縦横比・Z・X軸回転・Y軸回転・中心は、どの種類にも無い。カメラ（x・y・zoom）は #682（カメラ制御）で別に扱う。音・揺れ・範囲の効果（ゆがみ・白黒・発光）はこの作業の対象外（範囲の効果は後の「フィルタオブジェクト」）。

## 1. 基本の項目（絵を描く種類すべてに足す）
対象：`background`・`portrait`・`frame_clip`・`composition`・`caption`・`particle`。`effect` は透明度・合成モード・マスクだけ（画面全体の色なので位置・回転は無し）。

| 項目 | AviUtl の呼び名 | 既定値 | 範囲 | 意味 |
|---|---|---|---|---|
| `x`・`y` | X・Y | 種類ごとの今の既定値 | 今の範囲 | 今の意味のまま（基準の点は種類ごとに今と同じ） |
| `z` | Z | 0 | -10000〜10000 | 奥行き。2 章 |
| `scale` | 拡大率 | 今の既定値 | 今の範囲 | 今のまま（パーティクルは出る範囲全体の拡大。粒の size は別に残す） |
| `aspect` | 縦横比 | 0 | -100〜100 | 0 で元の形。正で縦長（横を 1−aspect/100 倍）、負で横長（縦を 1+aspect/100 倍）。AviUtl と同じ考え方 |
| `opacity` | 透明度 | 1.0 | 0〜1 | 今のまま。画面の表示は AviUtl に合わせて「透明度 0〜100（0 が不透明）」で見せ、保存は今の opacity（1 が不透明）のまま。変換は表示だけ |
| `rotation` | 回転（Z軸回転） | 0 | -36000〜36000（度） | 今のまま。無かった種類にも足す |
| `rotation_x` | X軸回転 | 0 | -36000〜36000 | 2 章 |
| `rotation_y` | Y軸回転 | 0 | -36000〜36000 | 2 章 |
| `center_x`・`center_y` | 中心X・中心Y | 0 | -10000〜10000（px） | 回転・拡大・縦横比の中心を、種類の基準の点からずらす |
| `blend`（帯の設定、キーなし） | 合成モード | `normal` | 3 章 | 全部の種類で選べる |
| `mask`（帯の設定） | マスク | なし | 今の形 | 全部の種類で使える（今は立ち絵とシーンだけ） |
| `backface_hidden`（帯の設定） | 裏面を表示しない | false | bool | X・Y軸回転で裏を向いたら描かない |

- 検査は `CHANNELS[kind]` にある項目だけを通す作り（`_validate` の properties・keys の確認）なので、新しい項目は必ず `CHANNELS` の各種類に足す。合成モードの検査（今は `kind != PARTICLE and kind not in MASKABLE_KINDS` で弾いている所）も全部の種類で通るように直す。
- **キーを打てる**のは `x`〜`center_y`（TASK-115 の移動方法がそのまま使える）。
- 保存の形の例：
```json
{"id": "hero", "kind": "portrait", "start": 0, "end": 6, "blend": "overlay", "backface_hidden": true,
 "properties": {"aspect": 0, "center_x": 0, "center_y": -180},
 "keys": {
   "rotation_y": [[0.0, 0, "inout"], [1.0, 180, "linear"]],
   "z":          [[0.0, 0, "linear"], [2.0, 300, "linear"]],
   "opacity":    [[0.0, 0.0, "linear"], [0.5, 1.0, "linear"]]
 }}
```
- **古い演出の見た目は変えない**：新しい項目がすべて既定値なら、描き方は今と全く同じ処理を通る（新しい計算を通しても同じ画素になること＝試験で確かめる）。

## 2. Z と X軸・Y軸回転の描き方（カメラ制御が無いとき）
- 透視（遠くの物ほど小さく見える）の焦点距離を `F := 1024.0`（定数、`cutscene_sample.gd`）とする。
- 物の四隅を、中心（基準の点＋center）のまわりで 縦横比 → 拡大 → X軸回転 → Y軸回転 → Z軸回転 の順に 3D で回し、`z` を足してから、画面の中心（960, 540）を消失点として `F / (F + 奥行き)` 倍に縮めて画面に投影する。
- 投影した四隅で絵を描く：立ち絵・背景・コマ送り・字幕は `draw_polygon`（四角形を三角形2枚、uv つき）で、シーン・マスクありの立ち絵などの出力（TextureRect）は四隅の変形のシェーダー（`shaders/cutscene_object_quad.gdshader`、新規）で描く。
- 四隅の奥行きが `-F + 1` 以下（カメラの後ろ）になる物は描かない。
- `backface_hidden` が true で、投影した四角形が裏向き（四隅の巡る向きが逆）なら描かない。
- `z`・`rotation_x`・`rotation_y` がすべて 0 のときは今の 2D の描き方のまま（性能と、古い演出の画素を守るため）。
- 字幕の文字は、四角い字幕の絵を作ってから四隅の変形で描く（文字ごとに回すのは別の作業「1文字ずつ動かす」）。
- パーティクルは、出る範囲の出力全体を1枚の絵として変形する（粒の 3D はやらない）。
- カメラ制御（#682）が入ったら、F と消失点はカメラの設定に置き換わる。この作業では関数を `project_quad(corners_3d: PackedVector3Array, camera: Dictionary) -> PackedVector2Array` に分けておき、camera が空なら上の既定を使う。

## 3. 合成モード（AviUtl の 13 種）
| id | AviUtl の呼び名 | 式（下の色 b、上の色 s、結果を上の透明度で混ぜる） |
|---|---|---|
| `normal` | 通常 | s |
| `add` | 加算 | b + s |
| `subtract` | 減算 | b − s |
| `multiply` | 乗算 | b × s |
| `screen` | スクリーン | 1 − (1−b)(1−s) |
| `overlay` | オーバーレイ | b<0.5 なら 2bs、それ以外 1−2(1−b)(1−s) |
| `lighten` | 比較（明） | max(b, s) |
| `darken` | 比較（暗） | min(b, s) |
| `luminosity` | 輝度 | b の色合い・鮮やかさに s の明るさ |
| `color` | 色差 | b の明るさに s の色合い・鮮やかさ |
| `soft_light` | 陰影 | ソフトライトの式（W3C の式） |
| `hard_light` | 明暗 | ハードライトの式（オーバーレイの b と s を入れ替えた形） |
| `difference` | 差分 | |b − s| |
- 色の計算は 0〜1 で切り詰める。`normal`・`add`・`subtract`・`multiply` は Godot の `CanvasItemMaterial` の合成でよい（今の仕組み）。それ以外は、その段の位置で `BackBufferCopy`（それまでの絵を読む）＋今ある合成のシェーダー `shaders/cutscene_layer_blend.gdshader`（今は blend_mode 1＝加算・2＝乗算・3＝スクリーン）に13種を足して描く。今の `_apply_output` の「合成する帯だけ直前の色を取得する」をこの13種に広げる形。blend_mode の番号は今の 1〜3 を変えない。
- パーティクルも13種を選べる（今は通常・加算）。
- 名前と式の対応は、AviUtl の中身を使わず一般的な式で作る。作者が AviUtl と比べて違和感があれば直す（報告書の「確認できないこと」）。
- 言葉の表（TASK-115 の `terms.json`）に 13 種の呼び名を足す（AE 側：通常・加算・減算・乗算・スクリーン・オーバーレイ・比較（明）・比較（暗）・輝度・カラー・ソフトライト・ハードライト・差）。

## 4. マスクを全部の物に
- `MASKABLE_KINDS` を、1 章の対象の種類すべてと `effect` に広げる。マスクの形は今と同じ（四角・楕円・PNG）。ベジェのマスクは後の作業。
- マスクは、物の変形（拡大・回転・Z・軸回転）の**後**の画面の上で切り抜く（今の立ち絵と同じ考え方）。マスクの位置を物に付けて動かすかは今の設定のまま。

## 5. 画面（`cutscene_editor.gd`）
- 帯の設定の欄の一番上に「基本の項目」のまとまりを、AviUtl の設定ダイアログと同じ並びで置く：X・Y・Z／拡大率・縦横比／透明度／回転（Z）・X軸回転・Y軸回転／中心X・中心Y。各行に、値・スライダー・中間点（キー）の◆ボタン・移動方法の選択（TASK-115）。
- その下に「合成モード」OptionButton（13種、言葉の表の名前）と「裏面を表示しない」チェック。
- 種類ごとの項目（字幕の文字・立ち絵の表情など）は、その下にこれまで通り。
- 下見の上で物をつかんで動かす（今はカメラだけ）は別の作業（#625）。この作業では入れない。

## さわってよいファイル
- `scripts/strategy/cutscene_sample.gd`（CHANNELS・検査・`MASKABLE_KINDS`・合成モードの一覧・`project_quad`）
- `scripts/strategy/cutscene_canvas.gd`（2〜4 章の描き方）
- 新規：`shaders/cutscene_object_quad.gdshader`。変更：`shaders/cutscene_layer_blend.gdshader`（合成モードを足す）
- `scripts/strategy/cutscene_editor.gd`（5 章）
- `data/system/terms.json`（項目名と合成モードの呼び名を足す）
- 試験（新規）：`tests/check_cutscene_common_properties.gd`、`tests/cutscene_common_properties_pixels.gd`、`tests/cutscene_blend_modes_pixels.gd`、`tests/editor_cutscene_common_properties.gd`
- `docs/editor-guide.md`（基本の項目と合成モードの表）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-630-common-properties.md`

さわらない：カメラ（#682）、範囲の効果（ゆがみ・白黒・発光）、`keyframes.gd`、`cutscene_composition.gd`。

## 合格の試験
1. `check_cutscene_common_properties.gd`（計算）
   - 1 章の対象の種類すべてに新しい項目の既定値がある。範囲外・型違いはエラー。`effect` に位置・回転の項目を書くとエラー。
   - `project_quad`：z=0・軸回転 0 なら投影は 2D の変形と同じ。z=F のとき大きさ 1/2。rotation_y=90 で幅 0、180 で左右反転（裏向き）。カメラの後ろは「描かない」。
   - 縦横比 50 で横が 0.5 倍、-50 で縦が 0.5 倍。中心をずらすと回転の中心が動く。
2. `cutscene_common_properties_pixels.gd`（xvfb）
   - **今ある演出の見本すべて**が、作業の前と後で同じ画素（0.5 秒ごと）。
   - 立ち絵・背景・字幕・シーン・コマ送り・パーティクルそれぞれで、回転・縦横比・Z・X/Y軸回転・中心を変えた絵を書き出し、報告書に貼る。期待の形（四隅の位置）と ±1px で合う。
   - 裏面を表示しない＋Y軸回転 180 で描かれない。
3. `cutscene_blend_modes_pixels.gd`（xvfb）
   - 決まった色の下地（例 #4080C0）に決まった色の四角（例 #C08040、透明度 1 と 0.5）を 13 種で重ね、中心の画素が 3 章の式の値と ±2/255 で合う。パーティクルでも通常・加算・乗算を確かめる。
4. `editor_cutscene_common_properties.gd`
   - 基本の項目が全部の種類に並び、値の変更・中間点の追加・移動方法の選択が保存され、Undo で戻る。透明度の表示が「0 が不透明」になっている。
   - 合成モード・裏面を表示しない・マスクが全部の種類で選べる。
   - xvfb で設定の欄の画像を書き出し、報告書に貼る。
5. 今ある演出・イベントの試験がすべて通ること（本数を報告書に）。`bench_cutscene_surface_reuse.gd` の前と後。

## 確認できないこと（報告書に書く）
- 合成モード（特に輝度・色差・陰影・明暗）と縦横比が AviUtl 本体と同じ見え方かどうか。作者が比べて違えば直す。
