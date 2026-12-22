# #2673 段階5：スクリプトの頭書き（--track@ など）を右パネルの欄にする／obj.setanchor

親 Issue：#2673（AviUtl2 のスクリプト関数を全部そろえる）。作者決定（2026-12-20）：AviUtl2 のスクリプトの中身を貼れば大体動く形にする（頭書きも同じ）。完全一致は求めない（「おおよそ同じ機能があればよい」）。作者決定：設定は演出エディターの右パネルに置く。
前提：段階4（`ISSUE-2673-stage4-effect.md`、4a〜4e）が本線に入っていること。土台は段階1の頭書きの既定値（`ISSUE-2673-stage1-script-read-calc.md` 4章）。

AviUtl2 本体・説明書の文章やコードはリポジトリに入れない。以下は説明書（lua.txt の「設定項目」と obj.setanchor の所）を読んで、こちらの言葉で書いた仕様。説明書に書かれていない所を近い形で決めた所は「推測」と書く。

この仕様書は段階5の全体の設計と、1つずつ PR にする小段（5a〜5f）を書く。担当・作業ブランチ・PR は小段ごとに #228 に記録する。
**9章の判断（作者に決めてほしいこと、10 個）の答えが出るまで、5a に取りかからない。** 以下の本文は、9章がすべておすすめ（A）になった場合の書き方。違う答えになったら、architect がこの仕様書を直してから渡す。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage5-header-anchor.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_header.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_header.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_settings_rows.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_settings_rows.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_anchor_guide.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_anchor_guide.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_filter_options.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_context.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/cutscene_script_s5_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s5_*.gd.uid
deny: prototypes/09_strategy/scripts/strategy/cutscene_filter_fields.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_filter_objects.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_attached_effects.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_guide.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_geometry.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_motion_effects.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_script_render.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_script_assets.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_api.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_draw.gd
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s4_*.gd
```

上の scope は段階5全体の合計。各小段の PR では、その小段の「触るファイル」にあるものだけを変える（独立レビューで確かめる）。
`cutscene_editor.gd` は大きく、ほかの作業とぶつかりやすいので、触るのは 5f だけで、足すのは「重ねの部品を作る・出し入れする・変更を受けて履歴に積む」分だけ。着手前に #228 で、同じファイルの作業が無いことを確かめる。

---

## 1. 段階5の範囲

| できるようにすること | 小段 |
|---|---|
| 頭書きを読み、設定項目の一覧にする（画面なし） | 5a |
| 右パネルで変えた値を作品に保存し、スクリプトへ渡す | 5b |
| 右パネルにつまみ・チェック・選択・色の欄を出す | 5c |
| ファイル・フォルダ・書体・図形・文字・値・色の一覧・まとまり・非表示条件 | 5d |
| obj.setanchor（値の受け渡しと点の記録。画面なし） | 5e |
| 下見の画面に点を出し、ドラッグで動かして保存する | 5f |

段階5でやらないこと：つまみを時間で動かすこと（9章の判断2）、移動方法（直線移動など）と `obj.getoption("track_mode")`（今どおり 0）、トラックバー移動スクリプト（tra2）の `--param`・`--twopoint`・`--speed`・`--timecontrol`、`--data@`（汎用データ領域）、`--checksection@` の区間ごとの値（ふつうのチェックとして扱う）、pixelshader・computeshader・require・getaudio（段階6）、`--filter`（別 Issue）、`--label`・`--hidemenu`（追加メニューの話で、こちらには無い）。

---

## 2. 用語

- **頭書き**：スクリプトの先頭の `--` で始まる行のうち、設定項目を作る行（`--track@` など）。
- **設定項目**：頭書き1つ分。右パネルでは1行（つまみ・チェック・欄など）になる。
- **保存した値**：右パネルやアンカーで作者が変えた値。作品の `script_values`（3.3）に入る。
- **既定値**：頭書きに書いてある値。保存した値が無い項目はこれを使う。
- **アンカー**：下見の画面に出る、ドラッグで動かせる点。
- **単独の効果帯**：タイムラインに単独で置いたフィルタ効果の帯（下の段の物に掛かる）。帯に付けた効果（`attached_effects`）とは別。

---

## 3. 作り方の設計

### 3.1 部品の分け方

| 部品 | 役目 |
|---|---|
| `cutscene_script_header.gd`（新規、static だけ、画面の部品を preload しない） | 文を読んで設定項目の一覧にする。保存の入れ物から選んでいる区切りの値を取り出し、型と範囲を確かめて、Lua に渡す `vars`・`track_vars`・`old` を作る |
| `cutscene_script_settings_rows.gd`（新規） | 右パネルの欄を作る。値を変えたら `script_values` に書いて履歴に積む。`cutscene_filter_options.gd` は preload しない（循環を避ける。色の欄は `cutscene_color_row.gd` と `board._color_panel` を直接使う） |
| `cutscene_script_anchor_guide.gd`（新規） | 下見に重ねる点と線。ドラッグを受ける |
| `cutscene_script_control.gd` | 頭書きの読みを新しい部品へ移す（`parse_header`・`read_literal` は今の呼び方のまま残し、中で新しい部品を使ってもよい）。`setanchor` を作る |

### 3.2 頭書きの読み方

**読む範囲**：文の先頭から、`--` で始まらない最初の行の手前まで（今と同じ）。空の行は飛ばす。今との違いは、`--[[ … ]]` の複数行の注釈（pixelshader など）を丸ごと飛ばして先を読むこと。

**複数登録の文**（9章の判断5・10）：空でも注釈でもない最初の行が `@名前`（名前は空でない）のとき、`@名前` の行で文を区切る。選んでいる区切りだけを Lua で動かし、頭書きもその区切りから読む。選んだ名前は `script_values["@"]` に保存する（無い・見つからないときは最初の区切り）。同じ名前の区切りが2つ以上あるときは、最初のものだけを選べる。値は区切りごとに分けて持つ（3.3）。

**各種類**：項目名は、`::` があれば最後の `::` より後ろを画面に出す。保存の鍵は変数名（項目名を書き換えても値は残る）。

| 書き方 | 右パネルの部品 | Lua の変数の型・既定値 |
|---|---|---|
| `--track@名:項目名,最小,最大,既定,単位,ゼロ名,倍率` | つまみ（今の数の行と同じ部品） | 数。`getvalue("track.名")` も同じ値。単位を省くと 1（最小・最大・既定に小数があれば、その桁。推測）。ゼロ名は、値が 0 の時の説明（ツールチップ）に出す。倍率は読み飛ばす |
| `--trackgroup@a,b,c:項目名` | 何も足さない（つまみは別々に並ぶ） | なし |
| `--check@名:項目名,既定`、`--checksection@名:…` | チェック | 既定が 0/1 なら数、true/false なら真偽 |
| `--color@名:項目名,既定,オプション` | 色の欄（今の色の行）。`alpha` は不透明度も選べる。`undefined` または既定が `nil` なら「未指定」のチェックを横に足す | 数（0xRRGGBB。alpha は 0xAARRGGBB。並びは推測）。未指定は nil |
| `--colorlist@名:項目名,既定,最大数,オプション` | 色の欄を縦に並べる。項目名は `\|` 区切りで色ごとに付く（i 番目の色は i 番目の名前、足りなければ最後の名前）。既定も `\|` 区切り。色の数は既定の個数（1〜最大数、上限 16）で、「色を足す・減らす」ボタンを出す（足した色は直前の色の写し）。`fixed` なら**最大数の個数で固定**し、ボタンは出さない（既定が足りない分は最後の色。推測）。`undefined` なら色ごとに「未指定」のチェックを足す。`alpha` は不透明度も選べる。`position` は読み飛ばす | `{ {col=…, pos=…}, … }`。未指定の色は `col` が nil（要素と `pos` は残るので、`#名` は色の数のまま）。`pos` は 0〜1 を等間隔（1色なら 0。推測。位置の編集は作らない） |
| `--file@名:項目名` | ファイル選択（9章の判断4） | 文字（未選択は ""） |
| `--folder@名:項目名` | フォルダ選択（同上） | 文字 |
| `--font@名:項目名,既定` | OS の書体名の選択欄 | 文字 |
| `--figure@名:項目名,既定` | 図形の選択欄（`obj.load("figure",…)` で描ける名前） | 文字 |
| `--select@名:項目名=既定,表示=値,…` | 選択欄 | 値（数か文字）。`=既定` を省くと最初の選択肢の値 |
| `--text@名:項目名,既定` | 複数行の入力欄 | 文字。`\n` は改行。`"…"` で囲むと `\n` `\t` `\"` `\\` を読み替える |
| `--string@名:項目名,既定` | 1行の入力欄 | 同上 |
| `--value@名:項目名,既定` | 1行の入力欄（Lua の値の書き方） | 数・文字・表。`read_literal` で読む（load で実行しない）。読めない入力は保存せず、欄を元に戻して短い注意を出す |
| `--group:名,開くか`／`--group`／`--group@名:…` | 開閉できる小見出し（開閉は保存しない）。隠れたときの扱いは下の「まとまりと非表示」 | なし |
| `--separator:名`／`--separator@名:…` | 区切りの線と名前 | なし |
| `--hide@名:条件` | 条件を満たすと、その名前の行（項目・まとまり・区切り線）を隠す。条件なしは常に隠す。詳しくは下の「まとまりと非表示」 | なし |
| `--information:文` | 欄の先頭に小さな文字で出す | なし |
| `--label:`・`--hidemenu`・`--require:`・`--script:`・`--filter`・`--data@`・`--pixelshader@`・`--computeshader@` | 読み飛ばす | なし |

