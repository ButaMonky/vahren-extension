# CUTSCENE-TEXT-OBJECTS：台詞をテキストの物にする（AviUtl 式）
- 作者の決定（2026-12-11）：段（レイヤー）に物を置き、設定は右のパネル。台詞1つ＝テキスト1つ、窓は別の物。旧形式の読み込み互換は取らず、同梱データを道具で一度変換してから旧形式の読み込みを消す。
- TASK-122 の `message` 帯を置き換える。TASK-121（フォント・ルビ等）は後でこの `text` に足す。
- 元：`prototypes-02-09`。3段階は同じファイルを触るので、前の段階の取り込み後に着手。記録は #228。

## 今の作り
- 同梱データ：`caption` 帯 7 ファイル 18 本（キーは opacity だけ）、`message` 帯 0 本、stop の目印 0 個。会話場面 `dialogue` 13 ファイル 63 個（全部1行形式、演出ではない。未決2）。
- `message`（`cutscene_message.gd`）は窓＋`lines`、出し終わりで自動待ち。時計は `effective_stops` で目印と台詞の待ちをまとめる。

## 1. 新しい物
```json
{"id":"t1","kind":"text","layer":3,"start":0.5,"end":4.0,
 "speaker":"アリス","voice":"voice/a001.ogg","expressions":{"alice":"smile"},
 "properties":{"text":"おはよう。<w0.3>いい天気だね。<p>","x":190,"y":868,"align":"left",
  "line_width":1540,"color":"#ffffffff","outline_color":"#000000ff","outline_size":0,
  "reveal_speed":30,"name_dy":-80,"name_plate_color":"#203048f0","opacity":1}}
{"id":"w1","kind":"message_window","layer":2,"start":0,"end":30,
 "properties":{"x":160,"y":768,"width":1600,"height":240,"radius":12,
  "color":"#101828e8","border_color":"#c8d4e0ff","image":"","slice":24,"opacity":1}}
```
- text の物の設定（キーなし）：`speaker`（履歴・既読にも使う）、`voice`（始まりで鳴らし、終わり・飛ばしで止める）、`expressions`（出ている間、立ち絵の表情を替える）。
- キーを打てるのは x・y・opacity・色・縁取り・line_width。`text`・`reveal_speed` はキーなし。
- `align`：`center`（既定、今の字幕）／`left`（今の窓の文字）。`name_dy`：名前の縦の差（既定 -55）。`name_plate_color`（既定 透明）：left で透明でなければ名前の後ろに板（左上 (x, y+name_dy-33)、幅＝名前の幅+36、高さ 46）。
- 文字送りは物の始まりから。遊ぶ人の「文字の速さ」は reveal_speed>0 の全テキストにかかり、終わりに間に合わなければ今の `reveal_rate` と同じく速める。
- message_window は箱だけ（今の `_draw_message_window` の見た目）。キーは x・y・width・height・opacity。「窓を隠す」はテキストと窓を両方隠す。

| 今 | 新 |
|---|---|
| caption 帯 | text（center） |
| message の窓の設定 | message_window |
| lines の1行 | text 1つ（同じ段に時間順） |
| wait "click" | 本文の最後に `<p>` |
| 行だけの窓 style | 窓をその時間で分割し色を替える |
| markers の stop | そのまま（目印の段） |

## 2. クリック待ち
- 目印の段：今の `kind:"stop"`・`preview_wait` のまま。
- 制御文字 `<p>`：そこまで出したら止まり、クリックで続きを出す。最後の `<p>` は今の自動待ちと同じ時刻（`Message.stop_time` の規則）。`<w>` は止まらない間。`<` そのものは `<<`。
- 両方：どちらも効く。差 1/120 秒未満は1回だけ止め、名前と下見の待ちは**目印を優先**。
- 時計の印は `{"time","kind":"stop","text":物id,"index":何個目の<p>}`、`clock.message_wait` も `{"text","index"}`。
- 検査：文字の速さ 1.0 で `<p>` が物の終わり以降になる本文は誤り。

## 3. フレームと秒
- 保存は今の秒のまま（全部の帯・キー・目印・試験が秒で、変更が大きすぎる）。フレームで入れた値は `フレーム/60.0`、表示は `roundi(秒*60)`（割り切れなければ「約」）。
- 時間の欄（開始・終了・長さ・キーの時刻とずらし・目印・下見の待ち）は、今の目印の欄と同じく秒とフレームを並べ、片方で他方が追従。`<w30f>` も可。
- 新規 `cutscene_time_units.gd`：`to_frames(s: float) -> int`、`from_frames(f: int) -> float`、`parse(t: String) -> float`（"1.5"・"1.5秒"・"90f"、誤りは NAN）、`label(s: float) -> String`（"90f（1.50秒）"）。

