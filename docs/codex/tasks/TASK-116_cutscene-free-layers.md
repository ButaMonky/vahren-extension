# TASK-116：演出の重ね順を自由に（AviUtl 式）と、1段1帯の時間軸の画面
- 元 Issue：#623（重ね順を自由に）・#627（画面は AviUtl・AE 方式、1段に帯1本）。土台 #630 の第3段階。
- 前提：TASK-114・115（PR #635）とは別のファイルの部分が多いが、`cutscene_editor.gd` を共に触るので、**TASK-115 の取り込み後に着手**する。
- 元：`prototypes-02-09`（TASK-115 の取り込み後）。決まりは今まで通り（#228 の流れ）。

- ファイルの場所：`scripts/`・`shaders/`・`data/`・`tests/` は `prototypes/09_strategy/` の中。`docs/` はリポジトリの直下。
## 作者と決めたこと（2026-12-04）
- 重ね順は AviUtl 式：全部の帯（段）を自由に並べ替えられる。
- 1つの段に帯は1本（AE 式）。画面の言葉は AviUtl（TASK-115 の言葉の表）。
- 作者は AviUtl を使っているので、**段の上下と手前・奥の関係は AviUtl と同じ**：上の段（レイヤー1）が奥、下の段ほど手前に描く。

## 今の作り（調べた結果）
- 時間軸（`cutscene_editor.gd` の `Timeline`）はもう「1行＝1帯」（`_draw_bands`）。項目のキーは別の表示（`workbench._display == 1` の `_draw_channels`）に切り替えて見る。
- 保存の形 `shot.tracks` は1本の配列。だが描く順は配列の順ではなく、`cutscene_canvas.gd` が種類ごとに固定の順で描いている：
  背景 → 立ち絵・コマ送り（`portrait`・`frame_clip`）→ シーン（`composition`）→ パーティクル → 色の効果（`effect`）→ ゆがみ（`region_distortion`）→ 白黒（`region_grayscale`）→ 発光（`region_glow`）→ 字幕（`caption`）。
  カメラ・画面の揺れ・音（`camera`・`camera_shake`・`audio`）は絵を描かない。
- 表示・音・単独（`_preview_hidden`・`_preview_muted`・`_preview_solo`）は下見の中だけの状態としてもうある。

## 1. データ
```json
{"duration": 8.0, "layer_order": "free",
 "tracks": [
   {"id": "bg",    "kind": "background", "start": 0, "end": 8, "source": "..."},
   {"id": "fx1",   "kind": "region_grayscale", "start": 0, "end": 8},
   {"id": "hero",  "kind": "portrait", "start": 0, "end": 8, "locked": true},
   {"id": "line1", "kind": "caption", "start": 0, "end": 4},
   {"id": "glint", "kind": "particle", "start": 1, "end": 3}
 ]}
```
- `layer_order: "free"`：配列の順＝描く順（0 番目が一番奥＝時間軸の一番上の段）。この例では白黒は背景だけにかかり、立ち絵・字幕・パーティクルは色のまま（2-3 を参照）。
- **古い演出**（`layer_order` が無い）：読み込むときに、上の「今の固定の順」の種類の順位で**安定な並べ替え**（同じ種類どうしは今の配列の順のまま）をして、`layer_order: "free"` を付ける。絵は前と1画素も変わらないこと。並べ替えは読み込み時の1回だけで、保存すると新しい形で残る。
  - 関数：`cutscene_sample.gd` に `static func upgrade_layer_order(shot: Dictionary) -> Dictionary`（複製を返す。`layer_order` があればそのまま）と `const LEGACY_KIND_RANK := {...}`。入れ子のシーンの中の演出（`composition` が指す演出）も同じに変換する。
  - 呼ぶ場所：エディターで開くとき、遊ぶ側（`scenario_event_view.gd` の `Composition.resolve` の後）、`cutscene_canvas.gd` の `present`（どこから来ても変換済みになるよう、ここで必ず通す）。
- `locked: bool`（無ければ false）：エディターでその帯を選べず、動かせない（AviUtl のレイヤーのロック）。遊ぶ側では無視。