**旧形式**（9章の判断6）：

| 書き方 | 右パネル | Lua |
|---|---|---|
| `--track0:項目名,最小,最大,既定,単位`〜`--track3:` | つまみ | `obj.track0`〜`obj.track3`（`getvalue(0)`〜`(3)` も） |
| `--check0:項目名,既定` | チェック | `obj.check0`（真偽） |
| `--color:既定` | 色の欄（項目名「色」） | 変数 `color`（推測） |
| `--file:` | ファイル選択（項目名「ファイル」） | 変数 `file`（推測） |
| `--dialog:名/chk,local 変数=既定;…` | 1組ごとに1行。`/chk`→チェック、`/col`→色、`/fig`→図形、`/font`→書体、その他は値の欄（推測） | 変数。`local ` は取り除いて変数名を読む（今は `local` 付きが抜け落ちるので直す） |
| `--param:変数=値;…` | 欄は作らない | 変数に既定値だけ入れる（推測） |

**まとまりと非表示**：
- `--group:名` から、次の `--group`（名前の有無を問わない）までが1つのまとまり。
- `--group@名:…` が非表示になったときは、**その場所にまとまりの終わりがあるのと同じ扱い**にする。見出しは出さず、後ろの項目は消さない。後ろの項目は、次の `--group:` までまとまりの外に普通に並ぶ（閉じた状態も引き継がない）。前のまとまりはそこで終わる。
- 条件は `左辺 比べ方 数`。比べ方は `==` `~=` `>` `<`。左辺は、チェック（0/1。真偽は 0/1 にする）・選択（値）・ファイル／フォルダ（選んだら 1、未選択は 0）の変数か、`filter`（0）・`input`（1）・`output`（1）（この3つの値は推測）。今の欄の値（保存した値か既定値）で比べる。
- 同じ名前の `--hide@` が複数行あるときは、**どれか1つでも満たせば隠す**（推測）。
- 左辺が見つからない・条件が読めない行は、その行だけ無視する（隠さない）。
- 隠れた項目の変数も、値（保存した値か既定値）は Lua に渡す。

