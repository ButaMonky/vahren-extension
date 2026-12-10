# TASK-121：演出のテキストの強化（AviUtl の「テキスト」）
- 元 Issue：#630（演出の土台）。作者の方針：まずギャルゲーに出てくる程度の演出。テキストはギャルゲーに欠かせない。
- 前提：TASK-117（どの物にも同じ基本の項目）の取り込み後に着手。会話の窓（#626）はこの後の作業で、このテキストを使う。
- 元：`prototypes-02-09`（TASK-120 の取り込み後）。決まりは今まで通り（#228 の流れ）。
- ファイルの場所：`scripts/`・`shaders/`・`data/`・`tests/` は `prototypes/09_strategy/` の中。`docs/` はリポジトリの直下。

## 今の作り（調べた結果）
- 字幕の帯（`kind: "caption"`）：`text`・`speaker`（切り替えのキー）、x・y、透明度、`line_width`（行の幅、0 で折り返し無し）、`color`・`outline_color`・`outline_size`、`reveal_speed`（1秒あたりの文字数、0 で一度に全部）。
- 描き方（`cutscene_canvas.gd` の `_draw_captions`・`_caption_layout`）：文字の大きさは `CAPTION_FONT_SIZE := 44` で固定、フォントは `SystemFont`（PC の文字）で固定。話し手の名前は文の上に小さく。中央そろえ。回転・縦書き・ルビは無い。
- 1文字ずつ出すのは `_caption_character_limit`（`cutscene_sample.gd`）。

## 1. データ：字幕の帯に足す項目（AviUtl のテキストの項目）
```json
{"id": "line1", "kind": "caption", "start": 0, "end": 6,
 "properties": {
   "text": "今日は{晴天|せいてん}だね。<w0.5>…<#ff6060>あれ？<#>",
   "font": "fonts/my_round.ttf", "size": 40, "letter_spacing": 0, "line_spacing": 0,
   "align": "top_left", "vertical": false, "bold": false, "italic": false,
   "decoration": "outline", "outline_size": 4, "outline_color": "#000000ff",
   "shadow_x": 0, "shadow_y": 0, "shadow_color": "#00000080",
   "ruby_size": 16, "reveal_speed": 20, "per_char": false, "char_delay": 0.05
 }}
```
| 項目 | AviUtl の呼び名 | 既定 | 範囲 | キー |
|---|---|---|---|---|
| `font` | フォント | `""`（今の SystemFont） | 素材ライブラリのフォントの相対パス（.ttf・.otf） | なし |
| `size` | サイズ | 44（今と同じ） | 4〜400 px | ○ |
| `letter_spacing` | 字間 | 0 | -100〜400 px | ○ |
| `line_spacing` | 行間 | 0 | -100〜400 px | ○ |
| `align` | 文字の配置（9か所＋今の中央） | `center_bottom_legacy`（今の見た目） | `top_left`・`top_center`・`top_right`・`middle_left`・`middle_center`・`middle_right`・`bottom_left`・`bottom_center`・`bottom_right`・`center_bottom_legacy` | なし |
| `vertical` | 縦書き | false | bool | なし |
| `bold`・`italic` | 太字・斜体 | false | bool | なし |
| `decoration` | 装飾 | `outline`（今の見た目） | `none`（標準文字）・`shadow`（影付き文字）・`outline`（縁取り文字） | なし |
| `shadow_x`・`shadow_y`・`shadow_color` | 影の位置・色 | 4・4・#00000080 | ±200 px | ○ |
| `ruby_size` | ルビのサイズ | 本文の 0.4 倍 | 4〜200 px | ○ |
| `per_char` | 文字毎に個別オブジェクト | false | bool | なし |
| `char_delay` | 1文字ごとの時間差 | 0.05 | 0〜10 秒 | ○ |
- 今ある `color`・`outline_color`・`outline_size`・`line_width`・`reveal_speed`・`speaker` はそのまま。基本の項目（TASK-117：回転・拡大率・縦横比・Z・軸回転など）もかかる。
- **古い演出の見た目は変えない**：新しい項目が無い演出は、`align: center_bottom_legacy`・`size` 44・`decoration: outline`・`SystemFont` として、今と同じ画素で描く。

