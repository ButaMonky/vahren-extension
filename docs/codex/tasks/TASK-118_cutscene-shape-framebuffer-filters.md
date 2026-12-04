# TASK-118：演出の図形・フレームバッファ・基本のフィルタ効果
- 元 Issue：#630（演出の土台）。作者の指示（2026-12-04）：まずギャルゲー程度の演出が作れれば十分、凝ったスクリプトより基礎の機能。
- 前提：TASK-117（どの物にも同じ基本の項目・合成モード・マスク）の取り込み後に着手。
- 元：`prototypes-02-09`（TASK-117 の取り込み後）。決まりは今まで通り（#228 の流れ）。

- ファイルの場所：`scripts/`・`shaders/`・`data/`・`tests/` は `prototypes/09_strategy/` の中。`docs/` はリポジトリの直下。
## 作者の例（この作業で作れるようにする）
1. **気絶から目を覚ます**：フレームバッファ＋楕円のマスク（縦に開いていく）＋ぼかし（だんだん弱く）。
2. **会話で喋っていない側を暗く**：立ち絵に色調補正（明るさを下げる）。
3. **光る玉**：図形（黄色い円）＋ぼかし＋加算合成。

## 1. 図形オブジェクト（新しい種類 `shape`、AviUtl の「図形」）
```json
{"id": "orb", "kind": "shape", "start": 0, "end": 5, "blend": "add",
 "properties": {"shape": "circle", "size": 120, "line_width": 0, "color": "#ffe066ff", "sides": 5},
 "keys": {"x": [[0.0, 960, "linear"]], "y": [[0.0, 400, "repeat", {"period": 2.0}], [5.0, 380, "linear"]]},
 "filters": [{"type": "blur", "enabled": true, "properties": {"range": 24, "aspect": 0}}]}
```
| 項目 | AviUtl の呼び名 | 既定 | 範囲 | キー |
|---|---|---|---|---|
| `shape` | 図形の種類 | `circle` | `circle`（円）・`rect`（四角形）・`triangle`（三角形）・`pentagon`（五角形）・`hexagon`（六角形）・`star`（星形）・`polygon`（多角形） | なし |
| `size` | サイズ | 100 | 0〜4000 px | ○ |
| `line_width` | ライン幅 | 0（塗りつぶし） | 0〜4000 px。0 より大きいと縁だけ | ○ |
| `color` | 色 | `#ffffffff` | 色 | ○ |
| `sides` | 角の数（多角形） | 5 | 3〜64 | ○（整数に丸める） |
- 基本の項目（TASK-117）は全部使える。中心は図形の中心。
- 描き方：輪郭をなめらかにする（円は 128 分割以上、`draw_polygon`）。ドット絵の立ち絵と並べる物なので、アンチエイリアス（ふちのぼかし）は付けてよい（演出の画面の物で、地形タイルの決まりではない）。
- `CHANNELS`・`KINDS`・`ARRAY_KEYS`（`shapes`）・検査・エディターの「物を追加」の一覧に足す。

## 2. フレームバッファ（新しい種類 `framebuffer`、AviUtl の「フレームバッファ」）
```json
{"id": "wake", "kind": "framebuffer", "start": 0, "end": 4,
 "properties": {"clear_below": true},
 "mask": {"kind": "ellipse", "enabled": true, "invert": false},
 "keys": {"mask_height": [[0.0, 0, "out"], [2.5, 1080, "linear"]], "mask_feather": [[0.0, 200, "linear"]]},
 "filters": [{"type": "blur", "enabled": true, "properties": {"range": 40}, "keys": {"range": [[0.0, 40, "out"], [3.0, 0, "linear"]]}}]}
```
- その段より上の段（奥、TASK-116 の順）で描かれた絵をすべて1枚に取り込み、ふつうの絵の物として描く。基本の項目・マスク・合成モード・フィルタが全部かかる。
- `clear_below`（AviUtl の「バッファをクリア」）：true なら、取り込んだ段はそのまま描かず、フレームバッファの絵だけが見える（目覚めの例はこれ。マスクの外は黒＝画面の下地の色）。false なら、元の絵の上に取り込んだ絵を重ねる（ぼかしを重ねる・ずらすなどに使う）。
- 作り：上の段を1つのシーン（今の `composition` と同じ子画面＝SubViewport）に描き、その出力をフレームバッファの段の位置に置く。入れ子のシーンの中でも使える（その中の上の段だけ）。
- 1つの演出で同時に見えるフレームバッファは 4 個まで（重さのため。超えたら検査でエラー）。