知らない形の行は読み飛ばし、誤りにしない。項目は 128 個まで。

### 3.3 値の保存の形（9章の判断1）

スクリプト制御の効果の項目（帯に付けた効果なら `attached_effects[i]`、単独の効果帯なら帯そのもの）に、**あってもなくてもよい鍵** `script_values` を足す。版は上げない。`filter_options`・`properties`・`cutscene_filter_fields.gd` は変えない。

```json
{
  "kind": "effect_band",
  "enabled": true,
  "filter_name": "スクリプト制御",
  "filter_options": {"スクリプト": "--track@vx:速度,-10,10,3\n--value@pos:座標,{}\n…"},
  "properties": {},
  "script_values": {
    "vx": 5.0,
    "on": true,
    "col": 16711680,
    "pos": "{-120,0,120,0}"
  }
}
```

複数登録の文（9章の判断10）は、区切りごとの入れ物に分ける。`"@"` が選んでいる区切りの名前、`"@名前"` がその区切りの値。変数名に `@` は使えないので、ぶつからない。

```json
"script_values": {
  "@": "振り子",
  "@震える": {"track0": 30.0},
  "@振り子": {"track0": 5.0, "track1": 45.0}
}
```

決まり：
- **作者が変えた項目だけ**を書く。何も変えていなければ鍵そのものを作らない（古い作品と同じ形のまま）。区切りの入れ物も、中身が無ければ作らない。
- 区切りの無い文の値は `script_values` の直下。複数登録の文の値は `"@名前"` の中だけを読み書きする（直下の値は使わず、消しもしない）。区切りの名前を書き換えたら、新しい名前は既定値で動き、古い名前の入れ物は残る。
- 値の形（保存する形。Lua へ渡す型は 3.5）：つまみは数、チェックは真偽、色は数（未指定は null）、選択は選択肢の値、ファイル・フォルダ・書体・図形・文字は文字、値の欄とアンカーの表は **Lua の書き方の文字**（JSON を通しても表の番号の鍵が崩れないように）、色の一覧は `[{"col":…, "pos":…}, …]`（`pos` は読むときに並べ直す）。
- 読むときに確かめる。今の頭書きの型に合わない値は使わず既定値にする。つまみの値は最小〜最大に収める。色の一覧の個数は 1〜最大数（`fixed` は最大数）にそろえる（足りない分は最後の色、余りは使わない）。辞書を置けるのは直下の `"@名前"` だけで、それ以外の入れ子は使わない。**合わない値があっても作品の読み込みは断らない。**
- 上限：1項目の文字は 64 KiB、`script_values` の合計の文字も 64 KiB、鍵は 256 個まで（どちらも区切りの入れ物の中を合わせて数える）。超える書き込みは断る。
- 頭書きに無い名前の値は、消さずに残す（9章の判断3）。
- 古い作品（`script_values` が無い）は、全部既定値で動く（今と同じ見え方。例外は 5b の試験2の「意図した変化」）。今の版より前のアプリで新しい作品を開くと、値は無視されて既定値で動き、保存しても鍵は残る。

写し先：
- 単独の効果帯は `cutscene_sample.gd` の `_filter_item` が項目を作り直すので、`script_values` があれば写す（無ければ鍵を作らない）。
- 「現在の設定を初期値にする」は `script_values` も一緒に覚え、「設定を初期化」と追加の時は、覚えた値があれば入れ、無ければ鍵を消す（`cutscene_effect_context.gd`）。
- 帯の複製・切り分け・貼り付け・エイリアスは項目を丸ごと写すので、そのまま付いてくる（試験で確かめる）。

### 3.4 文を書き換えた時の値の引き継ぎ

- 文の入力中は、頭書きの読み結果が変わった時だけ、欄の入れ物を作り直す。**文の入力欄は作り直さない**（入力中のカーソルが消えないように）。
- 同じ変数名で同じ型なら値を引き継ぐ。範囲が狭くなった時は表示と実行で範囲に収める（保存した値は書き換えない）。型が変わった・名前が消えた時は既定値で動き、保存した値は残す（戻せば戻る）。
- 作者が触っていない項目は、頭書きの既定値を書き換えると、そのまま新しい既定値になる。
- 欄の下に「設定値を全部、既定に戻す」ボタンを置く。消すのはいま出ている欄の置き場（区切りの無い文は直下の値、複数登録は選んでいる区切りの `"@名前"`）だけで、ほかの区切りの値と区切りの選択（`"@"`）は残す。空になったら `script_values` の鍵ごと消す。履歴で戻せる。

### 3.5 Lua への渡し方