## 2. 制御文字（文の中に書く）
| 書き方 | 意味 |
|---|---|
| `<#rrggbb>` … `<#>` | ここから色を変える。`<#>` で元の色へ |
| `<s数>` … `<s>` | ここから大きさを変える（px）。`<s>` で元へ |
| `<w秒>` | 1文字ずつ出すとき、ここで指定の秒だけ待つ（`reveal_speed` が 0 なら無視） |
| `<b>`…`</b>`、`<i>`…`</i>` | 太字・斜体 |
| `{漢字|かんじ}` | ルビ（漢字の上、縦書きなら右） |
| `<<`・`{{`・`}}` | 記号そのもの（`<`・`{`・`}`） |
- 解析は `cutscene_text.gd`（新規、計算だけ）：`static func parse(text: String) -> Array[Dictionary]`（1文字ずつ `{"char", "color", "size", "bold", "italic", "wait_after", "ruby_group"}`、ルビは `{"ruby": "かんじ", "first": 番号, "last": 番号}` の一覧も返す）。書き間違い（閉じない `{` など）はエラーにせず、そのまま文字として出し、エディターに注意を出す。
- 1文字ずつ出す（`reveal_speed`）は、制御文字を数えず、見える文字だけを数える。`<w秒>` の待ちを足す。ルビはその親の文字が出たときに一緒に出す。今の `_caption_character_limit` をこの決まりに直す（制御文字の無い文は今と同じ数になること）。

## 3. 文字毎に個別オブジェクト（1文字ずつ動かす）
- `per_char: true` のとき、1文字ずつを別の物として描く。各文字の位置は、ふつうに並べたときの位置。
- 帯の基本の項目のキー（位置・回転・拡大率・透明度・Z・軸回転）は、**各文字に、その文字の中心を基準として**かかる。文字 i は、キーを読む時刻を `i × char_delay` 秒だけ遅らせる（AviUtl の個別オブジェクト＋時間差の考え方、AE のテキストアニメーターの考え方）。
  - 例：透明度 0→1 と y +30→0 のキーを 0.3 秒で打ち、`char_delay` 0.05 → 1文字ずつ下から浮き上がって出る。
- ただし `x`・`y` のキーは「文字の並んだ位置からのずれ」として読む（個別のときだけ）。
- 見本の演出を3つ `data/` の見本に置く：「1文字ずつふわっと出る」「1文字ずつ跳ねる（移動方法：反復）」「1文字ずつ回って出る」。

## 4. フォント
- フォントは素材ライブラリ（エディターが決めた1か所、世界ごとのフォルダ）の `fonts/` に置いた .ttf・.otf を選ぶ。読み込みは `FontFile.load_dynamic_font`（実行中に読める）。見つからないときは SystemFont で描き、エディターに注意を出す。
- リポジトリにフォントは入れない（ユーザーの素材）。試験は Godot の既定のフォントか SystemFont で行う。
- 太字・斜体はフォントの形を太く・傾けて作る（`FontVariation` の embolden・transform）。

## 5. 描き方
- 文字は文字ごとの位置を計算してから描く（`TextLine`／`TextParagraph` で形を作り、`draw_string` で1文字ずつ。ルビは別の小さな文字で）。
- 縦書き：上から下へ、行は右から左へ。句読点・括弧・長音（ー）は縦書き用の形に（フォントの縦書きの形が無ければ回すか位置をずらす簡易な処理でよい。どの文字をどうしたかを報告書に）。英数字は1文字ずつ縦に並べる。
- 影付き：影の位置にずらして影の色で描いてから本文。縁取り：今の縁取りの描き方。
- 文字の配置（`align`）：物の位置（x・y）を、文の塊のどこに合わせるか。
- `line_width` を超えたら折り返す（今と同じ。日本語は1文字ごとに、英語は単語ごとに）。縦書きでは「行の高さ」として使う。
- 1フレームで形を作り直すのは、文・フォント・大きさ・字間・行間が変わったときだけ（今の `_caption_layouts` と同じ考え方で記憶しておく）。

