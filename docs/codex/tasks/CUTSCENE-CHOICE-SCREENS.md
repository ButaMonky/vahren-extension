# CUTSCENE-CHOICE-SCREENS：演出の中の選択画面（帯 `choice`）
- 作者の決定（2026-12-11）：帯1つ＝選択画面1つ。帯の長さのあいだ出て、終わりで選ぶまで止まる（クリック待ちと同じ）。設定は右パネル。旧形式の互換なし。保存は秒。
- 前提：CUTSCENE-TEXT-OBJECTS ①③の後。B は同②の後（同じ `cutscene_clock.gd`・`scenario_event_view.gd`）。元 `prototypes-02-09`、記録 #228。
- 用語：**目印**＝時間軸の名前付きの点（`markers` の `label`）。**補間**＝変わり方（`linear` `in` `out` `inout` `step`）。**カーソル**＝今選ぼうとしている項目。

## 1. 帯の形
```json
{"id":"c1","kind":"choice","layer":4,"start":2.0,"end":2.5,
 "properties":{"x":0,"y":0,"opacity":1,"title":"どちらへ進む？","title_x":960,"title_y":300,
  "title_size":40,"font_size":32,"text_color":"#ffffffff","preset":"vertical_list",
  "default_index":0,"result_name":"route","preview_pick":0,"preview_wait":1.0,
  "detail":{"x":0,"y":0,"width":0,"height":0,"color":"#101828e8"}},
 "keys":{"opacity":[[2.0,0,"out"],[2.5,1,"linear"]]},
 "items":[{"id":"north","label":"北の砦へ","value":"north","goto":"北ルート","image":"",
  "plate":{"width":560,"height":56,"radius":8,"color":"#203048e0"},"text_dx":0,"text_dy":0,"description":"",
  "looks":{
   "normal":  {"x":960,"y":504,"scale":1.0,"rotation":0,"opacity":0.85,"color":"#ffffffff","easing":"out","duration":0.1},
   "hover":   {"x":960,"y":504,"scale":1.05,"rotation":0,"opacity":1,"color":"#fff2c0ff","easing":"out","duration":0.1},
   "selected":{"x":960,"y":504,"scale":1.12,"rotation":0,"opacity":1,"color":"#ffd285ff","easing":"out","duration":0.25}}}]}
```
- キーを打てるのは帯の `x`・`y`（全体のずらし）・`opacity` だけ（出てくる動き用）。
- 項目は1〜24個。`id` 重複なし（後で Lua が使う）、`value` 空でなく重複なし、`goto`＝行き先の目印の名前（空＝止まった所から続ける）、`image`＝PNG、`plate`＝後ろの板（幅0で無し）、`description`＝`detail.width>0` のとき説明の窓に出す文。
- 見た目3つ（ふつう／カーソル／選んだ）：位置・大きさ・角度・透明度・色（乗算）＋`easing`・`duration`（**その見た目へ変わる時**の補間と秒、0〜5）。座標は 1920×1080＋帯の x・y。絵と板は中心、文字は (x+text_dx, y+text_dy) に中央揃え。
- 検査：型と範囲（scale 0.1〜8、opacity 0〜1、色 `#rrggbbaa`）、goto は同じ演出の label 目印、index は範囲内、長さ 1/60 秒以上、choice 帯どうしは時間が重ならない。誤りは「帯「c1」の項目「north」：…」。

## 2. 止まり方と選んだ後
1. 止まる時刻＝`end − min(0.000001, 長さ×0.5)`（台詞の待ちと同じ決まり）。`effective_stops` に `{"time","kind":"stop","choice":帯id}`。目印と 1/120 秒未満なら1回だけ止め、選択が優先（画面のクリックでは解けない）。
2. 選べるのは止まっている間だけ。初めのカーソルは `default_index`。マウス・矢印キー（その向きの一番近い項目）で動き、クリック・Enter で決定。
3. 決定した項目は selected へ変わり、`selected.duration` のあいだ止まったまま（経過時間 e は進む）。その後、goto が空なら続き、あれば `Clock.jump(state, stops, 目印の時刻)`。
4. jump：t＝目印の時刻、次に止まるのは時刻 ≥ t の最初の印、そこから先の待ちは 0 に。e は戻さない（`State.shift` に差を足す）。後ろへ飛んで同じ画面に戻ってもよい。
5. 結果：`State.choices[result_name or 帯id] = value`。`to_dict`／`from_dict` に `shift`・`choices`。演出の終わりにイベントの `context.choice_results` へ写し、イベントの Lua に `choice_result(name)`（無ければ nil）。後の演出 Lua（TASK-125）も同じ名前で読む。
6. イベントの choice ノードは残す（地図の上の簡単なボタン）。演出の中の分岐は目印、演出の後は「Lua条件」で `choice_result("route")=="north"`。
7. 遊ぶ画面：オート・スキップ・既読スキップは必ず止まる。履歴に「選んだ：北の砦へ」。
8. 下見：止まったら選べる。触らなければ `preview_wait` 秒後に `preview_pick`（`preview_at` の待ちにも使う）。

## 3. 右パネルと時間軸
- 右パネル：見出し（文・位置・大きさ・色）／項目一覧（追加・削除・複製・上下）／項目の欄（文字・値・行き先〔目印の一覧から選ぶ〕・絵・板・説明）／見た目のタブ「ふつう・カーソル・選んだ」（基本の項目＋補間＋時間〔秒とフレーム〕。舞台でつかむと今のタブの x・y が動く）／既定のカーソル・結果の名前・説明の窓／プリセットと「この形に並べ直す」。
- 時間軸：帯に見出しの文、終わりに選択の印（クリック待ちの印と別の形）、行き先の目印へ細い線、無い目印は赤。