- `ScriptControl.apply` は項目の `script_values` を `values["script_values"]` に入れて `run` へ渡す。`run` はこれを取り出し、Lua へは直接渡さない。
- `run` は頭書きの読み結果と保存した値から、`vars`・`track_vars`・`track0`〜`check0` を**毎回新しい表として**作る（覚えてある読み結果を書き換えない）。
- 頭書きに無い名前でも、`setanchor` が使えるように、選んでいる区切りの置き場の文字のうち「数の並びの表」として読めるものは、名前→数の並びにして Lua の内部の値（文の `obj` には出さない）として渡す（5e）。
- 文の覚え（compile）の鍵は、実際に動かす文（複数登録なら選んだ区切り）で作る。
- テキストの中の文（`<?…?>`）は今と変えない。

**Lua に渡す型**：JSON を読み戻すと整数も小数になる（`1` → `1.0`）。今の Lua は 5.4 で、`1` と `1.0` は文字にすると違うので、`accept` が必ず項目の型にそろえて返す。既定値も同じ型にする。

| 項目 | Lua の型 |
|---|---|
| つまみ（`--track@`・`--trackN:`） | 小数（今の実装と同じ。整数にはしない） |
| `--check@`・`--checksection@` | 既定が数なら整数の 0/1、真偽なら真偽（保存した真偽・0/1 のどちらからもこの型にする） |
| `--check0:` | 真偽 |
| `--dialog:` の `/chk` | 整数の 0/1 |
| 色（`--color@`・`--color:`・`/col`） | 整数。未指定は nil（`vars` に鍵を入れない） |
| `--colorlist@` | `col` は整数（未指定は鍵なし）、`pos` は小数 |
| `--select@` | 保存した値と等しい選択肢の「頭書きに書いてある値」を型ごと返す（`2` は整数、`1.5` は小数、文字は文字）。無ければ既定値 |
| `--value@`・`--dialog:` の値の欄・アンカーの表 | 保存した文字を `read_literal` で読んだ型（書いたとおり） |
| ファイル・フォルダ・書体・図形・文字 | 文字 |

保存の null（色の未指定）は「保存した値が無い」と区別する（鍵があって null なら未指定。`undefined` でない項目の null は既定値）。

### 3.6 obj.setanchor（Lua 側）

`obj.setanchor(名前, 数, …)`。今の noop を置き換える。変数を書けるように、文の環境（environment）を作った後で定義する。
- 数が数でないとき（`setanchor("a")`）は何もせず nil（既存の試験の形を保つ）。名前が `"track"` のときだけ、数は 0 でよい。
- テキストの `<?…?>` の中では何もしない。
- **名前の読み方**：
  - 変数名1つ：表の変数。値は順に「保存した値（選んでいる区切りの置き場。数の並びで、個数が合う）→ 今の変数（個数が合う）→ 引数の `{座標}` → 自動の位置」で決め、**変数に入れる**（動かす前から文が座標を読めるように。説明書は「動かした時に反映」と読めるので、ここは推測で近い形にする）。
  - `"a,b"`・`"a,b,c"`（`--track@` の名前）：つまみの今の値の点を1つ。
  - `"track"`：`track0`・`track1`（xyz なら `track2` も）の点を1つ。旧形式が無ければ `--track@` の先頭から2〜3個（推測）。つまみは時間で動かないので、返す数は 1（推測）。
  - 表を直接渡した：線と点を出すだけで、動かせない。
- **自動の位置**（9章の判断8）：1個なら物の中心。2個以上なら中心を囲む円の上に順番に（半径は物の短い辺の半分、最小 50。3D は z=0）。
- **オプション**：`line`・`loop`・`star`・`arm`・`mesh,横,縦`・`color,色`・`rgba,色`・`inout`・`xyz`・`offset,X,Y`・`offset.xyz,X,Y,Z`・`screen`・`small`・`snap`・`target`・座標の表。知らない文字は読み飛ばす。
- 戻り値：アンカーの数。
- 上限：1回の呼び出しで 64 点、1回の文で 16 回・合計 256 点。超えた分は作らず、物ごとに1回ログ。同じ名前を何回も呼んだら最後の1回を記録する。
- **記録**：結果の `anchors` に入れ、`apply` が `pose["script_anchors"]` に足す。1件の形：`{band, order, block（区切りの名前。区切りの無い文は ""）, name, keys（書き戻す変数名の並び）, source（"table"・"sliders"・"fixed"）, stride（2か3）, points, line, mesh, inout, color, screen, small, offset, snap, target}`。`band` は単独の効果帯の id（項目の `band`。帯に付けた効果なら ""）。辞書の参照は入れない。
- **`order` の数え方**：`context["script_order"]` の値。**有効なスクリプト制御だけ**を 0 から数えた番号で、無効にした効果やほかの種類の効果は数に入れない（文が空でも有効なら数える）。並びは「帯に付けた効果を上から → 単独の効果帯」。5f で `attached_effects` の項目へ戻すとき（`band` が ""）も同じ数え方で、有効なスクリプト制御を上から数えて `order` 番目を選ぶ（配列の添字ではない）。単独の効果帯は `band` の id で探す。

### 3.7 下見のアンカー（9章の判断7・9）