## 6. 画面（`cutscene_editor.gd`）
- 字幕の設定欄を、AviUtl のテキストの設定ダイアログの並びにする：文（複数行の入力欄）／フォント（素材ライブラリから選ぶ・プレビュー付き）／サイズ・字間・行間／文字の配置（3×3 のボタン）・縦書き・太字・斜体／装飾・縁の色・影の位置と色／ルビのサイズ／表示速度／文字毎に個別オブジェクト・時間差。その下に基本の項目とフィルタ（TASK-117・118）。
- 文の入力欄の上に、制御文字を差し込むボタン：「色」（色を選んで `<#…>` を入れる）・「大きさ」・「待ち」・「ルビ」（選んだ字に `{字|}` を付けてカーソルを `|` の後へ）。
- 書き間違いの注意（閉じない括弧など）を入力欄の下に出す。
- 言葉の表（`terms.json`）に項目名を足す（AE 側：フォント・サイズ・トラッキング・行送り・段落の配置・縦書き・ルビ（なし）・テキストアニメーター・遅延など）。

## さわってよいファイル
- 新規：`scripts/strategy/cutscene_text.gd`（`.uid` も）
- `scripts/strategy/cutscene_sample.gd`（字幕の項目・検査・`_caption_character_limit`）
- `scripts/strategy/cutscene_canvas.gd`（`_draw_captions`・`_caption_layout` まわり）
- `scripts/strategy/cutscene_editor.gd`（6 章）
- `data/system/terms.json`（言葉を足すだけ）、見本の演出（3 章）
- 試験（新規）：`tests/check_cutscene_text_parse.gd`、`tests/cutscene_text_pixels.gd`、`tests/editor_cutscene_text.gd`
- `docs/editor-guide.md`（テキストと制御文字の表）
- 報告書 `docs/codex/reports/YYYY-MM-DD_issue-630-text.md`

さわらない：会話の窓（#626、後の作業）、イベントの「会話」の場面（`scenario_event_view.gd`）。

## 合格の試験
1. `check_cutscene_text_parse.gd`（計算）
   - 制御文字の解析：色・大きさ・太字・斜体の範囲、`<w0.5>` の待ちが前の文字に付く、ルビの範囲、記号のエスケープ。閉じない括弧はそのまま文字になり、注意が返る。
   - 1文字ずつの数：制御文字の無い文は今の `_caption_character_limit` と同じ数（0〜文の長さまでの時刻で）。`<w>` の待ちで止まる。ルビは親と一緒。
   - 文字毎に個別：文字 i のキーを読む時刻が `i × char_delay` 遅れる。
2. `cutscene_text_pixels.gd`（xvfb）
   - **今ある演出の見本すべて**（字幕を使う物）が作業の前と後で同じ画素。
   - 9つの配置で、文の塊の決まった角が物の位置に来る（±1px）。
   - 字間・行間・サイズで文字の位置が期待どおりに動く。縦書きで2行目が1行目の左。ルビが親の字の上（縦書きは右）。
   - 影付き・縁取り・色の変更・太字・斜体を書き出し、報告書に貼る。
   - 見本の3つの演出（1文字ずつ動く）を時刻ごとに書き出し、報告書に貼る。
3. `editor_cutscene_text.gd`
   - 設定欄の項目の変更・保存・読み込み・Undo。制御文字のボタンで正しい書き方が入る。書き間違いの注意が出る。
   - フォントが見つからないとき注意が出て、SystemFont で描かれる。
   - xvfb で設定欄の画像を書き出し、報告書に貼る。
4. 今ある演出・イベントの試験がすべて通ること（本数）。

## 確認できないこと（報告書に書く）
- 縦書きの記号の形が日本語の組版として自然か（作者が見て直す）。
- AviUtl の制御文字と書き方が違う所（このエンジン独自の書き方にしている）。