## 3. フィルタ効果を帯に積む仕組み（AviUtl の「フィルタ効果の追加」）
- 帯に `filters: Array`。上から順にかかる（AviUtl と同じ）。各項目：
```json
{"type": "color_correct", "enabled": true, "properties": {"brightness": 100, "contrast": 100, "hue": 0, "luminance": 100, "saturation": 100},
 "keys": {"brightness": [[0.0, 100, "linear"], [0.3, 60, "linear"]]}}
```
- `properties` は値、`keys` は中間点（TASK-115 の移動方法がそのまま使える。キーの時刻は帯の中の時刻）。
- 対象：絵を描く種類すべて（背景・立ち絵・コマ送り・シーン・字幕・パーティクル・図形・フレームバッファ）。
- 順番：物を描く → フィルタを上から順に → マスク → 合成モードで重ねる。
- フィルタのある物は、その物だけを子画面（SubViewport）に描いてからフィルタをかける（今のマスクありの立ち絵と同じ考え方）。子画面は物が入る大きさ＋フィルタが広げる分（ぼかし・グロー・縁取り・シャドーの幅）だけ取る。
- 1つの帯にフィルタは 16 個まで。同時に見えるフィルタつきの物は 32 個まで（超えたら検査でエラー）。
- `enabled: false` のフィルタはかけない（保存は残る）。

## 4. 最初のフィルタ（AviUtl の呼び名、項目は AviUtl と同じ考え方）
| type | 呼び名 | 項目（既定） | 中身 |
|---|---|---|---|
| `blur` | ぼかし | `range` 範囲 0〜500（10）、`aspect` 縦横比 -100〜100（0） | ガウスぼかし（横・縦の2回）。今の発光のぼかし（`cutscene_region_glow.gdshader` の横・縦）を使い回す |
| `color_correct` | 色調補正 | `brightness` 明るさ 0〜200（100）、`contrast` コントラスト 0〜200（100）、`hue` 色相 -360〜360（0）、`luminance` 輝度 0〜200（100）、`saturation` 彩度 0〜200（100） | 100 で変化なし |
| `monochrome` | 単色化 | `color`（#ffffffff）、`strength` 強さ 0〜100（100）、`keep_luminance` 輝度を保持する（true） | 色を1色に寄せる |
| `glow` | グロー | `strength` 強さ 0〜200（40）、`range` 拡散 0〜500（30）、`threshold` しきい値 0〜100（40）、`color`（無し＝元の色） | 明るい所を広げて足す。今の発光のシェーダーの考え方を物ごとに |
| `border` | 縁取り | `size` サイズ 0〜500（3）、`blur` ぼかし 0〜100（10）、`color`（#000000ff） | 透明でない所の外側に色の縁 |
| `shadow` | シャドー | `x`（20）、`y`（20）、`density` 濃さ 0〜100（60）、`diffusion` 拡散 0〜500（10）、`color`（#000000ff）、`shadow_only` 影のみ（false） | ずらした影 |
| `clip` | クリッピング | `top`・`bottom`・`left`・`right` 0〜4000（0）、`center` 中心の位置を変更（false） | 端を切り落とす |
| `fade` | フェード | `fade_in` イン 0〜60 秒（0.5）、`fade_out` アウト 0〜60 秒（0.5） | 帯の始まりと終わりで透明度を変える（キーなし） |
- 言葉の表（`terms.json`）に、フィルタ名と項目名の AviUtl／AE の呼び名を足す（AE 側：ブラー（ガウス）・色相/彩度＋明るさ・コントラスト・色合い・グロー・境界線・ドロップシャドウ・切り抜き・フェード）。
- シェーダーは `shaders/` に置く（`cutscene_filter_blur.gdshader`・`cutscene_filter_color.gdshader`（色調補正と単色化）・`cutscene_filter_glow.gdshader`・`cutscene_filter_border.gdshader`（縁取りとシャドー））。クリッピング・フェードは描き方で行う。