- 出る条件：再生中でない、「直接操作」が入、カメラの案内が出ていない、選んでいる帯に帯付きのスクリプト制御の `script_anchors` がある。
- 座標：普通は**物の中心を原点とした、元の絵の画素の座標**。物の位置・拡大率・縦横比・回転（スクリプトが変えた後の値）とカメラ・下見の拡大を通して画面へ写す。`screen` は画面の中心を原点とした座標。`offset` は表示の位置に足す。`xyz` は x・y だけをドラッグし、z は変えない。
- 変換は `ObjectGeometry.items` の結果（`world`・`pivot`・`local_basis`）と下見の今の時刻の姿勢から作る。`cutscene_object_guide.gd` は変えない。
- 下見の操作枠が作れない種類の物（背景・立ち絵とフレーム切り抜き・テキスト・メッセージ窓以外）は、点を出さない（欄の数字で直す）。
- 線：`line` 順に結ぶ、`loop` 一周、`star`・`arm` 中心と結ぶ、`mesh` 網目、`inout` は前半と後半を別の線にする。色は指定が無ければ今のアンカーの色。`small` は半径を小さくする。
- ドラッグ：点の当たり（画面で半径 8px）の上だけで入力を受け、それ以外は下の操作枠へ通す。点が重なる時は番号の小さい方。`snap` の点は `target` の点の画面 8px 以内で吸い付く。
- 保存：1回のドラッグで履歴1件。書く先は 3.3 の置き場（記録の `block` が "" なら直下、あれば `"@名前"` の中）。表の点は `名前` に `"{x1,y1,…}"`（小数第2位まで）で全部の点を書く。つまみの点は `a`・`b` に数で書き、最小〜最大に収める。右パネルの欄も同じ値に合わせる。施錠した帯・アンカーを固定した帯では動かせない。
- 単独の効果帯の点は、段階5では出さない（9章の判断9）。

---

## 4. 見た目と右パネルの並び

スクリプト制御の見出しの下：文の入力欄（今のまま）→（`--information`）→（複数登録なら区切りの選択欄）→ 頭書きの順に項目 →「設定値を全部、既定に戻す」（いまの欄の置き場に保存した値がある時だけ）。
部品の名前は `StoryScript_<group>_<変数名>`（試験で探す）。欄の入れ物は `StoryScriptSettings_<group>`。
**文の入力欄と欄の入れ物は、`add_option` の中で1つの VBox（`StoryScriptBlock_<group>`）にまとめ、`rows` に足すのはこの VBox 1つだけにする。**`board._inspector.register_item(group, …)` に登録するのもこの VBox だけ。理由：`cutscene_attached_effect_rows.gd` は `add_option` の後の `stack.get_child(-1)` だけに `attached_effect` の印を付け、右クリックの対象と効果を囲む枠はこの印で決まる。入れ物を後ろに別の子として足すと、印が入れ物へ移って入力欄が外れる。入力欄の部品の名前（`StoryFilter_…スクリプト`）は変えない。欄が1つも無い時は入れ物を隠す（今と同じ見た目）。
頭書きが無い文では、見える部品を何も足さない（今と同じ見た目）。

---

## 5. 小段の一覧

順番：5a → 5b → 5c → 5d → 5e → 5f。`cutscene_script_control.gd`（5a・5b・5e）と欄の部品（5c・5d）はそれぞれ順に。5d と 5e はファイルが分かれているので、5c の後なら並べて動かしてよい。
作業ブランチは `claude/2673-stage5<記号>`。起点は前の小段が入った本線（5a は 4e が入った本線）。
どの小段も、既存の `cutscene_script_control_api.gd`・`cutscene_script_control_draw.gd`・`cutscene_script_s2_*.gd`・`cutscene_script_s3_*.gd`・`cutscene_script_s4_*.gd`・`cutscene_object_motion_effects.gd` が**変えずに**合格することを条件に含む。

### 5a 頭書きの読み手（画面なし）
- 触るファイル：`cutscene_script_header.gd`（新規）、`cutscene_script_control.gd`（頭書きの部分だけ）、`tests/cutscene_script_s5_header.gd`。
- 作ること：3.2 の全部。
  - `parse(source: String, selected := "") -> Dictionary`：`{blocks: PackedStringArray（区切りの無い文は空）, block: String（選んだ区切り。無ければ ""）, body: String, items: Array, information: Array}`。
  - `stored_of(script_values: Variant, block: String) -> Dictionary`：その区切りの置き場の写し（`block` が "" なら直下の `@` で始まらない値、あれば `"@" + block` の中。形が違えば空）。
  - `resolve(parsed: Dictionary, stored: Dictionary) -> Dictionary`：`{vars, track_vars, old}`（`stored` は `stored_of` の結果）。
  - `accept(item: Dictionary, value: Variant) -> Dictionary`：`{ok, value}`（型と範囲の確かめ。欄と実行の両方が使う。`value` は 3.5 の型にそろえて返す）。
  - `items` の1件：`{type, name, label, labels, default, min, max, step, zero, choices, alpha, undefined, count, max_count, fixed, open, hide}`（要らない鍵は持たない。`labels` は色の一覧の名前の並び、`hide` は条件の並び）。