## 2. 描く順（`cutscene_canvas.gd`）
### 2-1. 作り
- `Cuts.sample` の結果に `order: Array[Dictionary]` を足す：絵を描く帯の、配列の順の一覧。各項目は `{"kind": 種類, "slot": 種類ごとの配列（backgrounds・portraits など）の中の番号, "id": 帯の id}`。種類ごとの配列は今のまま残す（ほかの処理を壊さない）。
- 画面は「段ごとの描き役（Control）を `order` の順に子として並べる」形に変える。
  - 背景・立ち絵（マスクなし）・色の効果・字幕：段ごとの Control の `draw` で今の描き方の関数を呼ぶ（`_draw_portrait`・字幕の描き方などはそのまま使う）。
  - マスクありの立ち絵・シーン・パーティクル：今の出力（`TextureRect`）を、その段の位置に置く（`_order_layer` を `order` の番号で呼ぶ）。
  - 同じ種類が続く所をまとめて1つの Control で描いてよい（描く命令の数を減らすため。今の `_uses_portrait_outputs` の工夫と同じ考え方）。順番が保たれることだけが条件。
### 2-2. 加算合成のパーティクル
- 今の「通常の帯の続く部分をまとめ、加算の帯だけ直前の画面と重ねる」仕組みは、`order` の中で連続する所だけに適用する。
### 2-3. 範囲の効果（ゆがみ・白黒）は「その段より上の段（奥）だけにかかる」
- ゆがみ・白黒は今 `BackBufferCopy` で「それまでに描いた絵」を読んでいるので、その段の位置に `BackBufferCopy`＋効果の `ColorRect` を置けば、それより奥の段にだけかかる。
- **発光（`region_glow`）だけはこの作業では今まで通り**（全体を描き直して光らせる今の仕組みのまま。字幕の下・ほかの全部の上）。順番どおりにするのは「フィルタオブジェクト」の作業で行う。報告書と画面の tooltip に「発光の帯は、今は段の位置に関係なく字幕以外の全部にかかります」と書く。
- 古い演出は、効果が字幕以外の全部の上（固定の順）に並ぶので、見た目は前と同じになる。
### 2-4. 性能
- 今ある `tests/bench_cutscene_surface_reuse.gd` の結果が大きく悪くならないこと（報告書に前と後の数字）。

## 3. 時間軸の画面（`cutscene_editor.gd` の `Timeline`）
画面の左の幅 `LABELS` を 160 → 240 に広げ、各段の左に次を並べる（左から）：
1. **▶／▼**（開く・閉じる）：開くと、その段のすぐ下に、その帯の全項目が1行ずつ並ぶ（今の `_draw_channels` の行を、その段の下に差し込む形）。複数の段を同時に開ける。項目の行の中間点（キー）は **◆**（ひし形）で描く。選んだ項目の行は明るく。行の名前は今の `_property_title`。
2. **目（表示）**：押すと下見で隠す（今の `_preview_hidden`）。
3. **スピーカー（音）**：音のある帯だけ（今の `_preview_muted`）。
4. **鍵（ロック）**：`locked` を切り替える（Undo に入る、保存される）。ロック中は帯が斜線模様になり、帯・中間点をつかめない。
5. **単独**：今の `_preview_solo`。
6. 段の番号と名前（今の `"%02d  %s"`）。名前をダブルクリックで名前の変更（帯に `name` を保存。無ければ今の表示名）。

アイコンは自作の 16×16 のドット絵（`iso-pixel-art` の決まり。アンチエイリアスなし）か、文字（▶ 👁 ではなく「表」「音」「鍵」「単」）でよい。tooltip は言葉の表から（AviUtl の呼び名：「レイヤーの表示」「レイヤーのロック」など。`terms.json` に足す）。

### 3-1. 段の並べ替え
- 段の名前の所をつかんで上下にドラッグ → 配列の順を入れ替える（＝描く順が変わる）。ドラッグ中は入る位置に横線。Undo に入る。
- 右クリックのメニュー（今あれば足す、無ければ作る）：「1つ上へ」「1つ下へ」「一番上（奥）へ」「一番下（手前）へ」「段を挿入」「段を削除」。キーボード：Ctrl+↑／Ctrl+↓（1つ上・下へ）。
- 複数の段を選んでいるとき（今の `_band_selection`）は、まとめて動かす（順番は保つ）。
- 並べ替えても、帯の id・キー・選んでいる帯は変わらない。
### 3-2. 今の「項目の表示」の切り替え（`_display == 1`）
- ▶ で開く方式に置き換えるので、切り替えのボタンは消してよい。ただし今の試験が使っている関数（`_current_channels` など）は残す。キーの編集（中間点の追加・移動・範囲選択）が開いた行の中でも今と同じに使えること。

