# #2673 段階3：スクリプト制御の「画素」の関数をそろえる

親 Issue：#2673（AviUtl2 のスクリプト関数を全部そろえる）。作者決定（2026-12-20）：AviUtl2 のスクリプトの中身を貼れば大体動く形にする。完全一致は求めない（「おおよそ同じ機能があればよい」。乱数や細かい画素の差を解析して合わせることはしない）。
前提：段階2（`ISSUE-2673-stage2-script-draw.md`、2a〜2j）が本線に入っていること。土台は段階2の描画リスト（3.2）・版と子画面（3.3）・ファイルを読む安全の決まり（3.5）・測る道具の Callable（3.6）・下の絵（2h）。

AviUtl2 本体・説明書・解析資料の文章やコードはリポジトリに入れない。以下は説明書を読んで、こちらの言葉で書いた仕様。

この仕様書は段階3の全体の設計と、1つずつ PR にする小段（3a〜3e）を書く。小段は上から順に1つずつ進める（同じファイルを触るので並べて動かさない）。担当・作業ブランチ・PR は小段ごとに #228 に記録する。
**9章の判断（作者に決めてほしいこと）の答えが出るまで、3a に取りかからない。** 以下の本文は、9章がすべておすすめ（A）になった場合の書き方。違う答えになったら、architect がこの仕様書を直してから渡す。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage3-pixel.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_render.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_assets.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_pixels.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_pixels.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_filter_chain.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_motion_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/shaders/cutscene_script_pixels.gdshader
allow: prototypes/09_strategy/shaders/cutscene_script_pixels.gdshader.uid
allow: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s3_*.gd.uid
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_api.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_draw.gd
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_object_motion_effects.gd
```

上の scope は段階3全体の合計。各小段の PR では、その小段の「触るファイル」にあるものだけを変える（独立レビューで確かめる）。`cutscene_canvas.gd` は 3c・3d だけ、`cutscene_object_motion_effects.gd` は 3a・3c だけ、`cutscene_object_filter_chain.gd` は 3b・3c だけで触る。
触らない：保存形式（作品 JSON の形）、右パネル（段階5）、`cutscene_editor.gd`、`obj.effect` の名前の対応表（段階4）、setanchor（段階5）、getaudio・pixelshader・computeshader・require（段階6）、段階2の描く関数の見た目（draw・drawpoly・load などの画素の結果を変えない）。既存の試験 `cutscene_script_control_api.gd`・`cutscene_script_control_draw.gd`・`cutscene_script_s2_*.gd`・`cutscene_object_motion_effects.gd` は変えずに合格させる。

---

## 1. 段階3の範囲

| 関数 | 段階3でやること |
|---|---|
| `obj.pixeloption(名前, 値)` | type（col・rgb・yc）、get・put（object・framebuffer）、blend（置き換え・通常・加算・減算・乗算）。1回の文の中だけ覚える |
| `obj.getpixel(x, y[, 型])`・`obj.getpixel()` | 読む先の1画素を、型に合わせた値で返す。引数なしは読む先の幅・高さ |
| `obj.putpixel(x, y, …)`・`obj.putpixel()` | 書く先の1画素を書き換える。引数なしは書く先の幅・高さ |
| `obj.copypixel(先x, 先y, 元x, 元y)` | 読む先の1画素を、書く先の1画素へ写す |
| `obj.getpixeldata(対象[, 形式])` | 絵1枚分の画素を「受け渡し札」にして返す（4.5） |
| `obj.putpixeldata(対象, 札, 幅, 高さ[, 形式])` | 札の画素を絵へ書き込む |

段階3でもまだ何もしない：setanchor（段階5）、getaudio・pixelshader・computeshader・require（段階6）。

---

## 2. 用語（この仕様書での意味）

段階2の2章の用語（物の画像・フレームバッファ frm・仮想バッファ tmp・キャッシュ・描画リスト・小段）はそのまま使う。足す言葉：
- **画素の絵**：Godot 側（GDScript）が CPU の上に持つ絵（`Image`）。画素の関数が読む・書くのはこれだけ。
- **下地**：あるバッファの、画素の関数で書く前の中身。「CPU で作れる下地」（読み込んだ画像・図形・消した色など）と「GPU にしか無い下地」（物の元の絵・文字・GPU で描いた tmp・下の絵など）がある。
- **差分**：画素の関数で書いた所だけを持つ画素の絵と、「書いたか」の印（マスク）。差分は「置き換え」として下地に重ねる。
- **読み戻し**：GPU の絵を CPU の画素の絵にすること。今のコマの描画の後に読むので、使えるのは次のコマ（1コマ遅れ）。
- **受け渡し札**：getpixeldata が返す、中身の見えない小さな値。putpixeldata に渡すためだけに使う。
- **物の鍵**：コマが進んでも変わらない、物ごとの名前。帯の id と、その物の中のスクリプト制御の順番（0 から）をつないだもの（例 `"t12#0"`）。物の鍵は `values_of` が `option_values` の `frame_key` の「|」の後ろと `context["script_order"]` から作って values（鍵 `"object_key"`、String の鍵）に入れ、`run` はそこから読む（3a で足す）。既知の制限：入れ子の作品の中の帯の id が親の帯と同じだと鍵がぶつかる（`frame_key` と同じ、段階2からの性質）。ぶつかっても読み戻しが1コマ別の物になるだけで、落ちない。`frame_key` の「|」の後ろの帯の id を使う（時刻は入れない）。順番は `cutscene_object_motion_effects.gd` の `apply` が、効果の並び（物に付いた効果の後にレイヤーの効果）を上から見てスクリプト制御を数え、`context["script_order"]` に入れて渡す。
  - 関数の形は変えない：`_one(kind, item, pose, age, length, seed, context: Dictionary = {})`（motion_effects.gd:155）と `ScriptControl.apply(item, pose, age, length, seed, context: Dictionary = {})` は、どちらも既に既定値付きの `context` を持つので、鍵を1つ足すだけにする。もし引数を足す必要が出たら、末尾に既定値付きで足す。変更禁止の `tests/cutscene_object_motion_effects.gd` と、context を渡さない `ScriptControl.apply(item, pose, 0.5, 2.0, 1)` の呼び方（`cutscene_script_control_api.gd`）がそのまま通ること。
  - context に `script_order` が無いときは 0、`frame_key` も無いとき（画面なしの試験で `apply`・`run` を直接呼ぶ）は物の鍵を空の文字 `""` にする（画素の関数は動く。読み戻しの記憶の鍵も `""` を使う）。
- **読み戻しの記憶の持ち主（店）**：canvas ごとに1つ持つ記憶の入れ物 `Pixels.Store`（RefCounted）。読み戻しの記憶・差分の1コマの枠（3.4）・「新しい読み戻しが届いた」印（3.6）を持つ。`Canvas` と `PreviewCanvas` は別々の店を持つ（9章の判断10）。画面なしの試験と、canvas の外で採時したときは、画素の係が持つ既定の店を使う。

---

## 3. 作り方の設計

### 3.1 どの作り方にするか（選択肢）

段階2の描き方は「Lua は描画リストを返すだけ、絵は後で GPU が描く」。ところが画素の関数は、Lua の文が動いている最中に「今この画素は何色か」を知る必要がある。GPU の絵は Lua の実行中には読めない（読むには GPU の描画が終わるのを待つ必要がある）。そこで3つの道がある。

| 道 | 中身 | 長所 | 短所 |
|---|---|---|---|
| **A（おすすめ）CPU の差分＋読み戻し** | 画素の関数が触ったバッファだけ、CPU に画素の絵を持つ。読み込んだ画像・図形・消した色など CPU で作れる下地は、その場で CPU で作る。物の元の絵など GPU にしか無い下地は、前のコマの GPU の絵を読み戻した物を使う。書いた画素は「差分」として描画リストに入れ、GPU が下地の上に置き換えで重ねる | 書く（putpixel）はいつも同じコマで正しい。画像・図形を読んで調べる文も同じコマで正しい。画素の関数を使わない文は今と同じ速さ。GPU の描き手は「差分を重ねる」1種類を足すだけ | 物の元の絵・文字・下の絵などを読むと1コマ遅れる（最初のコマは透明）。止まった場面では描き直して正しくするので、そのための仕組みが要る |
| B 全部 GPU で描いて読み戻す | getpixel はいつも前のコマの読み戻しを読む。putpixel は「この画素をこの色に」の命令を描画リストに積み、GPU で点として描く | 作りが一番小さい | 書いた直後の getpixel が古い値になる（putpixel と getpixel を交互に使う文、copypixel で画素をずらす文が壊れる）。読み込んだ画像を調べる文まで1コマ遅れる |
| C CPU で描画リストを全部描き直す | 画素の関数を使う文では、draw・drawpoly・合成モード・文字まで CPU の描き手でもう一度描く | 読み込んだ物と tmp に描いた物は同じコマで正しい | GPU の描き手と同じ見た目の CPU の描き手をもう1つ作って保ち続ける必要があり、大きく重い。物の元の絵（前のフィルタ効果込み）は結局 CPU では作れず、読み戻しが要る |

おすすめは A。理由：AviUtl2 の画素の関数を使う文の多くは「物の絵を調べて、その色で粒を描く」「画素を書き換えて模様を作る」のどちらか。前者は物の絵が動かない限り1コマ遅れても同じ色になり（物の画素の位置で読むので、物が動いても読む中身は変わらない）、後者は A なら同じコマで正しい。C は手間に対して得る物が少ない。

以下は A の場合の設計。

### 3.2 全体の流れ

1. **Lua（採時・画面なし）**：画素の関数は、Lua に渡した Godot の関数（Callable、段階2の測る道具と同じ渡し方）を呼んで、Godot 側の画素の絵を読み書きする。Lua の中には画素を持たない（Lua のメモリ上限 8 MiB を画素で使わない）。
2. **画素の絵（Godot・CPU）**：新しい部品 `cutscene_script_pixels.gd`（以下「画素の係」）が、1回の文の間だけ「バッファごとの下地と差分」を持つ。下地は、バッファに画素の関数が初めて触ったときに作る（触らないバッファは作らない）。
3. **描画リスト**：書いた差分は、そのバッファが次に GPU で使われる直前（または文の最後）に、描画リストへ `"pixels"` の命令として入れる。GPU にしか無い下地を読んだときは、描画リストへ `"readback"` の命令を入れる。
4. **描く（GPU）**：描き手（`cutscene_script_render.gd`）は `"pixels"` を「今の版の上に、差分を書いた所だけ置き換えで重ねた新しい版」として描く。`"readback"` は、その時点の版の絵を指定の大きさで描いた後に CPU へ読み戻し、その canvas の店（2章）の「読み戻しの記憶」に入れる。
5. **次のコマ**：画素の係は、読み戻しの記憶から前のコマの絵を出して、GPU にしか無い下地として使う。止まった場面では、読み戻しが新しく届いたら canvas がもう1回同じ時刻で採時し直す（3.6）。

### 3.3 バッファの中身の追いかけ方（Lua 側）

Lua は今の描画リストの記録に加えて、バッファ（obj・tmp・frm・cache:名前）ごとに次を持つ：
- `base`：下地の説明（小さな表）。描画リストの命令が中身を変えるたびに置き換える。
  - `{"clear", w, h, 色}`：clearbuffer、`setoption("drawtarget","tempbuffer",w,h)` の新しい tmp。色が無ければ透明。
  - `{"image", ファイル}`：load("image")、copybuffer の "image:"、load("figure") の SVG。
  - `{"figure", 名前, 色, 大きさ, 線の幅, 角丸, 縦横比}`：load("figure") の名前の図形。
  - `{"movie", ファイル, 秒, コマ}`：load("movie")・load("movie.frame")。
  - `{"copy", 元のバッファ}`：copybuffer（4.6）。
  - `{"gpu"}`：上のどれでもない物（物の元の絵、load("text")・"layer"・"before"・"tempbuffer"・"framebuffer"、draw・drawpoly で描いた tmp・cache）。
  - frm の下地はいつも「下の絵」（2h）。
- `opened`：画素の係に下地を作らせたか。`pending`：差分に、まだ描画リストへ出していない書き込みがあるか。

決まり：
- 中身を**丸ごと置き換える**命令（load・clearbuffer・copybuffer の先、新しい tmp）は、`base` を替え、`opened`・`pending` を偽にする（それまでの差分は捨てる。上書きされるので出す必要がない）。画素の係にも「このバッファを捨てる」と知らせる。
- 中身に**描き足す**命令（tmp・cache への draw・drawpoly）は、先に差分を出してから（`pending` なら）、`base` を `{"gpu"}` にし `opened` を偽にする。
- バッファを**読む**命令（そのバッファの絵を使う draw・drawpoly、copybuffer の元、load("tempbuffer")、getpixeldata）は、先に差分を出す。
- 文の最後に、obj と frm の差分を出す（tmp・cache は後で読まれないので出さない）。

**差分を出す**：描画リストに `{op = "pixels", buf = 名前, pic = 番号, w, h}` を足す。buf が obj のときは、段階2の `replace_image()` と同じく新しい画像番号 `img` を付け、`obj_changed` を真にする（だから putpixel だけの文でも、最後の自動の描画で書き換えた物が見える）。buf が frm の `"pixels"` は、段階2の色つき `clearbuffer("frm")` と同じく「frm に描いた」ことにする（`_finish_list` の `drew`）。差分は「この下地になってから書いた所の全部」を持ち続ける（置き換えなので、同じ所を2回重ねても結果は同じ）。
- 文の途中で出す差分は、その時点の差分と印を**写して**（`pixel_snapshot`）番号を取る。写しは文の記憶の上限（3.4）に「幅×高さ」と数える。
- 前に出してから一度も書いていないバッファをもう一度出すときは、写さずに前と同じ番号を使う（同じ中身はまとめる）。
- 文の最後に出す差分は写さない（文が終わるので、今の差分と印をそのまま渡す。上限に足さない）。
- 文の途中で出せるのは1回の文で 16 回まで、かつ写しが上限に収まる間だけ。どちらかを超えた分は出さず、文の最後にまとめて出す（その間の draw は前の版を描く。ログ1回。おおよそ）。

**バッファの番号**：Godot の関数へは名前の文字列ではなく小さな数を渡す（呼ぶたびに文字を変換する手間を省く）：0＝obj、1＝frm、2＝tmp、3〜18＝cache（名前ごとに Lua が番号を振る。cache の名前は段階2と同じく 16 個まで）、19＝multiobject の控え（4.6。Lua の文からは使えない）。

### 3.4 画素の係（`cutscene_script_pixels.gd`、Godot 側）

画面なしで動く（試験は画面なしで書ける）。中身：
- **1回の文の間の記憶（session）**：バッファの番号 → {下地の絵 `Image`（RGBA8）、差分の絵 `Image`（RGBA8）、印 `Image`（R8、書いた所が 255）、下地が分かっているか、前に出してから書いたか}。`ScriptControl.run` で、文の大きさ・コンパイルの確かめ（早く返す所）の後に `begin(物の鍵, 店)`、終わりで `finish()` を呼ぶ（Lua が誤りになっても必ず呼ぶ）。`begin` は鍵と店を覚えるだけで、記憶は最初の `pixel_open` で作る（画素の関数を呼ばない文では何も作らない）。`finish()` の返す物と記憶の空け方は下の「run の結果への載せ方」。
- **Lua から呼ぶ関数**（Lua の箱（VM）を作る時に1回、LuaAPI の `push_variant` で Callable として渡す。文ごとには渡さない）：
  - `pixel_open(番号, base, w, h) -> int`：下地を作る。戻り値 1＝CPU で作れた、2＝前のコマの読み戻しを使った、3＝まだ読み戻しが無い（透明の下地にした。Lua は `"readback"` を出す）、0＝上限を超えた・作れない（そのバッファの画素の関数は以後何もせず 0 を返す）。2 のときも Lua は `"readback"` を出す（次のコマのために読み直し続ける）。
  - `pixel_read(番号, x, y) -> int`：差分に書いてあれば差分の値、無ければ下地の値。`0xAARRGGBB` の1つの整数（透明度を掛けていない色）。範囲外は 0。
  - `pixel_write(番号, x, y, argb, 合成) -> void`：合成（4.3）を CPU で計算し、差分に書いて印を付ける。範囲外は何もしない。
  - `pixel_copy(先の番号, 先x, 先y, 元の番号, 元x, 元y, 合成) -> void`：read と write を1回で。
  - `pixel_snapshot(番号, 最後か) -> int`：差分を出すときに番号（pic、1 から）を返す。最後か が偽（文の途中）なら差分と印を写す。前に出してから書いていなければ写さず前と同じ番号を返す。写しが上限（下の「上限」）に収まらなければ写さず 0 を返す（Lua はその差分を出さず、文の最後にまとめる。3.3）。最後か が真（文の最後）なら写さず、今の差分と印に番号を付ける。
  - `pixel_clone(先の番号, 元の番号) -> void`：copybuffer で、元が開いているときに元の今の中身（下地＋差分）を先の下地にする。
  - `pixel_drop(番号) -> void`：下地と差分を捨てる。
  - 受け渡し札（4.5）：`pixel_data_get(番号, 形式) -> int`（札の番号、0 は失敗）、`pixel_data_put(番号, 札, w, h, 入れ替え) -> bool`。
- **CPU で作れる下地の作り方**：clear は `Image.create_empty` を色で埋める。image は `cutscene_script_assets.gd` に足す `pixel_image(ファイル)`（`resolve` の安全の決まりを通し、読んだ `Image` を RGBA8 にして覚える。記憶は 16 個・合計 8,388,608 画素（32 MiB）まで、古い物から捨てる。中身はファイルから決まるので canvas の間で共有してよい（static）。ファイルの更新の確かめ方は段階2の `read_image` と同じ）。figure は今の `figure_ref` の絵を `get_image()` で写した物（同じ記憶に入れる）。movie は `movie_ref` のコマの画像を同じ道で。copy は `pixel_clone` の写し（元が開いていなければ元の base をそのまま使う）。下地の大きさが Lua の w・h と違うときは、左上を合わせて切り取る・透明で足す。
- **読み戻しの記憶**（店ごと。static で共有しない。9章の判断10）：鍵［物の鍵、何番目の読み戻しか（1回の文の中で 0 から数える）、w、h］→ `Image`（RGBA8）と中身の `hash`。店ごとに合計 8,388,608 画素（32 MiB）・16 個まで（古い物から捨てる）。この数は描き手が1コマに読み戻せる量（3.5）と同じなので、1コマ分は必ず入る。120 コマ使われなかった物も捨てる。その canvas の `present()` で空にする。大きさが違えば「無い」とみなす。
- **店の受け渡し**（3c で作る。3a・3b は既定の店だけ）：canvas は自分の店を1つ作って持ち、`Cuts.sample` を呼ぶ直前に `Pixels.use(店)`、直後に `Pixels.use(null)` とする（採時は1本の流れで入れ子にならない。`cutscene_sample.gd` と `sample` の形は変えない）。`run` は `begin` に「今使っている店（無ければ既定の店）」を渡す。描き手は段の `script_draw.store` の店に読み戻しを入れる（どの canvas の段かを描き手が探さなくてよい）。入れ子の子画面（下の絵・合成）の描き手も、段に入っている外の canvas の店を使う。
- **上限（1回の文）**：1回の文で持てる画素の絵は合計 8,388,608 画素まで。開いたバッファは下地と差分で「幅×高さ×2」、文の途中の差分の写し・受け渡し札・控え（4.6）は「幅×高さ」と数える（印は数えない。実際の大きさは印の分を足しても数えた画素×4 バイトの 1.25 倍以下＝約 40 MiB）。だから画面と同じ大きさ（1920×1080）のバッファなら2つまで開ける（写しの余地は無くなる）。1つの絵は縦横 4096 まで。超えたら `pixel_open` が 0 を返し、物ごとに1回ログ（`print("@warn", …)` 相当）。止めない。
- **上限（1コマ・店ごと）**：文の最後に結果へ渡す差分（文の最後の差分と途中の写し）は、店ごと・1コマで合計 8,388,608 画素まで（印は数えない）。1コマの数え方は段階2の `frame_reader` と同じく `frame_key` の時刻で数え直し、同じ時刻に同じ物の鍵がもう一度動いたら（3.6 の採時し直し）、その物の前の分と入れ替える（増やさない）。超えた文は差分を結果に載せず（その文の `"pixels"` を描画リストから外し、書いた画素は見えない）、物ごとに1回ログ。`frame_key` が空なら時刻を空として数える。
- **run の結果への載せ方（3a と 3b の境目）**：
  - `finish()` は {pic 番号 → `hash`} の表と、{`hash` → {"image": 差分の `Image`, "mask": 印の `Image`, "w", "h"}} の表を返し、文の記憶を空にする。`hash` は差分と印の中身から作る（`hash(image.get_data())` などで、大きさも混ぜる）。同じ `hash` の写しは、大きさ（w,h）と中身のバイト数も同じときだけ1つにまとめる（32ビットの hash がたまたま重なっても別の絵を出さない）。
  - `ScriptControl.run` は Lua の結果を受けた後（`_finish_list` の中、`_plain_op` が `"pixels"`・`"readback"` の命令を残すようにする）、描画リストの各 `"pixels"` に `hash` を書き足し（`pic` は残してよい）、結果の Dictionary に `result["pixels"] = {hash → {"image", "mask", "w", "h"}}` を足す。画素の関数を使わなかった文には `"pixels"` の鍵を足さない（段階2と同じ結果）。誤りの文（`problem` が空でない）は `finish()` を呼んで捨て、`"pixels"` を足さない。
  - `Render.make_stage` は `result.pixels` を段の `script_draw.pixels` にそのまま入れ、`script_draw.store` に今の店を入れる（3b・3c）。`plan_of` が作る `plan` には `hash` だけが入り、`Image` は入らない。描き手が「前のコマと同じか」を比べる値（`cutscene_object_filter_chain.gd` の `sync` の `values` など）にも `Image` を入れず `hash` を使う（`Image` はコマごとに新しい物になるので、入れると毎コマ描き直しになる）。
  - 3a では `make_stage` を変えない。3a の試験は `run` の結果の `list` と `pixels` で確かめる。

### 3.5 描き手の仕事（GPU 側）

- `plan_of` に `"pixels"` と `"readback"` を足す（段階2の `_plan_load` などと同じ並び）。
- `"pixels"`：その時点のバッファの版（obj なら物の画像の今の参照）を読む新しい描く回を開き、まず今の版を敷き、その上に差分の絵を新しいシェーダー `shaders/cutscene_script_pixels.gdshader` で描く。シェーダーは印の絵が 0 の所は捨て（discard）、それ以外は差分の色をそのまま書く（`render_mode blend_disabled` で、透明度も含めて置き換え）。差分の絵と印の絵は、段の `script_draw.pixels[hash]` から取って `ImageTexture` にし、`hash` が前のコマと同じなら作り直さない（描き手ごとに覚え、今のコマで使わなかった `hash` の物は捨てる）。描画リストの比べ方（`UPDATE_ONCE` の判断）には Image ではなく `hash` を使う（3.4 の「run の結果への載せ方」）。差分の `ImageTexture` の大きさは 3.4 の1コマの上限で抑えられるので、段階2の子画面の画素の合計（33,554,432）には数えない。
- 試験のために、`cutscene_script_render.gd` に `static func pixel_texture_count() -> int`（今ある差分・印の `ImageTexture` の数。描き手が作ると増え、捨てると減る）を足す（3b）。
- frm への `"pixels"`：画面と同じ大きさの差分を、物の出力の、その時点までに描いた物の上に重ねる（置き換えは物の出力の中だけで、下の段は消せない。9章の判断4）。
- 読み戻しだけの文の段（3c）：段階2の `make_stage` は、frm に描かず物の画像も替えない文には段を作らない（`plan.final` が none のときも作らない）。描画リストに `"readback"` がある文は、それでも段を作り、最後の自動の描画として元の物をそのまま1回描く（見た目は変えず、読み戻しのためだけ）。
- `"readback"`：その時点のバッファの版を、`w × h`（物の画素、左上が原点）の描く回に描き（版がもうその大きさの描く回ならそのまま使う）、その回が描かれた後に CPU へ読む。読み方：`RenderingServer.texture_get_rd_texture` で得た絵を `RenderingDevice.texture_get_data_async` で待たずに読む。使えない描き方（互換の描画方式など）のときは、次のコマに `Texture2D.get_image()` で読む。どちらにしたかを報告に書く。読んだ物は RGBA8 に直して、段の `script_draw.store` の店の読み戻しの記憶に入れる。
- frm の読み戻し（3d）は、描き手が `show_pieces` で受け取る下の絵（canvas が段の項目の `before` として渡す、2h の子画面の絵）を、上と同じ読み方で読む。下の絵そのものは 2h の仕組みのまま（段の `script_draw.reads_frame` が真なら canvas が子画面を作る）。4.4。
- 読み戻しは店ごとに、描くコマ（`Engine.get_frames_drawn()` が同じ間）で 8 個・合計 8,388,608 画素まで（店が数える。static の枠にしない）。超えた分は読まず、物ごとに1回ログ。
- 物の元の絵（`{"gpu"}` の obj）は、段の入力（前のフィルタ効果までの絵、描画面の画素）を `basis` で物の画素の `obj.w × obj.h` に戻して読む（段階2の copybuffer("tmp","obj") と同じ道）。縮小して表示している物は細部が落ちる（おおよそ）。

### 3.6 止まった場面の描き直し

- 店は、読み戻しの記憶に新しく入れた物の `hash` が前と違う（または初めて入った）とき、「新しい読み戻しが届いた」印を立てる。印は店ごとなので、`Canvas` と `PreviewCanvas` が互いの採時し直しを起こすことはない（9章の判断10）。
- canvas は毎コマ（`_process`）自分の店の印を見て、再生中でなければ、今の時刻でもう1回採時する（`seek` と同じ道）。同じ時刻での採時し直しは続けて 3 回まで（読み戻しどうしが互いに変わり続ける文で止まらなくならないように）。時刻が変わったら数え直す。
- 再生中は何もしない（次のコマの採時が新しい読み戻しを使う。1コマ遅れ）。
- canvas に `func pixels_settled() -> bool` を足す（3c）：今のコマに、読み戻しを待っている物（`pixel_open` が 3 を返した物、または印が立って採時し直す前の物）が無ければ真。1コマだけを描いて使う道（今後の動画の書き出し・縮小絵・画素の試験）は、これが真になるまで同じ時刻で描き直してから使う（9章の判断9）。段階3ではこの関数を作るところまでで、書き出しの道は作らない。
- 画面なしの試験では読み戻しは起きない。試験は `Pixels.remember(物の鍵, 番号, image)` で既定の店の記憶に直接入れて確かめる。

### 3.7 重さの決まり（まとめ）

- 画素の関数を1回も呼ばない文は、段階2と同じ動き・同じ速さ（画素の係の記憶も Callable の呼び出しも作らない）。
- Lua の命令数の上限：画素の関数を初めて呼んだ文は、multiobject と同じく 7 回目（210万命令）まで許す（9章の判断5）。メモリ 8 MiB・文の大きさ 64 KiB は今のまま。
- 1画素あたりの命令数：`for` の1周で getpixel と putpixel を1回ずつ呼ぶ文（`local c,a = obj.getpixel(x,y); obj.putpixel(x,y,c,a)`）が、1画素あたり Lua の命令 90 以下で動くように、Lua 側の getpixel・putpixel の包み（引数の確かめ・型の切り替え）を短く書く。90 なら 150×150（22,500 画素）が 210万命令に収まる。200×200 は 1画素 52 命令以下でないと入らないので約束しない。3a で測った1画素あたりの命令数を報告に書く（測り方は担当が選んでよい。試験用に数える仕組みを足したら報告に書く）。
- 速さ：Callable を1画素ごとに呼ぶので、100×100 の getpixel→putpixel は Callable 約2万回になる。3a は Callable を直接呼ぶ作りで作り、作業PC（Windows）で 100×100 と 150×150 の時間を**測って報告することを主にする**（目安は 100×100 で 100 ミリ秒以内だが、合否にはしない）。
- 目安を大きく超えた（100×100 で 200 ミリ秒を超えた）ときは、3a の中で直さず architect に報告する。直し方の候補は「行の写し」（Lua が1行分の画素をまとめて受け取って読む。書くのは今どおり1画素ずつで、書いた行の写しは置き換えの合成のときだけ書いた値で直し、それ以外の合成では捨てて読み直す。外から見た動きは変えない）で、別の小段（3a2）として仕様書を足してから行う。
- 解放：画素の係の文ごとの記憶は `finish()` で必ず空にする（Lua が途中で誤りになっても `run` の終わりで呼ぶ）。差分の `ImageTexture` は段階2の `release()` で一緒に捨てる。
- メモリの目安（最悪の場合。画素の関数を使わない作品では 0）：文の記憶 約 40 MiB（文の間だけ、同時に1つ）、店ごとに 1コマの差分 約 40 MiB（印を含む。前のコマの分と重なる間は一時的に倍）と読み戻しの記憶 32 MiB、共有の `pixel_image` の記憶 32 MiB。合わせて canvas 1つで約 145 MiB（40＋40＋32＋32。差分が前のコマと重なる間は約 185 MiB）、エディターで `Canvas` と `PreviewCanvas` の両方が使うと約 215 MiB（40＋2×72＋32。重なる間は約 295 MiB）。ふつうの使い方（数百画素四方の物が数個）では数 MiB（9章の判断6）。

---

## 4. 関数ごとの決まり

### 4.1 pixeloption
`obj.pixeloption(名前, 値)`：1回の文の中だけ覚える（文ごとに既定に戻る）。知らない名前・値は何もしない。
- `"type"`：`"col"`（既定）・`"rgb"`・`"yc"`。
- `"get"`：`"object"`（既定）・`"framebuffer"`。`"obj"`・`"frm"` も同じ意味として受ける。
- `"put"`：同上。
- `"blend"`：値なし（nil）＝置き換え（既定）、0＝通常、1＝加算、2＝減算、3＝乗算。

### 4.2 getpixel・putpixel・copypixel
- 座標は読む先・書く先の左上が原点の画素。小数は切り捨て。範囲外の getpixel は透明の黒（下の型の0）、範囲外の putpixel・copypixel は何もしない。数でない引数は誤りにせず、同じ扱い。
- 読む先・書く先：obj は物の画像（今の版。幅・高さは `obj.w`・`obj.h` を切り捨てた値）。frm は画面（1920×1080、3d）。
- `getpixel(x, y[, 型])`：型を省くと pixeloption の type。
  - col：`色（0x000000〜0xffffff）, 不透明度（0〜1）`。
  - rgb：`r, g, b, a`（各 0〜255 の整数）。
  - yc：`y, cb, cr, a`。旧形式の範囲は**推測の目安**（AviUtl2 の説明書に数が無いため、昔の AviUtl の内部の形から推した値）：y は 0〜4096、cb・cr は −2048〜2048、a は 0〜4096（9章の判断8）。式（r・g・b は 0〜255）：y＝(0.299r＋0.587g＋0.114b)×4096/255、cb＝(−0.168736r−0.331264g＋0.5b)×4096/255、cr＝(0.5r−0.418688g−0.081312b)×4096/255、a＝不透明度×4096。整数に丸める。
  - 不透明度 0 の画素は、色も 0（黒）として返す。
- `getpixel()`：読む先の幅・高さ。`putpixel()`：書く先の幅・高さ。
- `putpixel(x, y, …)`：値の並びは pixeloption の type（型の引数は無い）。col：`色, 不透明度`（不透明度を省くと 1）。rgb：`r, g, b, a`（a を省くと 255）。yc：`y, cb, cr, a`（a を省くと 4096。上の式の逆で r・g・b に戻す）。範囲外の値は範囲に収める。
- `copypixel(先x, 先y, 元x, 元y)`：読む先の (元x, 元y) を、書く先の (先x, 先y) へ、pixeloption の blend で書く。
- 読む先・書く先がまだ開いていなければ、その場で `pixel_open` する（3.3）。開けなかった（0）ときは getpixel が 0 の並び、put・copy は何もしない。

### 4.3 書く時の合成（CPU）
下の値を D（差分に書いてあればその値、無ければ下地）、書く値を S、透明度を掛けていない 0〜1 の色と不透明度で：
- 置き換え：結果＝S（透明度も含めて）。
- 通常：結果の不透明度 a＝Sa＋Da×(1−Sa)、色＝(S×Sa＋D×Da×(1−Sa))／a（a＝0 なら透明の黒）。
- 加算：色＝D＋S×Sa、減算：色＝D−S×Sa、乗算：色＝D×(1−Sa＋S×Sa)。どれも 0〜1 に収め、不透明度は D のまま（おおよそ）。
- 下地が GPU にしか無く、まだ読み戻しが無いときの D は透明の黒（最初のコマだけ違う結果になる。おおよそ）。

### 4.4 読む先・書く先が frm のとき（3d）
- 読む：下の絵（2h）の読み戻し＋この文で frm に putpixel した差分。この文が frm に draw した物は入らない（おおよそ）。
- **下の絵の読み戻しは今の実装に無い**。2h の下の絵は GPU の子画面だけ（`cutscene_canvas.gd` の `_frame_readers`・`_sync_below_pictures`、1724 行付近〜）で、CPU へ読む道は無い。3d で新しく作る：
  - Lua：frm を開くとき（`pixel_open(1, …)` の前）に、段階2の load("framebuffer") と同じ `measure("frame", frame_key)` で下の絵を読む物の枠（`cutscene_script_assets.gd` の `frame_reader`、1コマ 4 個）を取る。取れなければ開けない（0）。同じ物が load("framebuffer") と画素の関数の両方で frm を読んでも枠は1つ（`frame_reader` は同じ時刻の同じ物には枠を増やさない）。枠が取れたら、結果の `reads_frame` を真にし、描画リストに `{"readback", buf = "frm", w = 1920, h = 1080}` を出す。`make_stage` は段の `reads_frame` を `plan` から取るので、`plan_of` も frm の `"readback"` を見たら `reads_frame` を真にする。
  - canvas：触らない見込み。段の `script_draw.reads_frame` が真なら、今の `_frame_readers` がその物を拾って下の絵の子画面を作り（`FRAME_READER_LIMIT` 4 個は Lua 側の枠と同じ数）、段の項目の `before` として描き手へ渡す（2h のまま）。読み戻しだけの文でも段ができるのは 3.5 の「読み戻しだけの文の段」（3c）による。拾えない場合が見つかったときだけ、`_frame_readers` の判定を直す範囲で canvas を触ってよい（報告に書く）。
  - 描き手（`cutscene_script_render.gd`）：frm の `"readback"` は、`show_pieces` で受け取った `before` の絵（下の絵）を 3.5 と同じ読み方で読み、店の読み戻しの記憶に入れる。下の絵が無い（`before` が null）ときは読まない（次のコマも透明のまま、3 を返し続ける）。
  - 下の絵の子画面ができるのは段が初めてできたコマなので、最初に読めるのは早くて2コマ後（止まった場面では 3.6 の採時し直しで落ち着く）。
- 書く：画面と同じ大きさの差分。文の最後と、frm に描く命令（draw・drawpoly）の前に出す（描く順番を守る）。下の段は消せない（9章の判断4）。

### 4.5 getpixeldata・putpixeldata
- `getpixeldata(対象[, 形式])`：対象は `"object"`・`"tempbuffer"`・`"cache:名前"`・`"framebuffer"`（短い名前 obj・tmp・frm も受ける）。形式は `"rgba"`（既定）・`"bgra"`。対象を開き（4.2 と同じ）、今の中身（下地＋差分）を写した札を作り、`札, 幅, 高さ` を返す。対象がまだ無い（tmp・cache を作っていない）・開けないときは `nil, 0, 0`。
- 札（9章の判断3）：Lua の小さな表で、中身は見えない（読もうとしても何も無い。`__metatable` で守る）。番号は Godot 側の写しを指す。1回の文の中だけ使える（`global` に入れても文字になるので次の文では使えない）。1回の文で 8 枚まで、写しの画素は 3.4 の合計の上限に数える。
- `putpixeldata(対象, 札, 幅, 高さ[, 形式])`：札がこの文で作った物でなければ false。幅・高さは札の大きさ以下に収める（大きい分は札の大きさにする）。形式が札を作った時の形式と違えば、赤と青を入れ替える（AviUtl2 で同じ画素の並びを違う形式として読んだのと同じ結果）。
  - obj・tmp・cache：その大きさの新しい中身にする（下地を札の写しにし、差分は無し）。描画リストには `"clear"`（その大きさ、透明）と `"pixels"`（全部の画素に印）を出す。obj なら `obj.w`・`obj.h` も替わる。true。
  - frm：幅・高さが画面と同じときだけ。全部の画素に印を付けた差分として出す（下の段は消せない）。違えば false。
- 札の中身を Lua から読み書きする関数は作らない（AviUtl2 でも外部の部品に渡すための物。外部の部品・require は作らない）。

### 4.6 段階2の関数との関係
- copybuffer(先, 元)：元が開いていれば、元の差分を出してから先の base を `{"copy", 元}` にし、`pixel_clone` する。開いていなければ、先の base を元の base の写しにする（元が `{"gpu"}` なら先も `{"gpu"}`）。
- multiobject：段階2は各回の後に物の画像（画像番号）を呼ぶ前の物へ戻す。画素も同じに戻す：各回の前に、obj の `pending` なら差分を出し、obj が開いていれば `pixel_clone(19, 0)` で今の中身を控え（番号 19 は控え用）、Lua の obj の `base`・`opened` も覚える。各回の後に、覚えた `base`・`opened` を戻し、開いていたなら `pixel_clone(0, 19)` で中身を戻す。pixeloption の値は戻さない。
- `<?…?>`（テキストの中の文）の中で画素の関数を呼んでも何もしない（0 の並びを返す）。

---

## 5. 小段の一覧

各小段は1つの PR。作業ブランチは `<担当の接頭辞>/2673-stage3<記号>`（例 `claude/2673-stage3a`）。起点は前の小段が入った本線（3a は段階2の 2j が入った本線）。どの小段も「既存の `cutscene_script_control_api.gd`・`cutscene_script_control_draw.gd`・`cutscene_script_s2_*.gd`・`cutscene_object_motion_effects.gd` が今どおり合格」を合格条件に含む。画素の試験は段階2と同じやり方（画面ありで、`Canvas` と `PreviewCanvas` の両方で、帯を出して数コマ待ち、画面の画素を読む。許す差は色の各成分 3／255、位置は ±2 画素）。読み込みに使う画像は試験の中で一時フォルダに作り、作品のフォルダ（`root`）をそこへ替える（素材をリポジトリに入れない）。画面なしの試験は、文の中で読んだ値を `obj.ox` などに入れて、`run` の結果で確かめる。

| 小段 | 中身 | 依存 |
|---|---|---|
| 3a | 画素の係、Lua の関数（pixeloption・getpixel・putpixel・copypixel）、CPU で作れる下地、合成、描画リストへの記録（画面なし） | 2j と 9章の答え |
| 3b | 描き手で `"pixels"` を描く（差分のシェーダー）、obj の書き換えが見える | 3a |
| 3c | 読み戻し（GPU にしか無い下地）、止まった場面の描き直し | 3b |
| 3d | フレームバッファを読む・書く | 3c |
| 3e | getpixeldata・putpixeldata、AviUtl2 の例の型の文の通し試験 | 3d |

### 3a 画素の係と Lua の関数（画面なし）
触るファイル：新しい `cutscene_script_pixels.gd`（と .uid）、`cutscene_script_control.gd`（Lua の関数、3.3 の追いかけ、Callable を渡す、`begin`・`finish`、命令数）、`cutscene_script_assets.gd`（`pixel_image`）、`cutscene_object_motion_effects.gd`（`context["script_order"]` を足す範囲だけ。関数の形は変えない。2章の「物の鍵」）、試験 `tests/cutscene_script_s3_pixels.gd`。
作ること：3.2〜3.4・3.7、4.1〜4.3、4.6。店（`Pixels.Store`）は既定の店だけ作る（読み戻しの記憶・1コマの枠を持つ。canvas ごとの店は 3c）。描画リストに `"pixels"`（`hash` 付き）・`"readback"` を記録し、`run` の結果に `pixels` を載せる（3.4 の「run の結果への載せ方」。この小段では描かない。描き手は知らない命令を飛ばすことを確かめる）。GPU にしか無い下地は、読み戻しの記憶に無ければ透明（3）。
**3a だけ入った状態では、画素の関数を使う文の見た目は変わらない**（書いた画素はまだ画面に出ない）。`make_stage` は 3b まで変えない。`plan_of` は `"pixels"` を飛ばすので、putpixel だけの文でも `obj_changed` が真になり `plan.final` は `{"kind":"input"}`（入力を1回描く段が1つ増える。見た目は同じ）。clearbuffer などの後に書いた文は書く前の絵のまま描かれる。3a の報告と PR の説明にこのことを明記する（作者が触って「効かない」と誤解しないように）。
合格の試験（画面なし）：
1. `obj.clearbuffer("obj",10,10,0xff0000); local c,a = obj.getpixel(5,5); obj.ox = c; obj.oy = a`：ox＝0xff0000、oy＝1。
2. 型：`pixeloption("type","rgb")` で 255,0,0,255。`getpixel(5,5,"yc")` で白（clearbuffer 0xffffff）が y≒4096、cb・cr≒0、a＝4096（±8）。
3. `putpixel(2,3,0x00ff00,0.5)` の直後の `getpixel(2,3)` が 0x00ff00, 0.5（±1/255）。範囲外の getpixel は 0,0、範囲外の putpixel で誤りにならない。`getpixel()` が 10,10。
4. 合成：赤の不透明の上に、置き換えで透明（a=0）→ a＝0。通常で青 a=0.5 → (127,0,128,255)±2。加算で 0x0000ff → (255,0,255)。減算で 0x800000 → (127,0,0)。乗算で 0x808080 → (128,0,0)（各 ±2）。
5. `copypixel(0,0,5,5)` の後の getpixel(0,0) が (5,5) の色。
6. 試験で作った 30×20 の PNG（左半分赤・右半分青）で `load("image","x.png")` の後 `getpixel(2,10)` が赤、`getpixel(27,10)` が青、`getpixel()` が 30,20。`load("figure","円",0xffffff,100)` の中心が白・(2,2) が透明。
7. GPU にしか無い下地（立ち絵の物で文の頭の getpixel）：記憶が空なら 0,0 で、結果の描画リストに `"readback"`（w・h が obj.w・obj.h）がある。`Pixels.remember(物の鍵,0,緑の画像)` の後に同じ文を動かすと緑。
8. 描画リストの順：`putpixel(…); obj.draw(0,100); putpixel(…); obj.draw(0,-100)` で pixels・draw・pixels・draw の順、`obj_changed` が真。putpixel だけの文でも末尾に pixels があり `obj_changed` が真。`clearbuffer("obj")` の前の書き込みは出さない（pixels が無い）。
9. 上限（1回の文）：`clearbuffer("obj",4096,4096)` の後の getpixel は 0（8,388,608 画素を超えるので開けない）で、ログが1回。2000×2000 の obj と同じ大きさの cache を開くと2つ目が開けない。差分を出すのが 17 回目以降は文の最後にまとめられる。1000×1000 の obj（下地と差分で 2,000,000）で「putpixel → draw」を 7 回くり返すと、6 回目まで pixels が出て（写し 6×1,000,000）、7 回目は写しが上限を超えるので出ず、文の最後にまとめられる（ログ1回）。「putpixel → draw → draw」の2つ目の draw の前の pixels は、写さずに1つ目と同じ `hash` になる。文の最後の pixels は写しの数に入らない。
10. 上限（1コマ）：同じ `frame_key` の時刻で、1500×1500 の obj に putpixel する物（物の鍵が別）を 4 つ動かすと、4 つ目の結果に `pixels` が無く（2,250,000×4＞8,388,608）、ログが1回。同じ物の鍵を同じ時刻でもう一度動かしても数は増えない（4 つ目より前の物を2回動かしても 4 つ目の結果は変わらない）。
11. 命令数：150×150 の全画素を getpixel・putpixel する文（3.7 の書き方）が誤りにならない（210万命令に上がる）。測った1画素あたりの命令数（90 以下）を報告に書く。画素の関数を使わない文は今どおり 30万で止まる。
12. 次の文では pixeloption が既定に戻る。画素の関数を呼ばない文では画素の係の記憶が作られない（数える関数で確かめる）。
13. 速さ：100×100 と 150×150 の全画素の getpixel→putpixel の時間を作業PC（Windows）で測って報告（測ることが合格条件。100×100 の目安 100 ミリ秒は合否にしない。200 ミリ秒を超えたら architect に報告、3.7）。
14. 物の鍵：同じ物に2つのスクリプト制御を付けると、物の鍵が `"<帯の id>#0"`・`"<帯の id>#1"` になる（読み戻しの記憶の鍵で確かめる）。context を渡さない `ScriptControl.apply(item, pose, 0.5, 2.0, 1)` でも画素の関数が動く（物の鍵 `""`）。

### 3b 差分を描く
触るファイル：`cutscene_script_render.gd`、新しい `shaders/cutscene_script_pixels.gdshader`（と .uid）（`make_stage` が `script_draw.pixels` を入れる、`plan_of` の `"pixels"`、描き手、`pixel_texture_count()`）、`cutscene_object_filter_chain.gd`（解放・再描画の呼び出しと、比べる値に `Image` を入れない範囲だけ）、試験 `tests/cutscene_script_s3_draw.gd`。`cutscene_script_control.gd` は触らない（結果への載せ方は 3a で済んでいる）。
作ること：3.5 の `"pixels"`（obj・tmp・cache。frm は 3d）、`ImageTexture` の使い回し、`hash` での比べ方。
合格の試験（画素。物は段階2と同じ、中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓）：
1. `obj.clearbuffer("obj",100,100,0xff0000)` の後、中央 20×20 を putpixel で緑：(800,400) が緑、(800+35,400) が赤。
2. 下の段に青い窓を置き、上の物で中央 20×20 を置き換えで透明に：(800,400) が青（穴が開く）。
3. `putpixel(緑); obj.draw(0,-150); putpixel(青); obj.draw(0,150)`：上の写しの中央が緑、下の写しの中央が青。
4. putpixel だけの文（draw なし）でも、書き換えた物が見える（最後の自動の描画）。
5. 同じ文のまま 10 コマ進めても、描き手の子画面の数（段階2の試験と同じ数え方）と `ScriptRender.pixel_texture_count()` が増えない。物を消すとすべて木から外れ、`pixel_texture_count()` が 0 に戻る。
6. 段階2の試験が変えずに合格（画素の関数を使わない文の見た目が変わらない）。

### 3c 読み戻しと止まった場面の描き直し
触るファイル：`cutscene_script_render.gd`、`cutscene_script_pixels.gd`、`cutscene_script_control.gd`、`cutscene_object_filter_chain.gd`、`cutscene_object_motion_effects.gd`（物の鍵の続きが要るときだけ。関数の形は変えない）、`cutscene_canvas.gd`（自分の店を持つ、`Cuts.sample` の前後の `Pixels.use`、3.6 の採時し直し、`pixels_settled()`、`present()` で店を空にする）、試験 `tests/cutscene_script_s3_readback.gd`。`cutscene_preview_canvas.gd` は触らない（`cutscene_canvas.gd` を継ぐので自分の店を持つ）。
作ること：3.5 の `"readback"` と「読み戻しだけの文の段」、3.4 の「店の受け渡し」（canvas ごとの店）、3.6。
合格の試験（画素。止まった場面で、帯を出してから数コマ待つ）：
1. 青い窓の物で `local c = obj.getpixel(obj.w/2, obj.h/2); obj.clearbuffer("obj",50,50,c)`：落ち着いた後、物の中心に 50×50 の青。
2. スクリプト制御の前に色調補正（赤くする）を付けると、読んだ色が補正後の色。
3. `obj.load("text","A")` の後に全画素を調べて白い画素の数を数え、その数を `obj.ox` に入れる：落ち着いた後、白い画素が 1 個以上（ox で確かめる）。
4. tmp に draw してから `load("tempbuffer")` し getpixel：描いた窓の色が読める。
5. 落ち着くまでの同じ時刻の採時し直しが 3 回以下。読み戻しが変わり続ける文（読んだ値で次の値を変える）でも止まらない。
6. 物を横に動かしながら再生しても（2 コマ目以降）、読んだ色が変わらない（物の画素で読むため）。
7. 読み戻しを使う物を 10 個置くと、9 個目以降は読まずにログが1回。落ちない。
8. `present()` の後に記憶が空（数える関数）。
9. 粒の型の文（物の絵を 20 画素おきに getpixel し、その色の小さな円を `load("figure")`＋`draw` で描く）：落ち着いた後、窓の色の円が格子の位置に見える。
10. `Canvas` と `PreviewCanvas` に同じ作品を出し、別の時刻（例 0.5 秒と 1.5 秒、物の色が時刻で変わる作品）に止める：それぞれが自分の時刻の色を読む。片方の店に読み戻しが入っても、もう片方の採時し直しの回数は増えない。
11. 読み戻しだけの文（`local c = obj.getpixel(1,1); obj.ox = 0`、draw も画像の差し替えも無し）でも読み戻しが起き、物の見た目は段階2と同じ。
12. `pixels_settled()`：帯を出した直後のコマでは偽、落ち着いた後は真。画素の関数を使わない作品ではいつも真。

### 3d フレームバッファ
触るファイル：`cutscene_script_render.gd`（下の絵 `before` の読み戻し、frm の `"pixels"`）、`cutscene_script_pixels.gd`、`cutscene_script_control.gd`（frm を開く前の枠取り、`reads_frame`）、`cutscene_canvas.gd`（触らない見込み。4.4 のとおり `_frame_readers` が拾えない場合の判定の直しだけ）、試験 `tests/cutscene_script_s3_frame.gd`、`tests/cutscene_script_s3_pixels.gd`（「frm は 3d まで何もしない」の古い期待を直す1か所だけ。2026-12-21 追記）。
作ること：4.4（下の絵の CPU への読み戻しは今の実装に無いので、ここで新しく作る）。
合格の試験（画素。下の段に青い窓、上の段にスクリプトの物）：
1. `pixeloption("get","framebuffer"); local c = obj.getpixel(800,400); obj.clearbuffer("obj",50,50,c)`：落ち着いた後、物の中心に 50×50 の青。`getpixel()` が 1920,1080。
2. `pixeloption("put","framebuffer")` で (100,100) から 20×20 を赤：物の範囲の外でも画面のそこが赤。
3. frm への置き換えで透明を書いても、下の青い窓は消えない。
4. `putpixel(frm に赤); obj.draw()` で、物を描いた所では物が赤の上に見える（順番）。
5. 下の絵を読む物の枠（1コマ 4 個）を段階2の load("framebuffer") と共有し、超えたら開けない（0）。同じ物が load("framebuffer") と getpixel（frm）の両方を使っても枠は1つ。
6. getpixel（frm）だけを使い、draw も画像の差し替えもしない文でも、下の絵の子画面ができて読める（落ち着いた後）。

### 3e 受け渡し札と通しの試験
触るファイル：`cutscene_script_pixels.gd`、`cutscene_script_control.gd`、`cutscene_script_render.gd`（必要な範囲）、試験 `tests/cutscene_script_s3_data.gd`。
作ること：4.5。
合格の試験：
1. （画面なし）`local d,w,h = obj.getpixeldata("object")` で w・h が obj の大きさ、`type(d)` が "table"、`d[1]` が nil。tmp を作っていない `getpixeldata("tempbuffer")` は nil,0,0。
2. （画素）赤い clearbuffer の obj から札を作り、`putpixeldata("tempbuffer",d,w,h)`・`load("tempbuffer")`・`draw(0,150)`：下に赤い写し。
3. （画素）`getpixeldata("object","rgba")` → `putpixeldata("object",d,w,h,"bgra")`：赤が青になる。
4. `putpixeldata("framebuffer",d,100,100)` は false。自分で作った表 `{}` を渡すと false。札 9 枚目は nil。
5. 通しの試験（画素）：AviUtl2 の説明書の書き方に沿った短い文を3つ（例：全画素の明るさを反転する putpixel の文、copypixel で横に 10 画素ずらす文、getpixeldata→putpixeldata で写す文）を、文を変えずに貼って動かし、期待の色が出る。

---

## 6. 試験の動かし方
- 画面なし：`<console.exe> --headless --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 画素の試験（画面あり）：`<console.exe> --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 報告には、試験ごとの合格・不合格の数と、不合格の抜粋だけを書く。Windows の作業PCで動かした結果を必ず入れる。

## 7. 報告に書くこと（小段ごと）
変えたファイル、`tools/check_scope.py` の結果、試験の結果、AviUtl2 と違う所（「おおよそ」で近い形にした所）の一覧、Callable を Lua から1画素ずつ呼んだ時の速さと1画素あたりの命令数（3a）、「3a だけでは画素の関数を使う文の見た目が変わらない」こと（3a）、読み戻しに使った読み方（3c：待たずに読む／`get_image()`）、上限で止めた所、次の小段への申し送り。

## 8. 独立レビューで見ること
- Lua の中に画素を持っていないこと（画素は画素の係だけ。Lua のメモリ上限を画素で使わない）。
- 画素の関数を使わない文の動き・速さ・描画リストが段階2と同じこと。
- 画素の係の文ごとの記憶が、誤りの文でも必ず空になること。読み戻しの記憶・`ImageTexture` が増え続けないこと。
- 止まった場面の採時し直しが上限で止まること（同じ時刻で 3 回まで）。
- 読み戻しの記憶と「届いた」印が canvas ごとの店にあり、`Canvas` と `PreviewCanvas` で共有していないこと（static の表で持っていないこと）。
- 描き手の比べる値・`plan` に `Image` が入っていないこと（`hash` だけ）。
- 文の途中の差分の写し・1コマの差分が上限に数えられていること。
- `_one`・`ScriptControl.apply` の形が変わっていないこと（変えたなら末尾の既定値付きの引数だけ）。
- ファイルを読む所が段階2の `resolve` を通っていること（`pixel_image`）。
- 既存の試験を変えていないこと。

---

## 9. 作者に決めてほしいこと（選択肢・理由・おすすめ）

決定（作者 2026-12-21）：10点ともおすすめの A（図 ui/aviutl-stage3-pixel-decisions.png）。

**まだ決まっていない。答えが出たらここに「決定（作者 日付）」を書く。**

1. **作り方**（3.1 の表）
   - A（おすすめ）：CPU の差分＋読み戻し。書く関数はいつも同じコマで正しく、物の絵を読む時だけ1コマ遅れる。
   - B：全部 GPU で描いて読み戻す。作りは小さいが、書いた直後に読むと古い値になり、壊れる文が多い。
   - C：CPU で描画リストを全部描き直す。描く物を2通り作って保つことになり、大きく重い。
2. **物の元の絵・文字・下の絵など「GPU にしか無い絵」を読む時の遅れ**
   - A（おすすめ）：1コマ遅れを許す。止まった場面では、読み戻しが届いたらもう一度計算し直して正しい絵にする。理由：画面が引っかからない。物の絵が変わらなければ、動いていても色は同じ。
   - B：その場で GPU の描画を待って読む。いつも正しいが、読むたびに画面が止まり、重い場面でカクつく。
3. **getpixeldata の返す物の形**
   - A（おすすめ）：中身の見えない「受け渡し札」。putpixeldata に渡すだけ。理由：AviUtl2 でもこの値は外部の部品（DLL）に渡すための物で、普通の Lua の文は中を読まない。軽い。
   - B：Lua の表（画素ごとの数）。Lua から読めるが、Lua のメモリ上限（8 MiB）に収まらず、400×400 ほどで足りなくなる。
   - C：文字列（4バイトずつ）。B より軽いが、Godot との間で文字の変換が壊れないかの確かめが要る。
4. **フレームバッファ（画面）への putpixel**
   - A（おすすめ）：物の出力の上に重ねる。下の段の物は消せない（透明を書いても下は見えたまま）。理由：段階2の clearbuffer("frm") と同じ考えで、作りが単純。
   - B：下の段の絵の写し（1コマ遅れ）で物の出力を覆い、その上で書き換える。消すことはできるが、下の段が動くと1コマ遅れた絵が見える。
5. **Lua の命令数の上限**（画素を1つずつ調べる文は命令を多く使う）
   - A（おすすめ）：画素の関数を使う文だけ、multiobject と同じ 210万命令まで上げる。1画素あたり約 90 命令の見込みで、150×150 くらいの全画素を調べる文が動く（3.7）。
   - B：30万のまま。55×55 くらいまで。
   - C：1000万まで上げる。330×330 くらいまで調べられるが、文によっては1コマに何秒もかかり画面が止まる。
6. **画素の関数で扱える絵の大きさ**
   - A（おすすめ）：1回の文で合計 8,388,608 画素（画面と同じ大きさの絵なら、書き換えの記録も含めて2枚まで）、1枚は縦横 4096 まで。1コマに残す差分も canvas ごとに 8,388,608 画素まで。読み戻しの記憶は canvas ごとに 32 MiB、読み込んだ画像の記憶は共有で 32 MiB。最悪の場合のメモリは canvas 1つで約 145 MiB、エディターで2つの画面が両方使うと約 215 MiB（3.7。前のコマの差分と重なる一瞬はさらに増える）。理由：画面いっぱいの背景の物でも画素の関数が使える。最悪の数は大きいが、画面いっぱいの絵を何枚も画素で書き換えたときだけで、ふつうの使い方（数百画素四方の物が数個）では数 MiB。段階2の描き手の子画面の上限（canvas ごとに 128 MiB 相当）と同じくらいの考え方。
   - B：全部半分（1回の文・1コマ 4,194,304 画素、読み戻し・画像の記憶 16 MiB ずつ）。最悪でも canvas 1つで約 75 MiB・2つで約 110 MiB に収まるが、画面と同じ大きさの絵は書き換えの記録を含めて1枚しか扱えない（画面全体を書く frm の putpixel は1つの文で1つ、写しは取れない）。
7. **立ち絵・図形の物の「元の絵」の読み方**
   - A（おすすめ）：どの物も、前のフィルタ効果まで掛かった絵を読み戻して読む（1コマ遅れ）。理由：AviUtl2 と同じく効果の後の絵を読め、物の種類ごとの違いが無い。
   - B：立ち絵・コマ送りで、前にフィルタ効果が無いときだけ、元のファイルから同じコマで読む。最初のコマから正しいが、物の種類と効果の有無で動きが変わり、分かりにくい。
8. **"yc"（旧形式の色）の数の範囲**
   - A（おすすめ）：昔の AviUtl の形に近い範囲（明るさ 0〜4096、色差 −2048〜2048、不透明度 0〜4096）。この数は**推測の目安**（AviUtl2 の説明書に範囲の数が書かれていないので、昔の AviUtl の内部の形から推した）。理由：古い文をそのまま貼って動く見込みが高い。違うと分かったら、作者の確認のうえで数だけ直す。
   - B：0〜255 の範囲にそろえる。分かりやすいが、古い文の計算がずれる。

9. **1コマ遅れの読み戻しで、1コマだけ描く使い方の最初のコマが透明になる件**（今後の動画の書き出し、縮小絵、1コマだけの採時。判断2が A のとき）
   - A（おすすめ）：canvas に「読み戻しが落ち着いたか」を答える関数（`pixels_settled()`）を作り、1コマだけを描いて使う側は、それが真になるまで同じコマを描き直してから使う（止まった場面の描き直しと同じ。最大 3 回なので数コマ待つだけ）。段階3では関数を作るところまで（書き出しはまだ無いので、作るときにこれを使う決まりにする）。理由：作りが小さく、出した絵は正しい。再生中に最初のコマだけ透明になるのは残る（1コマなので目立ちにくい）。
   - B：書き出しのときだけ、その場で GPU を待って読む（判断2の B を書き出しだけに使う）。待つ作りを別に持つことになり、書き出しの道が複雑になる。
   - C：何もしない。書き出しや縮小絵で、画素の関数で物の絵を読む文の最初のコマが透明のまま出る。
10. **`Canvas` と `PreviewCanvas` の読み戻しの記憶の分け方**（エディターでは2つの画面が同じ作品を別の時刻で描くことがある。記憶を1つにすると、同じ物の鍵で互いに上書きし合い、片方の読み戻しがもう片方の採時し直しを起こす）
   - A（おすすめ）：canvas ごとに記憶の入れ物（店）を持つ。canvas は採時の直前に「今はこの店」と知らせ、直後に外す。描き手は段に入っている店へ読み戻しを入れる。理由：`cutscene_sample.gd`（採時の部品）の形を変えずに済み、canvas を消せば記憶も一緒に消える。段階2の 2i で段の表を static にしない形にした前例（作品を `context["shot"]` で渡す）と同じく、共有の表を作らない。
   - B：2i と同じく引数で渡す（`Cuts.sample` → `Moves.apply` → `context`）。「今はこの店」という一時の印も要らず一番きれいだが、`cutscene_sample.gd` と `sample` の形を変えるので、段階3の scope に `cutscene_sample.gd` を足す必要がある。
   - C：記憶は1つ（static）のまま、鍵に canvas の番号を入れる。記憶は分かれるが、canvas を消したときの後片付けが別に要り、上限も2つの画面で取り合いになる。
   - 補足：読み込んだ画像の記憶（`pixel_image`）はファイルの中身なので共有のまま。段階2の「下の絵を読む物の枠」（`frame_reader`、static）は時刻で数え直すため、2つの画面が別の時刻を交互に描くと毎回数え直しになる。これは段階2からの動きで、段階3では変えない。

用語の補足：
- CPU と GPU：CPU はふつうの計算をする部品、GPU は絵を描く専用の部品。GPU は速く描けるが、描いた絵を CPU から読むには待ち時間がかかる。
- 読み戻し：GPU が描いた絵を CPU で読める形にすること。待たずに読むと、次のコマで使えるようになる。
- 1コマ遅れ：1つ前のコマの絵が見えてしまうこと。止まった場面では見た目は同じ。
- 差分：書き換えた所だけを記録した絵。元の絵の上に重ねて使う。
- マスク（印）：絵のどこを書き換えたかを表す白黒の絵。
- Callable：Godot の関数を、ほかの所（ここでは Lua）から呼べる形にした物。