- 実行の頭書き読みをこの小段で新しい読み手へ切り替える場合、5b の試験2の「意図した変化」の一部はここで起きる。どれが起きたかを報告に書く。
- 合格の試験：
  1. 3.2 の表の各行で、項目の型・項目名（`::` の後ろ）・既定値・範囲が読める。
  2. `--select@` の既定の省略、`--color@` の `nil`・`alpha|undefined`、`--text@` の `\n` と引用符、`--value@` の表、読めない値は項目の既定なし。
  3. 旧形式：`--track0:`・`--check0:`・`--color:`・`--file:`・`--dialog:`（`local` 付き・`/chk`・`/col`）・`--param:`。
  4. `--[[pixelshader@…]]` を飛ばして後の頭書きが読める。本体の途中の行は読まない。
  5. 複数登録：区切りの名前、選んだ区切りの本文と項目、無い名前は最初。
  6. `resolve`：保存した値が優先、型違いは既定、範囲に収まる、保存の辞書も読み結果の覚えも書き換わらない。`stored_of` は区切りごとに分かれ、同じ `track0` が混ざらない。
  7. 壊れた行・長い行・129 個目の項目で誤りにならない。
  8. `--colorlist@`：`|` 区切りの名前と既定、`fixed` は最大数の個数、`undefined` の色は `col` が無い。
  9. `--hide@` が同じ名前で2行（どれか1つで隠す）、読めない条件は無視、非表示の `--group@` の後ろの項目が残る。
  10. JSON を往復させた値を `accept` に渡し、3.5 の型で返る。

### 5b 値の受け渡しと保存
- 触るファイル：`cutscene_script_control.gd`、`cutscene_sample.gd`（`_filter_item` だけ）、`cutscene_effect_context.gd`、`tests/cutscene_script_s5_values.gd`。
- 作ること：3.3・3.5。
- 合格の試験：
  1. `script_values` のある項目で `apply` すると、その値で物が動く（`vx`・`track0`・`check0`・`getvalue("track.vx")`）。
  2. `script_values` が無い項目は今と同じ結果で、鍵が増えない。**ただし次は意図した変化**（新しい方を期待値にする。作者向けの報告にも書く）：
     - `--select@` の既定を省いた項目：今は 0 → 最初の選択肢の値。
     - `--color@` の既定が `nil`：今は 0（黒） → nil（未指定）。
     - `--dialog:` の `local 変数=既定`：今は読まれない → 変数に入る。
     - 今は読んでいない書き方（`--string@`・`--text@`・`--font@`・`--figure@`・`--folder@`・`--colorlist@`・`--color:`・`--file:`・`--param:`・`--check1:`〜`--check3:`、`--[[ … ]]` より後ろの頭書き）：変数が nil → 既定値が入る。
     - 複数登録の文：今は動かない → 最初の区切りが動く。
  3. 単独の効果帯でも保存した値が効く。
  4. 作品を JSON にして読み戻しても値と表が同じに効き、読み込みの検査（`Cuts` の問題文）が空。
  5. 型違い・範囲外・壊れた `script_values`（辞書でない、直下の変数の値が辞書や配列、`"@名前"` が辞書でない）でも、読み込めて既定値で動く。
  6. 帯の複製・エイリアス・「現在の設定を初期値にする」・「設定を初期化」で 3.3 のとおり（初期値のファイルは試験用の場所に替える）。
  7. **JSON を往復した後の型**：作品を JSON にして読み戻してから実行し、Lua の変数の型が 3.5 のとおり（`tostring` で確かめる。`--check@` の 0/1 は `"1"`、整数の `--select@` は `"2"`、`--color@` は小数点が付かない、`--check0:` は真偽、`--value@` の `{1,2.5}` は書いたとおり、つまみは `"5.0"`）。
  8. 複数登録の文で、区切りを切り替えても同じ名前（`track0`）の値が混ざらず、戻すと値も戻る。

### 5c 右パネルの欄（数・チェック・選択・色）
- 触るファイル：`cutscene_script_settings_rows.gd`（新規）、`cutscene_filter_options.gd`（`key == "スクリプト"` の所で、4章のとおり入力欄と欄の入れ物を1つの VBox にまとめて足し、文の変更で知らせるだけ）、`tests/cutscene_script_s5_panel.gd`。`cutscene_attached_effect_rows.gd` は変えない。
- 作ること：track・check・checksection・color・select・旧 `--track0:`・`--check0:`・`--color:`、information、複数登録の選択欄、全部を既定に戻すボタン、3.4。つまみのドラッグは今の数の行と同じく履歴1件にまとめる（`_pointer_edit_input`・`_watch_spin_edit`）。書き込みの守りは `cutscene_filter_options.gd` の `_change` と同じ（施錠・帯の移動後・外した効果）。
- 合格の試験（演出エディターを立てる。`editor_issue_1645_attached_effects.gd` と同じやり方）：
  1. 帯に付けた効果と単独の効果帯の両方で、頭書きどおりの欄と項目名が出る。
  2. つまみ・チェック・選択・色を変えると `script_values` に入り、下見の姿勢が変わる。元に戻す・やり直すで値と欄が戻る。
  3. 文を打ち替えると欄が変わり、文の入力欄は同じ部品のまま（焦点とカーソルが残る）。同じ名前の値は残る。
  4. 施錠した帯では変えられない。頭書きの無い文では入れ物に何も無い。
  5. 「全部を既定に戻す」で鍵が消える。複数登録の文では、選んでいる区切りの値だけが消え、ほかの区切りと選択は残る。
  6. 帯に付けた効果では、`StoryAttachedEffects` の直下の行のうち `attached_effect` の印を持つ物の中に、文の入力欄と欄の入れ物の両方がある。欄の上の右クリックがその効果を対象にし、効果を囲む枠が欄の下端まで届く。
- 既存の `editor_issue_1645_attached_effects.gd`・`editor_inspector_cache.gd` も合格。