## 4. プリセット（見本の置き方）
選ぶと各項目の `looks`・`plate` と帯の見出し位置・`detail` を書き換える（元に戻せる）。数・文字・値・行き先・絵は変えない。n＝項目数、i＝0始まり、c＝(n−1)/2。特記なければ normal は opacity 0.85、hover は ×1.05・`#fff2c0ff`、selected は ×1.12・`#ffd285ff`、時間は 0.1／0.1／0.25 秒 `out`。

| 名前 | 画面 | normal の中心など |
|---|---|---|
| `vertical_list` | 縦のリスト | (960, 540+(i−c)×72)、板 560×56、見出し (960, 440−c×72) |
| `horizontal_row` | 横に並べる | (960+(i−c)×360, 640)、板 320×64、見出し (960,480) |
| `grid` | 格子 | 列 m=3（n≤9）か4、行数 r、j=i%m、k=i/m：(960+(j−(m−1)/2)×420, 560+(k−(r−1)/2)×140)、板 400×120 |
| `character_select` | キャラ選択 | 顔 (960+(i−c)×190, 300)、板 160×160、text_dy 100、説明の窓 (360,560,1200,360)、見出し (960,140)、hover は y−12 |
| `window_list` | 窓の中 | (420, 820+i×48)、板なし、左揃え、hover は x+16・拡大なし |
| `yes_no` | はい／いいえ | (760,640)・(1160,640)、板 280×64。2個に満たなければ「はい」「いいえ」を作る（唯一の例外） |
| `cards` | カード | (960+(i−c)×320, 560)、板 280×400、hover は y−30・×1.08、selected ×1.2 |
| `ring` | 円形 | 中心 (960,540)、半径 300、角度 −90°+i×360°/n、板 200×56 |

`preset` は最後に選んだ名前を残すだけ。

## 5. 段階と合格の試験
**A 種類・検査・描画**（`claude/cutscene-choice-1`）：KINDS・CHANNELS 等へ追加、検査、normal で描く、右パネル（見出し・項目・行き先・絵・板）、元に戻す・保存。
- `tests/check_cutscene_choice.gd`（正しい例が通る／目印が無い・value 重複・0個と25個・重なり・補間名の誤りで失敗）、`tests/editor_cutscene_choice.gd`（追加→項目→行き先→保存して開き直して同じ→元に戻す）。見本1コマの画像を報告書へ。

**B 止まって選ぶ**（`-2`）：止まる印・決定・jump・結果・`choice_result`・遊ぶ画面・下見。
- `tests/check_cutscene_choice_flow.gd`（止まる時刻、目印と同時刻で1回、goto 空で続く、前後へ飛ぶ、e が減らない、to_dict→from_dict、Lua で読める）、`tests/editor_cutscene_choice_play.gd`（クリックで解けない、矢印＋Enter、オート・スキップが止まる、履歴、preview_pick）。

**C 3つの見た目**（`-3`）：hover・selected への変化、途中で戻るとその時点の値から、タブ、舞台でつかむ。
- `tests/check_cutscene_choice_looks.gd`（0.05 秒後が補間どおり、duration 0 で即、途中で外して連続、飛ぶ時刻＝止まった時刻＋selected.duration）。

**D プリセット**（`-4`）：8種、並べ直し。
- `tests/check_cutscene_choice_presets.gd`（n=1・2・5・12 で4章の式どおり、文字・値・行き先が不変）、`tests/editor_cutscene_choice_presets.gd`（選ぶ→1つ動かす→元に戻す2回で元の配置）。

**共通**：`check_cutscene_*`・`editor_cutscene_*`・`check_scenario_event`・`check_battle_cutscene*` 全合格、本数を報告。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_choice*.gd*
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_guide.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_clock.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/data/system/terms.json
allow: prototypes/09_strategy/tests/check_cutscene_choice*.gd*
allow: prototypes/09_strategy/tests/editor_cutscene_choice*.gd*
allow: docs/codex/reports/**
deny: prototypes/09_strategy/scripts/strategy/cutscene_message.gd
deny: prototypes/09_strategy/scripts/strategy/scenario_event_editor.gd
deny: prototypes/09_strategy/tests/acceptance/**
```
（`*.gd*` は `.uid` も含む。clock・scenario_event 系は B だけ、presets は D だけ。同じファイルを触るので段階は順に。）

## 6. 未決（作者に確認）
1. TASK-125（Flash 式ボタン）：A 本書を「選択肢・飛ぶ・結果」の土台にし、TASK-125 は後で書き直す／B 別々。**おすすめ A**（飛ぶ仕組みが二重にならない）。
2. 結果：A 新しい `choice_result(name)`、今の `choice_value()` は変えない／B `choice_value()` も上書き。**おすすめ A**（イベントの選択の値が消えない）。
3. 演出の後の分岐：A 「Lua条件」ノード／B 演出ノードに結果ごとの次の場面（イベントエディターを触る別作業）。**おすすめ A で始め B は TASK-125**。
4. 選べる時：A 止まってから／B 出た時から。**おすすめ A**（出てくる途中の誤操作を防ぐ）。
5. 項目の上限 24（4×6）。**おすすめ 24**。
6. 種類の名前：A `choice`／B `choice_screen`。**おすすめ A**（帯とノードは置き場所が別）。