## 4. 言葉の表に足す（`data/system/terms.json`）
```json
"layer":          {"aviutl": "レイヤー",       "ae": "レイヤー"},
"layer.show":     {"aviutl": "レイヤーの表示", "ae": "ビデオ（目）"},
"layer.audio":    {"aviutl": "音声の再生",     "ae": "オーディオ"},
"layer.lock":     {"aviutl": "レイヤーのロック", "ae": "ロック"},
"layer.solo":     {"aviutl": "単独で表示",     "ae": "ソロ"},
"layer.expand":   {"aviutl": "設定項目を開く", "ae": "プロパティを展開"},
"layer.to_back":  {"aviutl": "一番上のレイヤーへ（奥）", "ae": "最背面へ"},
"layer.to_front": {"aviutl": "一番下のレイヤーへ（手前）", "ae": "最前面へ"}
```
- 注意を tooltip に：After Effects では上の段が手前だが、このエディターは AviUtl と同じで**下の段が手前**。AE の呼び名にしても上下は逆にしない。

## さわってよいファイル
- `scripts/strategy/cutscene_sample.gd`（`order` を足す、`upgrade_layer_order`、`locked`・`name` の検査）
- `scripts/strategy/cutscene_canvas.gd`（2 章）
- `scripts/strategy/cutscene_editor.gd`（3 章）
- `scripts/strategy/scenario_event_view.gd`（変換を呼ぶだけ）
- `data/system/terms.json`（4 章の言葉を足すだけ）
- 試験（新規）：`tests/check_cutscene_layer_order.gd`、`tests/editor_cutscene_layer_rows.gd`、`tests/cutscene_layer_order_pixels.gd`
- `docs/editor-guide.md`（段の並べ替え・▶・鍵の説明）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-623-free-layers.md`

さわらない：`cutscene_composition.gd`（入れ子の解決の仕組み）、発光の描き方（2-3）、`keyframes.gd`。

## 合格の試験
1. `check_cutscene_layer_order.gd`（計算）
   - `upgrade_layer_order`：種類がばらばらの古い演出を、固定の順に安定に並べ替え、同じ種類どうしの順は保つ。`layer_order` 付きはそのまま。入れ子の中も変換。
   - `Cuts.sample` の `order` が配列の順で、絵を描かない帯（camera・camera_shake・audio）を含まない。`slot` が種類ごとの配列の正しい番号を指す。
   - `locked`・`name` の検査（型違いはエラー）。
2. `cutscene_layer_order_pixels.gd`（画面、xvfb）
   - **今ある演出の見本すべて**を、この作業の前の描き方と後の描き方で 0.5 秒ごとに描き、画素が同じ（古い演出は変換されて同じ見た目）。前の画像は作業の最初に書き出しておく。
   - 立ち絵 A・B を入れ替えると、重なった所の色が入れ替わる。
   - 白黒の段を背景のすぐ下に置くと、背景だけ白黒で立ち絵は色のまま。一番下に置くと全部白黒（字幕も）。
   - マスクありの立ち絵・シーン・加算のパーティクルも、段の順に従う。
3. `editor_cutscene_layer_rows.gd`（エディター）
   - ▶ で開くと項目の行が段の下に並び、◆ が描かれ、行の中で中間点を選べる・動かせる。2つの段を同時に開ける。
   - 段のドラッグ・メニュー・Ctrl+↑↓ で並べ替え、配列の順が変わり、Undo で戻る。複数選択でまとめて動く。
   - 鍵をかけると帯・中間点をつかめない。保存・読み込みで残る。
   - 表示・音・単独のボタンが今の下見の状態と同じに働く。
   - xvfb で時間軸の画像（閉じた状態・2段開いた状態・鍵の段）を書き出し、報告書に貼る。
4. 今ある演出・イベントの試験がすべて通ること（本数を報告書に）。`bench_cutscene_surface_reuse.gd` の前と後。

## 確認できないこと（報告書に書く）
- Windows での段のドラッグの操作感。