### 5d 右パネルの欄（残り）
- 触るファイル：`cutscene_script_settings_rows.gd`、`tests/cutscene_script_s5_panel_more.gd`。
- 作ること：file・folder・旧 `--file:`・font・figure・text・string・value・colorlist・`--dialog:` の各種・group・separator・hide。ファイルの選び方は 9章の判断4：選んだ場所が `Assets.resolve` を通るものだけ、基準のフォルダからの相対の書き方で保存する。通らない時は保存せず「作品のデータのフォルダの中に置いてから選んでください（場所：…）」と出す。フォルダは基準のフォルダの中かどうかを `bundled_path.gd` で確かめる（`cutscene_script_assets.gd` は変えない）。
- 合格の試験：
  1. 各欄が出て、変えた値が 3.3 の形で保存され、文の変数に届く。
  2. 作品のフォルダの外のファイルは保存されない。
  3. `--value@` の読めない入力は保存されず、欄が元に戻る。
  4. `--hide@` の条件を変えると行が隠れる・出る。`--group` の開閉。
  5. 色の一覧の足す・減らすが 1〜最大数で止まる。

### 5e obj.setanchor（画面なし）
- 触るファイル：`cutscene_script_control.gd`、`tests/cutscene_script_s5_anchor.gd`。
- 作ること：3.6。
- 合格の試験：
  1. `--value@pos:座標,{}` ＋ `obj.setanchor("pos",3,"loop")` で、文が `pos[1]`〜`pos[6]` を読める。戻り値 3。
  2. 保存した値・変数の値・`{座標}`・自動の位置の優先の順。
  3. `"x,y"`・`"x,y,z"`・`"track"` の形。表を直接渡した形。
  4. オプションの読み方（色・mesh・xyz・offset・screen・inout・snap・target）が記録に出る。
  5. `apply` の後の `pose.script_anchors` の中身（band・order）。単独の効果帯も。
  6. 上限、`setanchor("a")` は nil、`<?…?>` では何もしない。
  7. 説明書の使い方に似せた文（自分で書く。説明書の文は写さない）が誤りなく動く。

### 5f 下見のアンカー
- 触るファイル：`cutscene_script_anchor_guide.gd`（新規）、`cutscene_editor.gd`、`cutscene_script_settings_rows.gd`（ドラッグ後に欄の値を合わせるのに要る時だけ）、`tests/cutscene_script_s5_anchor_drag.gd`。
- 作ること：3.7。`cutscene_editor.gd` は、重ねの部品を操作枠の上に足し、`_sync_object_guide` と同じ時に出し入れし、変更の信号（始まり・値・終わり）を受けて履歴に積む分だけ。下見の拡大（lens）でも点がずれないこと。
- 合格の試験（画面あり）：
  1. 画像の物で、アンカーの画面の位置が、同じ座標に `obj.draw` で描いた印の画素と ±3px で合う（位置だけ／拡大 200%＋Z 回転 30 度の2通り）。
  2. ドラッグすると `script_values` が変わり、文がその座標を読んで絵が動く。履歴1件で戻せる。
  3. つまみの形（`"x,y"`）はつまみの値が変わり、範囲で止まる。
  4. 点の無い所のドラッグは、今までどおり物が動く。再生中・「直接操作」が切・施錠では点が出ないか動かない。
  5. `screen` の点は物を動かしても動かない。`snap`・`target`。
- 既存の `editor_cutscene_object_guide.gd` も合格。

---

## 6. 試験の動かし方
- 画面なし：`<console.exe> --headless --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 画面ありの試験：`<console.exe> --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 報告には、試験ごとの合格・不合格の数と、不合格の抜粋だけを書く。Windows の作業PCで動かした結果を必ず入れる。

## 7. 報告に書くこと（小段ごと）
変えたファイル、`tools/check_scope.py` の結果、試験の結果、AviUtl2 と違う所（「おおよそ」で近い形にした所）と推測で決めた所の一覧、`cutscene_editor.gd` に足した行の要点（5f）、次の小段への申し送り。

## 8. 独立レビューで見ること
- `filter_options`・`properties`・`cutscene_filter_fields.gd`・版の番号を変えていないこと。`script_values` が無い作品の保存の形が変わらず、結果の違いが 5b の試験2に挙げた「意図した変化」だけであること。
- 区切りの違う値が混ざらないこと。Lua に渡る型が 3.5 のとおりであること。`order` の数え方が 3.6 のとおりであること。
- 壊れた `script_values` で読み込みが止まらないこと。
- `--value@` などの文字を Lua の load で実行していないこと（`read_literal` だけ）。ファイル・フォルダ・書体ファイルの名前が、読む前に `resolve` を通ること。
- 覚えてある頭書きの読み結果を書き換えていないこと。
- 欄の作り直しで文の入力欄が作り直されないこと。作り直しのたびに部品や信号のつなぎが増え続けないこと。
- preload の循環が無いこと。
- `cutscene_editor.gd` の変更が 3.7 の分だけであること。
- 既存の試験を変えていないこと。

---

## 9. 作者に決めてほしいこと（選択肢・理由・おすすめ）

**決定（作者 2026-12-22）：10点ともおすすめの A（図 ui/aviutl-stage5-header-decisions.png）。**