## 4. 変換の道具
- `tools/convert_cutscene_text.py`（`python3 -I`、標準ライブラリだけ）。`--check`／`--write`。対象 `prototypes/09_strategy/data/**/*.json` の演出（入れ子も）。項目の順を保ち `indent=2, ensure_ascii=False`。2回目は変化なし。変換後も残す（作者の手元の作品用）。
- caption → text：kind を替え、`speaker` を物の設定へ、`align:"center"`。他は保つ。text・speaker・reveal_speed にキーがあれば書き換えず、ファイルと帯 id を出して失敗。
- message → 窓（段 L）＋各行の text（段 L+1、元の L+1 以下は1つ下げる）。start＝帯の start+at、end＝次の行の at（最後は帯の end）。x＝窓x+padding、y＝窓y+padding+40、line_width＝幅−2×padding、color＝text_color、縁 0、left、name_dy＝−(50+padding)、name_plate_color＝name_color。show_name false なら speaker 空。click なら最後に `<p>`。段の無い演出は先に `cutscene_layers.gd` の決まりで段を付ける。

## 5. 段階と合格の試験
**① テキスト・窓**（`claude/cutscene-text-objects-1`）：text・message_window の検査・描画・右パネル・追加。caption を消し同梱 18 本を変換。「会話を演出に複製」は text＋stop を作る。message はまだ残す。
- 新規 `tests/check_cutscene_text_objects.gd`（検査・キー不可・文字送り）、`tests/editor_cutscene_text_objects.gd`（追加・編集・元に戻す・保存して開き直し）、`tools/test_convert_cutscene_text.py`（規則ごと・2回目無変化・キー付きで失敗）。
- 画素：着手時に本線で同梱の各字幕を1コマ撮り、変換後と差 0 を報告書に。caption を使う既存試験は text に直して合格。

**② クリック待ち**（`-2`）：`<p>`・`<<`、時計、遊ぶ画面（`scenario_event_view.gd`：照合・既読・履歴・オート・スキップ）。道具に message の規則を足し、message 帯と `lines`・`parse_lines` を消す。一括入力は text を同じ段に並べ（`#nowait` は `<p>` なし）、窓が無ければ置く（既定 on）。
- 新規 `tests/check_cutscene_text_waits.gd`（`<p>` 途中・最後、目印と同時刻で1回、文字の速さ 0.5／2.0）、`tests/editor_cutscene_text_waits.gd`（クリックで続き・既読・履歴・オート・窓を隠す・入れ子 #1141）。`editor_cutscene_message.gd`・`editor_cutscene_line_style.gd` は text 版に。

**③ フレーム入力**（`-3`）：`cutscene_time_units.gd`、各欄、`<w30f>`。
- 新規 `tests/check_cutscene_time_units.gd`（90f↔1.5、"1.5秒"、"abc"→NAN、0.01秒→「約1f」）、`tests/editor_cutscene_time_units.gd`（フレーム 30 → 0.5 秒で保存・秒欄追従・元に戻す）。

**共通**：`check_cutscene_*`・`editor_cutscene_*`・`check_battle_cutscene*`・`check_battle_dialogue_pause` が全部合格。本数を報告。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_*.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_dialogue_shot.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_assets.gd
allow: prototypes/09_strategy/data/strategy/*.json
allow: prototypes/09_strategy/tests/**
allow: tools/convert_cutscene_text.py
allow: tools/test_convert_cutscene_text.py
allow: docs/codex/reports/**
deny: prototypes/09_strategy/tests/acceptance/**
deny: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
```
（data は道具の差分だけ。`scenario_event_view.gd` は②だけ。acceptance は未決5。）

## 6. 未決（作者に確認）
1. 種類の名前：A `text`（AviUtl と同じ、既存試験 49 本を直す）／B `caption` のまま画面だけ「テキスト」。**おすすめ A**：JSON を手で書く人に画面と名前が一致する。本書は A。
2. 会話場面 `dialogue`：A 残す／B 演出＋text に変換。**おすすめ A**：遊ぶ画面・既読・人材の顔が別の仕組みで変更が大きい。物にしたいときは「会話を演出に複製」。
3. 呼び名：今の目印の欄は「コマ」。**おすすめ「フレーム」に揃える**（作者と AviUtl の言葉）。
4. 制御文字：A `<p>`（吉里吉里・ティラノの [p] に近い）／B `<c>`。**おすすめ A**。
5. 受入試験 `tests/acceptance/editor_twenty_line_dialogue_*.gd`（#1110）は message 帯で作られている。②で、同じ20行・声・表情・合格条件のまま text 版へ書き直す許可が要る。**おすすめ 許可**（条件は下げない）。許可まで②は着手しない。