## 5. 画面（`cutscene_editor.gd`）
- 帯の設定の欄の右上に「＋」ボタン（AviUtl の設定ダイアログの右上の「+」と同じ場所・役目）。押すとフィルタの一覧が出て、選ぶと一番下に足す。
- 足したフィルタは、基本の項目の下に、1つずつ折りたためるまとまりとして並ぶ。まとまりの見出しに：有効のチェック・名前・▲（上へ）・▼（下へ）・×（削除）。右クリックのメニューにも「上へ移動」「下へ移動」「削除」「コピー」「貼り付け」。
- 各項目の行は基本の項目と同じ作り（値・スライダー・中間点の◆・移動方法）。
- 「物を追加」の一覧に「図形」「フレームバッファ」を足す。
- すべて Undo に入る。

## さわってよいファイル
- `scripts/strategy/cutscene_sample.gd`（`shape`・`framebuffer`・`filters` のデータと検査）
- `scripts/strategy/cutscene_canvas.gd`（図形・フレームバッファ・フィルタの描き方）
- 新規：`shaders/cutscene_filter_blur.gdshader`・`cutscene_filter_color.gdshader`・`cutscene_filter_glow.gdshader`・`cutscene_filter_border.gdshader`
- `scripts/strategy/cutscene_editor.gd`（5 章）
- `data/system/terms.json`（言葉を足すだけ）
- 試験（新規）：`tests/check_cutscene_filters.gd`、`tests/cutscene_filters_pixels.gd`、`tests/cutscene_galge_examples_pixels.gd`、`tests/editor_cutscene_filters.gd`
- `docs/editor-guide.md`（図形・フレームバッファ・フィルタの節）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-630-shape-framebuffer-filters.md`

さわらない：範囲の効果（ゆがみ・白黒・発光）の帯（後の「フィルタオブジェクト」の作業で移す）、カメラ（#682）、`keyframes.gd`。

## 合格の試験
1. `check_cutscene_filters.gd`（計算・検査）
   - `shape`・`framebuffer`・`filters` の既定値と範囲・型の検査。フィルタ 17 個・フレームバッファ 5 個・フィルタつきの物 33 個でエラー。
   - フィルタの中間点が移動方法どおりに読める（帯の中の時刻）。`enabled: false` は `Cuts.sample` の結果に入らない。
2. `cutscene_filters_pixels.gd`（xvfb）
   - 各フィルタを、決まった絵（例：白い四角と赤い円）にかけて書き出し、報告書に貼る。数で確かめられる所を確かめる：色調補正の明るさ 50 で中心の画素がほぼ半分、彩度 0 で灰色、単色化の強さ 100 で指定の色合い、ぼかしの範囲 0 で元と同じ、範囲 20 で縁がなだらか、クリッピングで切った所が透明、フェードの真ん中で透明度 0.5。
   - フィルタの順を入れ替えると結果が変わる（例：ぼかし→縁取り と 縁取り→ぼかし）。
3. `cutscene_galge_examples_pixels.gd`（作者の例を見本の演出として作り、xvfb で書き出す）
   - **目覚め**：0 秒で画面のほとんどが黒、1.25 秒で中央に楕円の明るい所があり縁がぼけている、3 秒でほぼ全体が見えてぼかしが無い。
   - **喋っていない側を暗く**：立ち絵 A を明るさ 60 にした所の画素が、元のほぼ 0.6 倍。B は元のまま。
   - **光る玉**：黒い背景の上で、円の中心が明るい黄色、中心から 60px 外でも少し明るい（ぼかし＋加算）。背景が明るい所では加算で白に近づく。
   - この3つの演出のデータは `data/` の見本（ユーザーが開いて真似できる場所）にも置く。絵は自作の簡単な物だけ。
4. `editor_cutscene_filters.gd`
   - ＋でフィルタを足す・並べ替え・有効の切り替え・削除・コピーと貼り付け。保存・読み込み・Undo。
   - 図形・フレームバッファを足せる。図形の種類・サイズ・ライン幅・色。
   - xvfb で設定の欄（フィルタ3つ積んだ状態）の画像を書き出し、報告書に貼る。
5. 今ある演出・イベントの試験がすべて通ること（本数）。今ある演出の見本の画素が前と同じ。`bench_cutscene_surface_reuse.gd` の前と後、フィルタ 32 個の演出の 1 フレームの時間。

## 確認できないこと（報告書に書く）
- AviUtl の同じ名前のフィルタと見え方が同じか（項目の数値の効き方）。作者が比べて違えば直す。
- Windows の GPU での重さ。