1. **つまみで変えた値の保存の仕方**
   - A（おすすめ）：スクリプト制御の効果に、新しい入れ物（`script_values`）を1つ足す。理由：方針の「足すだけ」で版を上げずに済み、古い作品はそのまま開ける。前の版のアプリで開いても壊れない（値は無視される）。
   - B：今ある設定の入れ物（`filter_options`）の中に足す。今の読み込みの検査が「項目の数がぴったり同じ」を見るので、前の版で新しい作品が開けなくなり、検査も直す必要がある。
   - C：保存の形は変えず、スクリプトの文の頭書きの既定値を書き換える。作りは小さいが、作者の文が勝手に変わり、同じ文を貼り直すと値が消える。
2. **つまみを時間で動かせるようにするか**（AviUtl2 は始めと終わりの値で動かせる）
   - A（おすすめ）：段階5では固定の値だけ。理由：この作品の「帯に付けた効果」は今どれも固定の値で、そろう。時間で変えたい動きは文の `obj.time` で書ける。必要になったら別の Issue で。
   - B：始めの値と終わりの値の2つを持ち、直線で動かす。AviUtl2 のよくある使い方に近いが、欄と保存が増える。
   - C：ほかの値と同じく中間点で自由に動かせるようにする。一番便利だが大きな作業（帯に付けた効果全体の話になる）。
3. **文を書き換えた時の、変えた値の扱い**
   - A（おすすめ）：変数の名前が同じなら引き継ぐ。名前が消えても値は捨てずに残し、戻せば値も戻る。「全部を既定に戻す」ボタン（いま出ている欄の分）で消せる。理由：文を直している途中で値が消えない。
   - B：頭書きから名前が消えたら、その値をすぐ捨てる。保存が汚れないが、打ち間違いで値を失う。
   - C：文を少しでも書き換えたら全部既定に戻す。分かりやすいが、直すたびにつまみを合わせ直す。
4. **ファイル・フォルダの選び方**（今の作りでは、スクリプトが読めるのは作品のデータのフォルダ `data/strategy` の中だけ）
   - A（おすすめ）：フォルダの中の物だけ選べる。外の物を選んだら保存せず、置き場所を案内する。理由：段階2で決めた安全の決まりをそのまま使え、作品を配っても絵が抜けない。
   - B：選んだ物はどこでも読めるようにする。手軽だが、もらったスクリプトが外のファイルを読める道ができ、作品を配ると絵が抜ける。
   - C：外の物を選んだら、作品のフォルダへ自動でコピーする。手軽だが、知らないうちにファイルが増え、同じ名前の扱いなどの作りが増える。
5. **1つの文に複数のスクリプトが入っている形（`@名前` で区切る .anm2 など）を丸ごと貼った時**
   - A（おすすめ）：欄の上に選択欄を出し、選んだ1つを動かす。理由：AviUtl2 に付いてくるスクリプトもこの形で、貼れば大体動く。
   - B：最初の1つだけを動かす。ほかを使うには自分で切り出す。
   - C：何もしない（今のまま。文の誤りになる）。
6. **古い書き方（`--track0:`・`--dialog:`・`--color:`・`--file:` など）も欄にするか**
   - A（おすすめ）：全部欄にする。説明書に書かれていない読み方（`--color:` は変数 `color` など）は推測で決め、違うと分かれば直す。理由：ネットにある古いスクリプトがそのまま調整できる。
   - B：今の書き方だけ欄にする。古い書き方は今どおり既定値が入るだけで、変えるには文を書き換える。
7. **アンカー（下見の点）をいつ出すか**
   - A（おすすめ）：その帯を選んでいて「直接操作」が入の時に出す。点の上では物の移動より点が先。理由：AviUtl2 に近く、ボタンが増えない。
   - B：右パネルに「アンカーを表示」の切り替えを足し、入れた時だけ出す。物の移動と取り違えないが、ひと手間増える。
   - C：帯を選ばなくても常に出す。画面が点だらけになりやすい。
8. **座標がまだ無い時の、点の最初の位置**（AviUtl2 の説明書には書かれていない）
   - A（おすすめ）：物の中心を囲む円の上に順番に並べ、その座標を文の変数にも入れる（1個なら中心）。理由：点が重ならずにつかめ、文が座標を読んで誤りにならない。
   - B：全部中心に置く。重なって1個ずつ引き出すことになる。
   - C：動かすまで変数は空のまま。説明書の書き方に近いが、座標を読む文は誤りで止まる。
9. **単独の効果帯（下の段の物に掛ける帯）に入れたスクリプトのアンカー**
   - A（おすすめ）：段階5では点を出さない（つまみと欄は使え、値の欄を直せば点の座標も変えられる）。理由：貼るスクリプトはふつう物に付けて使う。帯の場合はどの物を基準にするかの作りが増える。
   - B：帯を選んだ時、掛かる先の物（すぐ下の段）の上に点を出す。便利だが作りと試験が増える。
10. **1つの文に複数のスクリプトがある形（`@名前`）で、変えた値を区切りごとに分けて持つか**（判断5が A の時だけ）
   - A（おすすめ）：区切りごとに分けて持つ。理由：付いてくる script.anm2 は 29 区切りで、`track0` などの同じ名前を使い回している。分けないと、切り替えた先の意味の違う欄に前の値が入る。元の区切りへ戻せば値も戻る。
   - B：変数の名前だけで共有する。保存の形は簡単だが、区切りを切り替えると値が混ざる。

用語の補足：
- 頭書き：スクリプトの先頭に書く `--track@…` のような行。右パネルの欄の作り方を書いた目印。
- アンカー：下見の画面に出て、マウスでつまんで動かせる点。
- 版を上げる：保存の形を大きく変えた印に、番号を増やすこと。古いアプリでは開けなくなる。
