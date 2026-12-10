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
- **フィルタは Claude が作った部品 `scripts/strategy/cutscene_filters.gd` を使う（2026-12-05 に変更）。シェーダーを新しく作らない。** 部品は #895・#898・#901・#868・#905・#795（PR #896〜#908）で作成済み。
  - フィルタのある物は、その物だけを子画面（今の `composition` と同じ考え方）に描き、その絵を `Filters.setup(絵, filters)` に渡す。毎コマ `update(帯の中の時刻)` を呼び、`output`（仕上がりの絵）を、`padding`（外へ広がる余白）だけずらして描く。
  - `filters` の中身（type と項目名・既定値・範囲）は `cutscene_filters.gd` の `TYPES`・`RANGES`・`TYPE_RANGES`・`CHOICES` を正とする。検査は `Filters.validate(filters)` を呼ぶ（16 個まで・知らない種類・範囲外・選択肢・入れ子の中も調べる）。
  - フィルタの組み立て直し（`setup`）は filters の並び・種類・有効が変わった時だけ。値やキーが変わっただけなら `update` だけでよい。
- 同時に見えるフィルタつきの物は 32 個まで（超えたら検査でエラー）。
- `enabled: false` のフィルタはかけない（保存は残る）。

## 4. フィルタの種類（`cutscene_filters.gd` にあるもの）
- 第1段（最初に画面へ出す）：ぼかし `blur`・色調補正 `color_correct`・単色化 `monochrome`・グロー `glow`・縁取り `border`（重ねると多重の縁取り）・シャドー `shadow`・クリッピング `clip`。
- ほかに部品にあるもの（画面の「＋」の一覧には全部出してよい。まとまりで分ける）：
  - 抜き・切り替え：クロマキー `chroma_key`・カラーキー `color_key`・ワイプ `wipe`・モザイク `mosaic`・振動 `vibrate`・色ずれ `rgb_shift`・反転 `invert`・シャープ `sharpen`
  - ゆがみ：タービュレント `turbulent_displace`・波形ワープ `wave_warp`・極座標 `polar`・方向ブラー `directional_blur`・放射ブラー `radial_blur`・衝撃波 `shockwave`・ディスプレイスメントマップ `displacement_map`
  - 色：レベル補正 `levels`・ルミナンスキー `luma_key`・着色 `colorize`
  - 生成：塗り `fill`・リニアワイプ `linear_wipe`・フラクタルノイズ `noise`・図形 `shape`・模様 `pattern`・ざらざらの陰影 `grain_shade`・放射の筋 `radial_streaks`・光芒 `light_rays`・レンズフレア `lens_flare`
  - 合わせ方：マット `matte`（中に別の filters を持つ。設定欄では入れ子の一覧として出す）
- `fade`（フェード）だけは部品に無い。帯の始まりと終わりで透明度を変える描き方で作る（キーなし）。
- 言葉の表（`terms.json`）に、フィルタ名と項目名の AviUtl／AE の呼び名を足す。名前の対応は各段の報告書（docs/codex/reports/2026-12-05_issue-895・898・901・868・905・795）の表を使う。

## 5. 画面（`cutscene_editor.gd`）
- 帯の設定の欄の右上に「＋」ボタン（AviUtl の設定ダイアログの右上の「+」と同じ場所・役目）。押すとフィルタの一覧が出て、選ぶと一番下に足す。
- 足したフィルタは、基本の項目の下に、1つずつ折りたためるまとまりとして並ぶ。まとまりの見出しに：有効のチェック・名前・▲（上へ）・▼（下へ）・×（削除）。右クリックのメニューにも「上へ移動」「下へ移動」「削除」「コピー」「貼り付け」。
- 各項目の行は基本の項目と同じ作り（値・スライダー・中間点の◆・移動方法）。
- 「物を追加」の一覧に「図形」「フレームバッファ」を足す。
- すべて Undo に入る。

## さわってよいファイル
- `scripts/strategy/cutscene_sample.gd`（`shape`・`framebuffer`・`filters` のデータと検査）
- `scripts/strategy/cutscene_canvas.gd`（図形・フレームバッファ・フィルタの描き方）
- `scripts/strategy/cutscene_filters.gd` と `shaders/cutscene_filter_*.gdshader` は**さわらない**（Claude の担当。足りない所は報告書に書けば Claude が直す）。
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
   - 演出の帯にフィルタを積んだ時に、部品の結果と同じ絵が出ること（帯の位置・余白のずれが無い）。色調補正の明るさ 50 で中心の画素がほぼ半分、ぼかしの範囲 20 で縁がなだらか、クリッピングで切った所が透明、フェードの真ん中で透明度 0.5。
   - 部品そのものの試験（tests/cutscene_filters*.gd）は Claude 側にあるので、ここでは繋ぎ込みを確かめる。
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
