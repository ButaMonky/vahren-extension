# #2673 段階4：スクリプト制御の obj.effect（フィルタ効果を呼ぶ）をそろえる

親 Issue：#2673（AviUtl2 のスクリプト関数を全部そろえる）。作者決定（2026-12-20）：AviUtl2 のスクリプトの中身を貼れば大体動く形にする。完全一致は求めない（「おおよそ同じ機能があればよい」。乱数や細かい画素の差を解析して合わせることはしない）。
前提：段階3（`ISSUE-2673-stage3-pixel.md`、3a〜3e）が本線に入っていること。土台は段階2の描画リスト（3.2）・版と描く回（3.3）・段階2の判断5A（「load → effect → draw の順番は段階4で作る。段階2では effect の位置を記録だけ」）、段階3の画素の係と読み戻し（3.3〜3.6）。

AviUtl2 本体・説明書・解析資料の文章やコードはリポジトリに入れない。以下は説明書（lua.txt の obj.effect の所）と、AviUtl2 に付いている設定ファイル（effect.conf の旧スクリプト用の読み替え）を読んで、こちらの言葉で書いた仕様。読み替えは「古い名前 → 新しい名前」の対応表として持つ（設定ファイルの文章は写さない）。効果の名前と項目の名前は、すでに `cutscene_filter_fields.gd` が AviUtl2 2.1.21a と同じ名前で持っている。

この仕様書は段階4の全体の設計と、1つずつ PR にする小段（4a〜4e）を書く。小段は上から順に1つずつ進める（同じファイルを触るので並べて動かさない）。担当・作業ブランチ・PR は小段ごとに #228 に記録する。
**9章の判断（作者に決めてほしいこと、12 個）の答えが出るまで、4a に取りかからない。** 以下の本文は、9章がすべておすすめ（A）になった場合の書き方。違う答えになったら、architect がこの仕様書を直してから渡す。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage4-effect.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_effects.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_render.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_filter_chain.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_pixels.gd
allow: prototypes/09_strategy/tests/cutscene_script_s4_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s4_*.gd.uid
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_filter_fields.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_filter_objects.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_motion_effects.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_object_alpha_effects.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_api.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_draw.gd
deny: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
deny: prototypes/09_strategy/tests/cutscene_script_s3_*.gd
deny: prototypes/09_strategy/tests/cutscene_object_motion_effects.gd
```

上の scope は段階4全体の合計。各小段の PR では、その小段の「触るファイル」にあるものだけを変える（独立レビューで確かめる）。
- `cutscene_object_filter_chain.gd`：4a（`grown_rect` を static に出す）、4c（`stage_count` を足す）、4d（Drawer へ `chain_script`・`loader` を渡す）だけ。
- `cutscene_script_render.gd`：4b（`"effect"` の素通し）、4c（計画と重さの数え方。GPU の作りは変えない）、4d（入れ子・解放）、4e（直しが要る所）だけ。
- `cutscene_script_pixels.gd`：4e で要るときだけ。

触らない：保存形式（作品 JSON の形、`cutscene_filter_fields.gd` の名前・範囲・既定値）、右パネル（段階5）、`cutscene_editor.gd`、`cutscene_canvas.gd`、`cutscene_sample.gd`、動きの効果・透明度の効果の式（`cutscene_object_motion_effects.gd`・`cutscene_object_alpha_effects.gd` は読んで呼ぶだけ）、帯に付けたフィルタ効果の見た目（物の効果の並びの描き方を変えない）、setanchor（段階5）、getaudio・pixelshader・computeshader・require（段階6）、フィルタオブジェクト用の `--filter`（別 Issue）。既存の試験 `cutscene_script_control_api.gd`・`cutscene_script_control_draw.gd`・`cutscene_script_s2_*.gd`・`cutscene_script_s3_*.gd`・`cutscene_object_motion_effects.gd` は変えずに合格させる。

---

## 1. 段階4の範囲

| 関数 | 段階4でやること |
|---|---|
| `obj.effect(名前, 項目名, 値, …)` | AviUtl2 の効果の名前と項目名で、この作品の同じ効果を呼ぶ。描く途中で呼んだ効果は、その位置の物の画像に掛ける（load → effect → draw の順番を守る）。動きの効果（座標・拡大率など）は obj の値を変える |
| `obj.effect()`（引数なし） | 今どおり（後のフィルタ効果を、描く前へ移す印）。変えない |

AviUtl2 の obj.effect は「物の画像（obj）」にだけ掛かる。tmp・cache に掛けたいときは、AviUtl2 と同じく `load("tempbuffer")` などで obj にしてから呼ぶ（この作品も同じ。tmp・cache・frm に直接掛ける道は作らない）。
どの種類の物のスクリプト制御で使えるかは 9章の判断11。

---

## 2. 用語（この仕様書での意味）

段階2・3の用語（物の画像・frm・tmp・cache・描画リスト・描く回・版・読み戻し・小段）はそのまま使う。足す言葉：
- **フィルタ効果の部品**：今の `cutscene_object_filter_chain.gd`（以下「効果の鎖」）。帯に付けたフィルタ効果を、子画面（SubViewport）を入れ子につないで上から順に掛ける部品。
- **前置きの effect**：文の頭から見て、描画リストにまだ effect 以外の命令が1つも無く、画素の関数もまだ使っておらず、multiobject の中でもない時に呼んだ effect。物の元の絵にそのまま掛かる。
- **途中の effect**：前置きでない effect。描画リストのその位置の物の画像に掛ける。
- **効果の種類**（4.1）：絵の効果（画素を変える）、動きの効果（obj の値を変える）、写しの効果（物の写し・破片・立体を画面の位置に描く）、無い効果（この作品に無い・スクリプトから呼べない）。
- **効果の段の数**（stages）：効果の鎖がその効果1つのために `_build` で作る子画面の数（ぼかしは2、発光は4など）。鎖の一番外の子画面（`root`）も、その中の1つとして数える。鎖に渡す元の子画面（効果の回の子画面）は数えない（重さは「1＋段の数」と数える。3.7）。
- **時間で動く効果**（`TIMED`）：効果の鎖が、物の時刻（`_age`・`_span`）を読んで描き方を変える絵の効果。ラスター・波紋・ワイプ・ノイズ・ノイズ(仮想バッファ)・揺らぎ（4c の試験で漏れが無いことを確かめる）。
- **旧動作の保持**（4b〜4c の間だけ）：途中の絵の効果を、描画リストに記録するのに加えて、段階3までと同じく `effects`（物の効果の並び）にも入れておくこと。4d で外す（3.4）。

---

## 3. 作り方の設計

### 3.1 今の動きと、変えるところ

今（段階1〜3）は、obj.effect を呼ぶと、その効果は**文の中のどこで呼んでも**「スクリプト制御の段の前」に入る（`ScriptControl.apply` が `effects` を帯の効果と同じ形にして、物の効果の並びのこの位置に足す）。だから：
- `obj.effect("ぼかし", …)` だけの文、`effect → draw` の文は正しく見える。
- `draw → effect → draw`（1つ目の写しにも効果が掛かってしまう）、`load → effect → draw`（読み込んだ絵ではなく元の物に掛かり、読み込んだ絵には掛からない）は違って見える。
- 動きの効果（座標・拡大率・回転・透明度など）は、効果の鎖では描けないので何も起きない。
- 色（0xff0000 などの数）や選択肢の番号を渡すと、文字にそのまま直してしまい効かない。
- ファイルを指す項目（パターン画像・画像）に渡した文字は、段階2の `resolve` を通らずにそのまま入る（作品のフォルダの外の名前も入ってしまう）。

段階4で変えること：
1. 名前と項目の読み替えを1か所（新しい `cutscene_script_effects.gd`）にまとめ、色・選択肢・古い項目名・ファイルの確かめも行う（4.2・4.3）。
2. 前置きの effect は今の道のまま（物の効果の並びへ）。途中の effect は描画リストの `"effect"` の命令にし、描き手がその位置で掛ける（9章の判断1・2）。
3. 動きの効果は Lua の obj の値にその場で足す（9章の判断5）。
4. 効果で広がった・狭まった大きさを obj.w・obj.h に入れる（9章の判断6・12）。

**途中の effect の切り替えの順番（退行させないため）**：4b は Lua の道の分け方と記録だけを作り、描き手はまだ途中の effect を掛けない。このため 4b〜4c の間は「旧動作の保持」として、途中の絵の効果を `effects` にも入れて、段階3までと同じく物全体に掛ける（見た目は段階3と同じ）。4d で描き手が途中の effect を掛けるようになるのと同じ PR で、`effects` に入れるのをやめる。

### 3.2 途中の effect を GPU で掛ける道（選択肢）

| 道 | 中身 | 長所 | 短所 |
|---|---|---|---|
| **A（おすすめ）効果の鎖を描き手の中で入れ子に使う** | 描き手（`cutscene_script_render.gd`）の描く回の1つを「効果の回」にする。その回の子画面に、その時点の物の画像を広がる分の余白付きで描き、その子画面を源（source）にして、新しく作った効果の鎖を1本つなぐ。鎖の出力の絵が、新しい物の画像の版になる | 帯に付けた効果と同じ見た目の効果が、今描ける約50種すべてそのまま使える。効果の式を2通り持たなくてよい | 1つの効果で子画面が数枚（最大6枚程度）増える。効果の鎖を描き手の中で使うための、子画面の入れ子のつなぎ方の作業が要る |
| B スクリプト用に効果のシェーダーを別に書く | 描く回の中で、色調補正・ぼかしなど数種だけを専用のシェーダーで掛ける | 軽い・小さい | 帯の効果と見た目がずれる。種類が少なく、増やすたびに同じ効果を2回作る |
| C 途中でも掛けない（今のまま） | 段階2の判断5の記録のまま、効果は段の前 | 作業なし | load → effect → draw が効かないまま |

以下は A の場合の設計。

### 3.3 全体の流れ

1. **Lua（採時・画面なし）**：`obj.effect(名前, …)` は、Godot の関数 `effect_of`（Callable、段階2の測る道具と同じ渡し方）を呼び、効果の種類と、掛けた後の大きさ（絵の効果）または obj の値の変わり方（動きの効果）を受け取る（3.4）。
2. **前置きの絵の効果・写しの効果**：今どおり `effects` に入れる（`ScriptControl.apply` が物の効果の並びに足す。今の速い道）。描画リストには入れない（段階2で入れていた記録だけの `"effect"` は、前置きの分は入れない）。
3. **途中の絵の効果**：描画リストに `{op = "effect", …}`（3.4）を足し、物の画像を新しい番号にする（段階2の `replace_image()` と同じ）。4b〜4c の間は `effects` にも入れる（旧動作の保持。3.1）。
4. **動きの効果**：obj の値（ox・oy・oz・rx・ry・rz・zoom・alpha・sx・sy）にその場で足す・掛ける。描画リストにも `effects` にも入れない。
5. **描く（GPU）**：描き手は `"effect"` の命令を「効果の回」にして、効果の鎖で掛ける（3.6。4c で計画、4d で描く）。

### 3.4 Lua 側（`cutscene_script_control.gd`）

`o.effect(name, ...)` を次のように作り直す：
- `name` が nil：今どおり `effect_all = true`。
- テキストの中の文（`<?…?>`）では何もしない（今と同じ）。
- 呼べる回数は 1回の文で 16 回（前置き・途中・動き・無い効果の合計。今の `EFFECT_LIMIT` と同じ数）。17 回目からは何もせず、物ごとに1回ログ。
- 引数を `call = {名前, 項目名, 値, …}` にまとめる（数・文字・真偽以外の値は `""`。nil も `""` にして、表に穴を空けない）。そして `effect_of(call, obj.w, obj.h, obj.time, obj.totaltime, 種, obj.ox, obj.oy, 途中なら1・前置きなら0)` を呼ぶ（最後の引数は 3.7 の重さの断りに使う。前置きの見分け方は下）。
- **Godot 側の受け方**（段階2の `Assets.measure` と同じ形）：Lua の表は、Godot には配列で届くことも、1 から始まる番号を鍵にした辞書で届くこともある。だから `lua_effect` の `call` は `Variant` で受け、`Assets._arguments(call)`（配列ならそのまま、辞書なら鍵を並べ替えて値を並べる）で配列にしてから使う。数も Lua からは小数で届くので、w・h なども `float` で受けて中で `floori` する（3.5 の型）。
- **戻り値の形**：Godot は `Dictionary` を返す。Lua の表として `m.kind`・`m.w` のように読めることを、**4b の最初の試験（試験0）で確かめる**。読めなかったとき（辞書が表にならない・鍵が文字で引けない）は、決まった順の配列 `[種類, w, h, skip, ox, oy, oz, rx, ry, rz, zoom, alpha, sx, sy]`（使わない所は 0）に切り替え、Lua はその番号で読む。どちらにしたかを 4b の報告に書く。以下は辞書が読めた場合の書き方：
  - `{kind = "picture", w = 新しい幅, h = 新しい高さ}`：絵の効果。`skip = true` が付いていたら、大きさの上限（3.7）を超えたので掛けない（物ごとに1回ログ。4.5）。
  - `{kind = "copy"}`：写しの効果。
  - `{kind = "pose", ox, oy, oz, rx, ry, rz, zoom, alpha, sx, sy}`：動きの効果。ox〜rz は足す量、zoom・alpha・sx・sy は掛ける倍率。
  - `{kind = "none"}`：無い効果（名前を知らない・スクリプトから呼べない）。
- 種類ごとの扱い：
  - pose：`obj.ox = obj.ox + ox` …、`obj.zoom = obj.zoom * zoom`、`obj.alpha = obj.alpha * alpha`、`obj.sx`・`obj.sy` も掛ける。前置きか途中かは問わない。
  - none：何もしない。名前ごと・物ごとに1回ログ（`print("@warn", …)` 相当）。止めない。
  - picture・copy で前置き：`effects` に `call` を足す。picture なら `obj.w`・`obj.h` を戻り値の w・h にする。
  - copy で途中：何もしない。物ごとに1回ログ（9章の判断4）。
  - picture で途中：
    1. obj に書いた画素の差分があれば先に出す（段階3の 3.3「バッファを読む命令」と同じ。`px_flush(0)`）。
    2. 描画リストに `{op = "effect", call = call, prev = 今の画像番号, img = replace_image(), w = 新しい幅, h = 新しい高さ, w0 = 前の幅, h0 = 前の高さ, t = obj.time, len = obj.totaltime}` を足す（`replace_image()` が `obj_changed` を真にするので、draw の無い文でも最後の自動の描画で効果の掛かった絵が見える）。
    3. 画素の係の obj の下地を `{"gpu"}` にし、開いていた物を捨てる（段階3の 3.3「中身を丸ごと置き換える命令」と同じ扱い。`px_reset(0, {"gpu"})`）。
    4. `obj.w`・`obj.h` を新しい大きさにする。`obj.cx`・`obj.cy` は変えない（大きさは中心を保って変わるので。4.5）。
    5. **4b〜4c の間だけ**：`effects` にも `call` を足す（旧動作の保持。3.1）。4d でこの手順を消す。
- 前置きかどうかは、Lua が「描画リストの命令の数が 0」「画素の関数を使っていない（段階3の `pany` が偽）」「multiobject の中でない」の3つで見分ける。
- multiobject の中の effect は途中の effect。multiobject は各回の後に obj.w・obj.h を呼ぶ前の値へ戻す（段階2g の今の作り）ので、効果で変わった大きさも戻る（4b の試験で確かめる）。
- `effect_of` は Lua の箱（VM）を作る時に1回、`push_variant("effect_of", Callable(ScriptEffects, "lua_effect"))` で渡す（段階2の `asset_measure`・段階3の画素の関数と同じ渡し方）。

`ScriptControl.apply` と `effect_item(call)`：
- `effect_item` は**名前・引数・戻り値の形（`static func effect_item(call: Array) -> Dictionary`）を残す**（`apply` と既存の試験 `cutscene_script_control_draw.gd` の `_items` が呼ぶため）。中身は `return ScriptEffects.item_of(call)` の1行にする。既存の試験がそのまま通ること。
- `apply` は今どおり `effects` の各 `call` を `effect_item` で帯の効果の形にして並びに足す（Lua が入れる物を選ぶので、apply 側で種類を見分け直さなくてよい。ただし `item_of` が空を返した物は足さない）。

`_finish_list`（描画リストを整える所）：
- `"effect"` の命令を残し、`call` から `item = ScriptEffects.item_of(call)` を作って書き足す（`call` は消してよい）。`item` が空なら、その命令を `{op = "effect", prev, img, w0, h0}` の「素通し」にする（描き手は前の画像をそのまま新しい番号にする）。
- **t・len は時間で動く効果だけに残す**：`ScriptEffects.timed(item)` が偽なら `t = 0`・`len = 0` にする。描画リストは描き手の比べる値（`UPDATE_ONCE` の判断）になるので、止まった効果（ぼかしなど）の命令に毎コマ変わる時刻が入ると、毎コマ作り直しになるため。
- 段の数（stages）は描画リストに入れない（描き手が計画の時に `ScriptEffects.stage_count(item)` で出す。4c）。
- 描画リストの比べ方に使う値には `Image` を入れない（段階3と同じ）。`item` は数と文字だけなのでそのまま入れてよい。

### 3.5 新しい部品 `cutscene_script_effects.gd`（対応表の係）

画面なしで動く static の関数だけの部品。中身：
- `const PICTURE`・`const POSE`・`const COPY`・`const NONE`：4.1 の表の名前の並び。
- `const OLD_NAMES`（効果名の読み替え。4.2）、`const OLD_KINDS`（番号で効果を選ぶ旧い形の読み替え。4.2）、`const OLD_FIELDS`（効果ごとの古い項目名の読み替え。4.3 の表）、`const CHOICES`（選択肢の項目の値の並び。`"効果名/項目名"` で引く辞書。同じ項目名でも効果ごとに並びが違う〈形状：グロー／グラデーション／レンズブラー、合成モード：グラデーション／閃光／ノイズ／画像合成／ノイズ(仮想バッファ)〉。4.3）、`const COLOR_FIELDS`（色の項目の名前の並び）、`const FILE_FIELDS`（ファイルを指す項目の名前の並び）、`const TEXT_FIELDS`（ファイルを指さない文字の項目。今は `座標` だけ）、`const TIMED`（時間で動く効果。2章）。
- `static func title_of(call: Array) -> String`：4.2 の決まりで、呼ばれた効果のこの作品での名前（読み替え後）。
- `static func category(name: String) -> String`："picture"・"pose"・"copy"・"none"。
- `static func item_of(call: Array) -> Dictionary`：4.2・4.3 の決まりで、帯に付けるフィルタ効果と同じ形の辞書を作る（無い効果・空なら `{}`）。
- `static func grown_size(item: Dictionary, w: int, h: int) -> Vector2i`：4.5 の決まりで、掛けた後の大きさ。
- `static func timed(item: Dictionary) -> bool`：`TIMED` にあるか。
- `static func stage_count(item: Dictionary) -> int`：効果の段の数（効果の鎖の `stage_count` を呼ぶ。4c）。
- `static func pose_change(call: Array, time: float, length: float, seed: int, ox: float, oy: float) -> Dictionary`：4.4。
- `static func lua_effect(call: Variant, w: float, h: float, time: float, length: float, seed: float, ox: float, oy: float, middle: float) -> Dictionary`：3.4 の戻り値を作る（`middle` が 0 でなければ途中の effect）。`call` は `Assets._arguments` で配列にしてから使う。w・h・seed は中で `floori`。
- **循環の preload を作らない**：効果の鎖は動きの効果の部品とスクリプトの描き手を preload し、動きの効果の部品はスクリプト制御を preload している。このため `cutscene_script_effects.gd` は、`cutscene_object_filter_chain.gd`・`cutscene_object_motion_effects.gd`・`cutscene_object_alpha_effects.gd` を preload せず、初めて使う時に `load()` して static の変数に覚える。preload してよいのは `cutscene_filter_fields.gd`・`cutscene_filter_objects.gd`・`cutscene_script_assets.gd` だけ。
- 選択肢の並び（`CHOICES`）は、`cutscene_filter_options.gd` の `CHOICES`（キーは `"効果名/項目名"`。例 `"グロー/形状"`）と同じ中身を持つ（そちらは設定画面の部品で preload が重いので、写す）。マスクの種類・マップの種類の並びは `Cuts.FIGURE_TYPES`（`cutscene_sample.gd`）と同じ中身。同じ中身であることを試験で確かめる（4a の試験6）。

### 3.6 描き手（`cutscene_script_render.gd`）と効果の鎖

#### 計画と重さ（4c。GPU の作りは変えない）

`_plan_effect(state, entry)` を足す。**4c では `plan_of` からはまだ呼ばない**（`plan_of` の `"effect"` は 4b の素通しのまま。4d でつなぐ）。4c の試験は `_plan_effect` を直接呼んで確かめる。
- `stages = ScriptEffects.stage_count(item)` を出す（描き手は `cutscene_script_effects.gd` を preload してよい。その部品は描き手も効果の鎖も preload しないので、循環にならない）。
- 前の物の画像 `refs[prev]`（無ければ `{"kind": "input"}`、物の元の絵）を読む新しい描く回を、大きさ `w × h` で開く：`_open_pass(state, Vector2(w, h), 前の画像, 1 + stages)`。前の画像は回の中心に、そのままの大きさで描かれる。物の元の絵は段階3と同じく `basis` で物の画素の `w0 × h0` に戻して読む。
- `_open_pass` に **重さの引数 `weight := 1`** を足す：上限の判断と `state.pixels` に足す量を `w × h × weight` にする。既定の 1 なら今と同じ（段階2・3の試験が変わらない）。描く回の数（32）は weight に関わらず1つと数える。
- その回に `"effect": {"item": item, "half": Vector2(w0, h0) / 2, "t": t, "len": len, "stages": stages}` を付け、閉じる（`closed = true`。後から描き足さない）。
- 開けなかったとき（上限を超えた）は、`refs[img]` を前の画像にする（効果を掛けずに素通し）。ログは段階2の上限と同じ形。Lua の obj.w・obj.h はそのまま（9章の判断12）。
- `refs[img]` をその回にし、`object_image` を `img` にする。
- 素通しの命令（`item` が無い）は `refs[img] = refs[prev]`。
- `_reachable` と `buffer_spec` は、回の `"effect"` をそのまま次へ渡す（描き手の Drawer が受け取る1回分の形 `built` に `effect` が入る）。effect の無い回の形は今と同じ（比べる値を変えない）。

効果の鎖（`cutscene_object_filter_chain.gd`）に足す物（4c）：
- `static func stage_count(item: Dictionary) -> int`：`_build` がその効果1つ（縁取りの外枠なし）のために作る子画面の数。`root` を含む。描けない効果・`SUPPORTED` に無い効果は 0。`layout_of([item])` が同じなら同じ数（サイズ固定・影を別オブジェクトで描画で変わる物はその分を数える）。

#### 入れ子・描き直し・解放（4d）

- `plan_of` の `"effect"` を `_plan_effect` につなぐ。同じ PR で、Lua の 3.4 の手順5（旧動作の保持で `effects` にも入れる）を消す。
- 効果の鎖のスクリプトと読み込みの関数：Drawer を作る効果の鎖（`ScriptRender.Drawer.new()` の所）が、`drawer.chain_script = get_script()`・`drawer.loader = _loader` を渡す（描き手は効果の鎖を preload しない）。スクリプトが渡したファイル名は、4.3 のとおり `item_of` の段階で段階2の `resolve` を通っている。
- Drawer は効果の回ごとに鎖を1本持つ：`_chains`（鍵は子画面の番号 i、値は鎖）。
- **`_update_buffers` の二相**（順番が大事）：
  1. 子画面の数をそろえる（`_fit_slots`。下の「付け替え」）。効果の回でなくなった番号の鎖は、先に `release()` して `_chains` から消す。
  2. `_textures` を作る：ふつうの回は今どおり子画面の絵。効果の回は、もう鎖があればその `chain.output`、無ければまだ入れない。
  3. 回を番号の順に `show_spec` する（ここで子画面の大きさが決まる）。効果の回は、`show_spec` の**後で** `chain.sync(parent, source = その回の子画面, home = Drawer 自身, [item], basis, {}, loader, half, t, len)` を呼び、`_textures[回の番号] = chain.output` に入れ直す。鎖の `sync` は「source の大きさが変わったら作り直す」ので、大きさが決まる前に呼ばない。後の回の `show_spec` は入れ直した後の `_textures` を見るので、前の効果の回の出力を読める（`show_spec` は渡された `_textures` の中身が変われば描き直す、今の作りのまま）。
  - `basis` は「物の画素（中心が原点）→ 回の子画面の画素」＝ `Transform2D(Vector2(1, 0), Vector2(0, 1), 回の大きさ / 2)`。
  - `parent` は、その回を読む次の場所＝`_fit_slots` がその子画面に与える親（次の回の子画面、最後の回なら Drawer）。鎖は自分の一番外の子画面（`chain.root`）をそこへ置く。
  - `home`（鎖を外す時に回の子画面を戻す先）は **Drawer 自身**。戻った後の置き場所は次の `_fit_slots` が直す。
- **付け替え（`_fit_slots`）**：今は「後の回の子画面が前の回の子画面を子に持つ」。効果の回の子画面 i は鎖の中に入るので、`_chains` に i がある間は `_fit_slots` は子画面 i を動かさない（鎖の `sync` が `chain.root` を親へ置く）。鎖がまだ無い効果の回は、ふつうの回と同じ所へ置く（鎖を作る時に `_build` が中へ移す）。子画面を捨てる時は、その番号の鎖を先に `release()` する。
- **画素の数（CANVAS の上限）**：`_update_buffers` の `mine`（この Drawer の子画面の画素）は、効果の回を `大きさ × (1 + stages)` で数える（`built.effect.stages`）。canvas 全体の 33,554,432 を超えたら今どおり全部描かない。
- 描き直し：Drawer の `rearm()`・`_again()` で、各鎖の `arm()` も呼ぶ（回の子画面が描き直される時は、鎖も描き直す）。鎖の `sync` は毎回呼んでよい（値が変わらなければ描き直さない。t・len は時間で動く効果にしか入らないので、止まった効果は描き直さない）。
- 読み戻し（段階3c）：`_read_back` は子画面の `get_texture()` ではなく `_textures[回の番号]` を読む（効果の回では鎖の出力）。鎖の出力は回の子画面と同じ大きさ。
- 解放：Drawer の `release()` は、`_fit_slots(0)` の前に、全部の鎖の `release()` を呼ぶ（鎖が回の子画面を home へ戻してから捨てる）。
- 試験のために `static func effect_chain_count() -> int`（今ある効果の回の鎖の数、全部の Drawer の合計）を足す（段階3の `pixel_texture_count()` と同じ考え）。

効果の鎖のこれ以外の所は変えない。

### 3.7 上限と重さ

- 1回の文で effect は 16 回まで（3.4）。途中の効果の回は、段階2の描く回 32・1つの物の子画面の画素 16,777,216・canvas 全体 33,554,432 の上限の中で数える（3.6。9章の判断9）。
- 効果を掛けた後の大きさは縦横 4096 まで（段階2の `SIDE_LIMIT`）。超える効果は掛けない（`lua_effect` が `skip = true` を返し、Lua は obj を変えない。ログ1回）。
- **1回分で重さの上限を超える効果も Lua で先に断る**（4c で足す）：`lua_effect` は、途中の絵の効果について「新しい幅×高さ×(1＋段の数)」が 16,777,216 を超えるなら `skip = true` を返す（前置きは今の道なので見ない）。これで、大きな物に重い効果を1回掛けた時は、obj.w と絵が食い違わない。何回も掛けて合計が超えた時は描き手が素通しにする（Lua の obj.w は変わった値のまま。9章の判断12）。
- 前置きの効果は今の道のまま（新しい上限は無い。帯の効果と同じ）。
- 効果を呼ばない文、前置きの効果だけの文は、段階3と同じ動き・同じ速さ（描き手の子画面を作らない）。
- 動きの効果は計算だけ（子画面を作らない）。
- 時間で動く効果（`TIMED`）は、スクリプト制御の物の時刻（`obj.time`・`obj.totaltime`）で動き、再生中は毎コマ描き直す。止まった場面では描き直さない。それ以外の効果は時刻を持たない（3.4 の `_finish_list`）ので、毎コマ作り直さない。
- メモリの目安：途中の効果1回で、物の大きさの絵が最大で約7枚分（回の子画面1＋鎖の段 最大6）。400×200 の物なら約 2.2 MiB。上限いっぱいでも、段階2の子画面の上限（canvas ごとに 128 MiB 相当）の中に収まる。

---

## 4. 対応表と決まり

### 4.1 効果の種類と対応表

AviUtl2 の効果名は、この作品の効果（`cutscene_filter_fields.gd` の `ROWS` の鍵）と**同じ名前**で持っている。だから「対応」は名前の読み替えではなく、「スクリプトから呼んだ時にどの道で掛けるか」の表になる。

| 種類 | 効果（AviUtl2 の名前＝この作品の名前） | 前置き | 途中 | 大きさ |
|---|---|---|---|---|
| 絵の効果：色 | 色調補正、拡張色調補正、単色化、拡張色設定、特定色域変換、クロマキー、カラーキー、ルミナンスキー、グラデーション、グラデーションマップ、反転、ノイズ、ノイズ(仮想バッファ)、エッジ抽出、色ずれ、凸エッジ、シャープ、ノイズ除去、モザイク、インターレース解除 | 物の効果の並び（今どおり） | 効果の回 | 変わらない |
| 絵の効果：ぼかし・光 | ぼかし、境界ぼかし、方向ブラー、放射ブラー、レンズブラー、拡散光、発光、グロー、閃光、ライト、縁取り、ドロップシャドウ | 同上 | 同上 | 広がる（サイズ固定なら変わらない） |
| 絵の効果：形 | クリッピング、斜めクリッピング、扇クリッピング、マスク、ワイプ、リサイズ、ローテーション、画像ループ、ミラー、ラスター、波紋、極座標変換、枠線、領域拡張、揺らぎ、ディスプレイスメントマップ、万華鏡、画像合成、簡易変形 | 同上 | 同上 | 効果による（`grown_rect`） |
| 動きの効果 | 座標、拡大率、透明度、回転、振動、震える、振り子、弾む、反復移動、画面外から登場、ランダム方向から登場、拡大縮小して登場、ランダム間隔で落ちながら登場、弾んで登場、広がって登場、起き上がって登場、何処からともなく登場、リール回転、座標の拡大縮小(個別オブジェクト)、座標の回転(個別オブジェクト)、フェード、点滅、点滅して登場 | obj の値 | obj の値 | 変わらない |
| 写しの効果 | 円形配置、ランダム配置、砕け散る、メッシュ変形、立方体(カメラ制御)、球体(カメラ制御)、簡易変形(カメラ制御)、オブジェクト分割、粒子化 | 物の効果の並び（今どおり） | 何もしない（ログ） | 変わらない |
| 無い効果 | モーションブラー、オフスクリーン描画、スクリプト制御、平行光源・スポット光源・点光源・環境光(カメラ制御)、ライトブルーム(カメラ制御)、材質設定(カメラ制御)、カメラ制御オプション、手ぶれ、目標中心回転、目標サイズ固定視野角、シーンチェンジの全種類、音の効果（音量フェード・モノラル化・音量調整）、`ROWS` に無い名前（標準描画・音声再生・知らない名前など） | 何もしない（ログ） | 何もしない（ログ） | ― |

補足：
- 絵の効果の約50種は、今の効果の鎖が描ける物（`SUPPORTED`）のうち、写し（`COPY_TITLES`）・内部の名前（`ENTRY_COPIES`＝画面外から登場(写し)、`SCRIPT_COPIES`＝`ScriptRender.TITLE`、`Lights.PASS_TITLE`＝光源(カメラ制御)、`CustomDraw.TITLE`＝カスタムオブジェクト(配置)）・オフスクリーン描画（`OFFSCREEN`）を除いた物。この表と `SUPPORTED` の対応は 4a の試験2で確かめる（片方に足したら、もう片方を直し忘れないように）。
- 無い効果（9章の判断3）：モーションブラーは前のコマの絵が要り、カメラ制御の光源・カメラの効果は場面全体に掛かる物で、物の画像1枚に掛ける形にならない。シーンチェンジ・音はスクリプトの物の画像の効果ではない。スクリプト制御は文の中から文を呼ぶことになる（止まらなくなるおそれ）。オフスクリーン描画は物の画素と画面の画素を入れ替える印で、描き手の中では意味が無い。モーションブラーとカメラ制御の光源は、作者が望めば別 Issue の候補として #239 に記録する。
- 写しの効果（9章の判断4）：前置きなら今どおり効く（物の写しを画面の位置に描く作りは、物の効果の並びの中でしか動かないため）。

### 4.2 効果名の読み替え（`title_of`）

1. 名前の前後の空白を取る。
2. `OLD_KINDS`：名前が「アニメーション効果」か「カメラ効果」のときは、引数の `type`（番号）か `name`（文字）で効果を選ぶ（AviUtl2 の設定ファイルにある、旧スクリプトの番号の表と同じ対応）。
   - アニメーション効果：0 震える、1 振り子、2 弾む、3 座標の拡大縮小(個別オブジェクト)、4 画面外から登場、5 ランダム方向から登場、6 拡大縮小して登場、7 ランダム間隔で落ちながら登場、8 弾んで登場、9 広がって登場、10 起き上がって登場、11 何処からともなく登場、12 反復移動、13 座標の回転(個別オブジェクト)、14 立方体(カメラ制御)、15 球体(カメラ制御)、16 砕け散る、17 点滅、18 点滅して登場、19 簡易変形、20 簡易変形(カメラ制御)、21 リール回転、22 万華鏡、23 円形配置、24 ランダム配置。
   - カメラ効果：0 手ぶれ、1 目標中心回転、2 目標サイズ固定視野角（どれも無い効果）。
   - 番号が表に無い・`name` が `ROWS` に無いときは無い効果。`type`・`name` はその後の項目として使わない。
   - この形の旧スクリプトは項目を `track0`〜`track3`・`check0` で渡す。これは、選んだ効果の `ROWS` の並びの「数の項目の N 番目」「チェックの項目の 0 番目」として読む（**推測の目安**。設定ファイルには項目の対応が無い。9章の判断8）。`trackN` の N が数の項目の数以上のとき、`check0` の項目がチェックの項目に無い（効果にチェックが無い）ときは、その項目を無視する（ログも出さない）。
3. `OLD_NAMES`（名前だけの読み替え）：
   - 設定ファイルにある物：`拡張描画` → `標準描画`、`標準再生` → `音声再生`（どちらも読み替えた先が `ROWS` に無いので、無い効果としてログに新しい名前を出す）。
   - **推測の目安**（設定ファイルにも AviUtl2 の資料にも無い。旧 AviUtl の拡張編集で名前が違ったと思われる物）：`シャドー` → `ドロップシャドウ`、`画像ファイル合成` → `画像合成`。違うと分かったら作者の確認のうえで直す。
4. `cutscene_filter_fields.gd` の `ROWS` に無い名前は「無い効果」。

### 4.3 項目名と値（`item_of`）

AviUtl2 の説明書の決まり：つまみ（トラックバー）・チェックの項目は設定画面の名前と数、それ以外の項目（色・選択肢・ファイル）は、エイリアス（設定の書き出し）に出る名前と値で渡す。旧形式のスクリプトの項目名は、AviUtl2 の設定ファイルの読み替えの表で直す。この作品の決まり：
- **項目名**：設定画面と同じ名前（例 ぼかしの `"範囲"`・`"縦横比"`・`"光の強さ"`・`"サイズ固定"`）。名前が同じ項目が1つの効果に2つある時は、先に並んでいる方（今の `effect_item` と同じ）。知らない項目は無視（今と同じ）。
- **古い項目名**（`OLD_FIELDS`）：下の表の全部。表は設定ファイルの `[OldScript.効果名]` の全部の節を一覧にした物で、4a の試験9で1行ずつ確かめる。「色なし」の行（`no_color`・`no_color2`）は、値が真（0 以外）なら読み替えた先の色の項目を `""`（色なし）にし、偽なら何もしない。同じ呼び出しで `no_color` と `color` を両方渡したときは、後に書いた方が勝つ（引数の並びの順に1つずつ読む）。

| 節（効果） | 古い名前 → 新しい名前 | この作品での扱い |
|---|---|---|
| グラデーション | color→開始色、color2→終了色、no_color→開始色（色なし）、no_color2→終了色（色なし）、blend→合成モード、type→形状 | 読み替える |
| ノイズ | type→ノイズの種類、seed→シード、mode→合成モード | 読み替える |
| 単色化 | color→色 | 読み替える |
| マスク | type→マスクの種類 | 読み替える |
| 発光 | color→光色、no_color→光色（色なし） | 読み替える |
| 閃光 | color→光色、no_color→光色（色なし）、mode→合成モード | 読み替える |
| 色調補正 | ｺﾝﾄﾗｽﾄ（半角カナ）→コントラスト | 読み替える |
| 縁取り | color→縁色 | 読み替える |
| リサイズ | ドット数でサイズ指定→ピクセル数でサイズ指定 | 読み替える |
| ルミナンスキー | ぼかし→輝度範囲、type→モード | 読み替える |
| カラーキー | color_yc→基準色 | 名前は読み替えるが、値（旧い YC の色の形）は読まない。物ごとに1回ログ（おおよそ） |
| クロマキー | color_yc→基準色 | 同上 |
| 特定色域変換 | color_yc→変換前の色、color_yc2→変換後の色 | 同上 |
| ドロップシャドウ | color→影色 | 読み替える |
| エッジ抽出 | color→色 | 読み替える |
| ライト | color→色 | 読み替える |
| 色ずれ | type→色ずれの種類 | 読み替える |
| ディスプレイスメントマップ | type→変形方法、name→マップの種類、param0→変形X、param1→変形Y | 読み替える |
| グロー | color→光色、no_color→光色（色なし）、type→形状 | 読み替える |
| ワイプ | type→ワイプの種類、name→ワイプの種類 | 読み替える |
| ミラー | type→ミラーの方向 | 読み替える |
| テキスト・動画ファイル・画像ファイル・音声ファイル・図形 | （物そのものの項目） | 対象外：obj.effect で呼ぶ効果ではない（`ROWS` に無い）。`OLD_FIELDS` に入れない |
| 標準描画 | blend→合成モード、回転→Z軸回転 | 対象外：標準描画は `ROWS` に無い（無い効果）。`OLD_FIELDS` に入れない |

  設定ファイルのほかの節の扱い：`[OldScript]`（効果名）は 4.2 の `OLD_NAMES`、`アニメーション効果`・`カメラ効果`（番号）は 4.2 の `OLD_KINDS`。`trackmode`（移動の方法）と `カスタムオブジェクト`（物の種類の番号）は obj.effect と関係しないので対象外。
- **数の項目**：数、または数に読める文字（`"10"`）。設定画面の範囲に収める（今と同じ）。
- **チェックの項目**：真偽、数（0 以外が真）、`"0"`・`"1"` の文字。それ以外の文字（ファイル名など）は無視する（文字のまま入れない）。
- **色の項目**（`COLOR_FIELDS`：開始色・終了色・暗部色・明部色・色・光色・縁色・枠色・影色・基準色・変換前の色・変換後の色）：数（`0xff0000`）は `"ff0000"` の6桁の文字に直す（0〜0xffffff に収める）。6桁の16進の文字はそのまま。`""` は色なし。それ以外は無視。
- **選択肢の項目**（`CHOICES`：形状・合成モード・色空間・色補間・ノイズの種類・ワイプの種類・ミラーの方向・色ずれの種類・変形方法・配置・解除方法・モード・ルミナンスキーのモードなど。並びは「効果名/項目名」で引く。マスクの種類・マップの種類は `FIGURE_TYPES` の並び）：名前の文字（`"クロス(4本)"`）はそのまま（並びに無ければ無視）。数は並びの番号（0 から）として読み、範囲に収める（**推測の目安**：旧形式の番号の並びと一致する保証は無い。おおよそ）。
- **判定の順**：選択肢の項目の判定を、ファイルの項目の判定より先にする。
- **ファイルの項目**（`FILE_FIELDS`：`パターン画像`・`画像` だけ。マスクの種類・マップの種類はファイルを読まない〈効果の鎖の `_figure_texture` に図形の名前として渡るだけ〉ので `FILE_FIELDS` に入れず、選択肢〈`FIGURE_TYPES`〉だけで扱う。並びに無い文字は無視）：段階2の `ScriptAssets.resolve` を通す。断られたら `""`（使わない）にして、同じ名前で1回ログ。スクリプトから作品のフォルダの外を読ませない。
- **文字の項目**（`TEXT_FIELDS`：今は簡易変形などの `座標` だけ）：文字はそのまま、数は文字に直す。効果の鎖はこの項目からファイルを読まない（4a の試験10で確かめる）。
- **上のどれにも当たらない文字の項目**：入れない（無視）。新しい文字の項目が `cutscene_filter_fields.gd` に増えても、`FILE_FIELDS`・`TEXT_FIELDS` に足すまでは、スクリプトから文字が入らない（安全な側に倒す）。
- **ファイルの確かめの総当たり**：`FILE_FIELDS` は手で書いた並びなので、漏れを試験で捕まえる（4a の試験10）。絵の効果の全部の名前と、その効果の `OPTIONS` の全部の項目（真偽の項目も含む。例 画像合成の「ループ画像」、ワイプの「ワイプの種類」）に、作品のフォルダの外を指す文字を渡し、結果にその文字がそのまま残らないこと（`""`・既定値・真偽のどれかになる）を確かめる。あわせて、効果の鎖のスクリプトの中で絵やファイルを読む所（`_image(option(item, 名前))` の行だけ）の項目名を拾い、全部が `FILE_FIELDS` にあることを確かめる。`_figure_texture(…option(item, 名前)…)` の行の項目名は、全部が選択肢側（`FIGURE_TYPES`）にあり `FILE_FIELDS` には無いことを確かめる。

### 4.4 動きの効果（obj の値）

- `pose_change(call, time, length, seed, ox, oy)`：`item_of(call)` を作り、「0 の物の値」`{x: 0, y: 0, z: 0, rotation: 0, rotation_x: 0, rotation_y: 0, scale: 1, opacity: 1, aspect: 0}` に、動きの効果の部品の1つ分の計算（今の `_one` と同じ式。`load()` した部品の static 関数を呼ぶ）を掛け、変わった分を返す：ox＝x、oy＝y、oz＝z、rz＝rotation、rx＝rotation_x、ry＝rotation_y、zoom＝scale、alpha＝opacity、aspect が 0 でなければ sx・sy に直す（a＝aspect/100 として sx＝1−max(a,0)、sy＝1＋min(a,0)）。
  - 例：拡大率の効果の X を 200（他は既定）にすると、動きの効果の部品の `_zoom` は「拡大率 2・縦横比 −50」を出す。これを直すと zoom 2・sx 1・sy 0.5 になり、**実際の横の倍率（zoom×sx）は 2、縦の倍率（zoom×sy）は 1**。試験はこの実際の倍率で書く（4b の試験4）。
- フェード・点滅・点滅して登場は、透明度の効果の部品の式（`fade`・`blink`・`blink_entry`）で alpha の倍率を出す。
- 座標の拡大縮小・座標の回転(個別オブジェクト)は、今の obj.ox・obj.oy（効果でずらした量）を中心の回りに拡大・回転した差を ox・oy にする（今の `_arrange` と同じ式）。このために `lua_effect`・`pose_change` は今の ox・oy を受け取る（3.5 の引数）。
- 効果が中で掛ける別のフィルタ（画面外から登場の方向ブラー、リール回転・何処からともなく登場の写しなど）は使わない（値の変化だけ。おおよそ）。
- 時刻は `obj.time`・`obj.totaltime`、乱数の種はスクリプト制御の物の種（帯の効果として付けた時と同じ値にはならないことがある。おおよそ）。物の種類（足元を基準に描く種類など）は空として扱う（おおよそ）。

### 4.5 効果で大きさが変わる時（obj.w・obj.h）

- `grown_size(item, w, h)`：物の画像の範囲 `Rect2(-w/2, -h/2, w, h)` に `grown_rect` を掛け、**中心から遠い側に合わせて上下（左右）同じだけの大きさ**にする（横＝2×max(|左端|, |右端|)、縦も同じ。切り上げて整数）。範囲が無くなった（クリッピングで全部切った）ときは 0×0（大きさ 0 の、何も見えない絵になる）。
- 縦か横が 4096 を超えるとき、または途中の効果で「幅×高さ×(1＋段の数)」が 16,777,216 を超えるとき（4c から）は「掛けない」：`lua_effect` は `{kind = "picture", skip = true}` を返し、Lua は obj を変えずにログを1回出す（3.4・3.7）。
- 中心を保つので、obj.cx・obj.cy は変えない。片寄って広がる効果（ドロップシャドウ、片側だけのクリッピング・枠線）は、反対側に透明な余白ができる（おおよそ。9章の判断6）。
- 前置きの効果も同じ決まりで obj.w・obj.h を変える。物の元の絵の読み戻し（段階3）は、その大きさで物の中心から読むので、片寄った効果の絵も入る。
- Lua の obj.w と、描き手が実際に作った絵の大きさが食い違う時（何回も掛けて合計が上限を超え、描き手が素通しにした時）は、Lua の値のまま（9章の判断12）。絵は前の画像の大きさで中心に描かれる。

### 4.6 画素の関数との関係（段階3）

- 途中の効果は「obj を読む命令」でもあり「obj を丸ごと置き換える命令」でもある：先に obj の差分を出し（効果は書き換えた後の絵に掛かる）、後は下地を `{"gpu"}` にする（3.4）。
- だから途中の効果の後の getpixel は、効果の回の絵の読み戻し（1コマ遅れ。止まった場面では段階3の 3.6 の採時し直しで落ち着く）。読み戻しは鎖の出力を読む（3.6）。
- 前置きの効果の後の getpixel は、今どおり物の元の絵（前置きの効果まで掛かった、効果の並びのその位置の絵）の読み戻し。
- 色の効果を CPU でも計算して同じコマで読めるようにはしない（9章の判断10）。
- frm への putpixel・getpixeldata などは effect と関係しない（effect は obj だけ）。

### 4.7 段階2の関数との関係

- multiobject の中の effect は、いつも途中の effect（前置きにしない）。各回の後に物の画像と obj.w・obj.h を戻す段階2の決まりで、効果の掛かった画像も大きさも呼ぶ前の物に戻る。だから回ごとに違う効果（色など）を掛けられる。
- `obj.draw` の後の効果：段階2の「後のフィルタ効果」の決まり（frm に描いたら後の効果を外す・`obj.effect()` で前へ移す）は変えない。途中の effect はスクリプト制御の段の中の話で、帯に付いた後の効果とは別。
- copybuffer・load("tempbuffer") などで obj にした絵にも、途中の effect は掛かる（refs の今の画像に掛けるので）。

---

## 5. 小段の一覧

各小段は1つの PR。作業ブランチは `<担当の接頭辞>/2673-stage4<記号>`（例 `claude/2673-stage4a`）。起点は前の小段が入った本線（4a は段階3の 3e が入った本線）。どの小段も「既存の `cutscene_script_control_api.gd`・`cutscene_script_control_draw.gd`・`cutscene_script_s2_*.gd`・`cutscene_script_s3_*.gd`・`cutscene_object_motion_effects.gd`、それまでの小段の `cutscene_script_s4_*.gd` が今どおり合格」を合格条件に含む。画素の試験は段階2・3と同じやり方（画面ありで、`Canvas` と `PreviewCanvas` の両方で、帯を出して数コマ待ち、画面の画素を読む。許す差は色の各成分 3／255、位置は ±2 画素。ぼかし・光の効果は、中間の色を「空でない・元の色と違う」で見る）。物は段階2と同じ、中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓（色 `#e69933`）。読み込みに使う画像は試験の中で一時フォルダに作る（素材をリポジトリに入れない）。

| 小段 | 中身 | 依存 |
|---|---|---|
| 4a | 対応表の係（名前・項目・値の読み替え、種類、大きさ、ファイルの確かめ）、`effect_item` を任せる、効果の鎖の `grown_rect`（画面なし） | 3e と 9章の答え |
| 4b | Lua の effect の道の分け方（前置き／途中／動き／無い効果）、obj.w・obj.h、途中の effect を描画リストに記録（描き手は素通し）、旧動作の保持 | 4a |
| 4c | 描き手の計画と重さの数え方（`_plan_effect`・`_open_pass` の重さ・`stage_count`・`TIMED` の確かめ・Lua の1回分の重さの断り）。GPU の作りは変えない | 4b |
| 4d | 描き手で途中の effect を掛ける（効果の鎖の入れ子・二相・付け替え・描き直し・読み戻し・解放）、旧動作の保持を外す | 4c |
| 4e | 画素の関数との関係、multiobject、AviUtl2 の書き方の文の通し試験 | 4d |

### 4a 対応表の係（画面なし）
触るファイル：新しい `cutscene_script_effects.gd`（と .uid）、`cutscene_script_control.gd`（`effect_item` の中身を `ScriptEffects.item_of` に任せる1行だけ。関数の名前と形は残す）、`cutscene_object_filter_chain.gd`（`grown_rect` を static に出し、`_rects` がそれを呼ぶ形にする所だけ。`_sized` など `grown_rect` が使う関数も static で呼べる形にする）、試験 `tests/cutscene_script_s4_names.gd`。
作ること：3.5 のうち `title_of`・`category`・`item_of`・`grown_size`、4.1〜4.3・4.5。`timed`・`pose_change`・`lua_effect` は 4b、`stage_count` は 4c。
合格の試験（画面なし）：
1. 種類：`category("ぼかし")=="picture"`、`"拡大率"`・`"フェード"`=="pose"、`"円形配置"`=="copy"、`"モーションブラー"`・`"スクリプト制御"`・`"シーンチェンジ"`・`"音量調整"`・`"標準描画"`・`"無い名前"`=="none"。
2. 表の漏れ：`ROWS` の全部の名前が4つの種類のどれか1つにだけ入っている。picture の名前は全部、効果の鎖の `SUPPORTED` にある。`SUPPORTED` から `COPY_TITLES` の全部・`ENTRY_COPIES`・`SCRIPT_COPIES`・`Lights.PASS_TITLE`・`CustomDraw.TITLE`・`OFFSCREEN` を除いた物は全部 picture にある（内部の名前は効果の鎖の定数を `load()` して読む。名前を試験に書き写さない）。
3. 値：`item_of(["縁取り","サイズ",8,"color",0xff0000])` が サイズ 8・縁色 `"ff0000"`。`["グロー","type",1]` が 形状 `"クロス(6本)"`（並びの 1 番）。`["グロー","形状","ライン"]` が `"ライン"`。`["ぼかし","範囲","10"]` が 範囲 10。`["ぼかし","サイズ固定","1"]` が真。`["発光","no_color",1]` が 光色 `""`。`["シャドー","X",10]` が ドロップシャドウ の X 10。
4. 既存の決まり：`cutscene_script_control_draw.gd` の `_items` の5つの確かめが今どおり（この試験の中でも同じ5つを `item_of` で確かめる）。`effect_item(call)` と `item_of(call)` が同じ結果。
5. ファイル：`["画像合成","画像","../x.png"]` は 画像 `""`（断る。ログ1回）、試験の一時フォルダの `x.png` は通る。
6. 選択肢の並び：`CHOICES` の「効果名/項目名」の各並びが、`cutscene_filter_options.gd` の `CHOICES`（同じキー）と同じ中身（キーの過不足も無い。同じ項目名の「形状」「合成モード」が効果ごとに別の並びであることも見る）。マスクの種類・マップの種類の並びが `Cuts.FIGURE_TYPES` と同じ中身。
7. 大きさ：`grown_size(ぼかし 範囲20, 100, 100)` が 140×140、サイズ固定なら 100×100。縁取り サイズ10 で 120×120。ドロップシャドウ（X 30、Y 0、拡散 0）で 160×100（中心を保って左右同じだけ）。クリッピング 上10・下10 で 100×80。ローテーション（90度回転 1）で 100×50 が 50×100。
8. 効果の鎖の `grown_rect` に直した後も、帯の効果の見た目が変わらない（`_rects` の結果が直す前と同じ。代表の効果 10 種で、直す前の値を試験に書いて比べる）。
9. 古い名前の表：4.3 の表の「読み替える」行と「値は読まない」行の全部を、試験の中の表（効果・古い名前・見本の値・期待）として持ち、1行ずつ `item_of` で確かめる（例：`["ノイズ","seed",5]` が シード 5、`["ルミナンスキー","ぼかし",100]` が 輝度範囲 100、`["色調補正","ｺﾝﾄﾗｽﾄ",150]` が コントラスト 150、`["リサイズ","ドット数でサイズ指定",1]` が ピクセル数でサイズ指定 真、`["ディスプレイスメントマップ","param0",10]` が 変形X 10、`["閃光","no_color",1]` が 光色 `""`、`["カラーキー","color_yc",…]` は基準色が既定のまま・ログ1回）。あわせて `OLD_FIELDS` の中身（効果と古い名前の組）が、試験の表とちょうど同じ（足りない・余る組が無い）。`OLD_NAMES`（`拡張描画`・`標準再生`・`シャドー`・`画像ファイル合成`）と `OLD_KINDS`（`["アニメーション効果","type",0,"track0",5]` が 震える の最初の数の項目 5、`["アニメーション効果","name","弾む"]` が 弾む、`["カメラ効果","type",0]` が 手ぶれ＝none、`["アニメーション効果","type",99]` が none）も確かめる。さらに `["アニメーション効果","type",0,"track9",5]`（N が項目数を超える）と、チェックの項目が無い効果への `check0` は無視され、項目は既定のまま・ログ無し。`["グロー","color",0xff0000,"no_color",1]` は光色 `""`、`["グロー","no_color",1,"color",0xff0000]` は光色 `"ff0000"`（後に書いた方が勝つ）。
10. ファイルの総当たり：絵の効果の全部の名前と、その効果の `OPTIONS` の全部の項目に `"../x.png"` を渡し、結果の項目の値が `"../x.png"` のまま残らない（`TEXT_FIELDS` の項目だけは文字として残ってよいが、次の確かめでその項目からファイルを読まないことを見る）。効果の鎖のスクリプトの文字から、`_image(` の行の `option(item, "…")` の項目名を全部拾い、全部が `FILE_FIELDS` にあり、`TEXT_FIELDS` には無い。`_figure_texture(` の行の項目名（マスクの種類・マップの種類・図形名）は全部が選択肢側（`FIGURE_TYPES`）にあり、`FILE_FIELDS`・`TEXT_FIELDS` には無い。`"マスクの種類"` に `"../x.png"` を渡しても並びに無いので無視される。

### 4b Lua の effect の道の分け方（画面なしと、画素の確かめ2つ）
触るファイル：`cutscene_script_control.gd`（3.4 の `o.effect`、`effect_of` を渡す、`_finish_list` の `"effect"`）、`cutscene_script_effects.gd`（`timed`・`pose_change`・`lua_effect`）、`cutscene_script_render.gd`（`plan_of` の `"effect"` を素通しにする所だけ）、試験 `tests/cutscene_script_s4_route.gd`（画面なし）と `tests/cutscene_script_s4_route_draw.gd`（画素）。
作ること：3.3・3.4（手順5の旧動作の保持を含む）・4.4・4.5、4.7 の multiobject の決まり。描き手では、途中の effect は `refs[img] = refs[prev]` の素通し（まだ掛けない）。途中の絵の効果は `effects` にも入るので、見た目は段階3と同じ（退行しない）。
合格の試験（画面なし。`run` と `apply` の結果、`Cuts.sample` の `pose.object_effects` で見る）：
0. 戻り値の形（最初に確かめる）：Lua から `effect_of({"ぼかし","範囲",12}, 100, 100, 0, 1, 0, 0, 0, 0)` を呼んだ結果が表で、`kind` が `"picture"`、`w` が 124 と読める。`call` を 1 から始まる番号の辞書として渡しても同じ結果。読めなかった時は 3.4 の配列の形に切り替え、この試験もその形で書き、報告に書く。
1. 前置き：`obj.effect("ぼかし","範囲",12)` だけの文は、`effects` に入り、描画リストに `"effect"` が無く、`obj_changed` が偽。`obj.w` が元＋24（文の中で `obj.ox = obj.w` などにして結果で見る）。
2. 途中（旧動作の保持）：`obj.draw(); obj.effect("ぼかし","範囲",12); obj.draw()` は、`effects` にぼかし（範囲 12）が1つ入り（旧動作の保持。`apply` の後の物の効果の並びにも入る）、描画リストが draw・effect・draw の順、effect に `img`・`prev`・`item`（ぼかし、範囲 12）・`w`・`h`・`w0`・`h0`・`t`（0）・`len`（0）、2つ目の draw の `img` が effect の `img`。
3. `obj.load("figure","円",0xffffff,100); obj.effect("縁取り","サイズ",10)` は途中（load の後）で、`obj.w==120`。
4. 動き：`obj.effect("座標","X",100,"Y",-50)` で結果の ox 100・oy −50。`obj.effect("拡大率","拡大率",50)` で zoom 0.5（zoom×sx も zoom×sy も 0.5）。`obj.effect("拡大率","X",200)` で、実際の横の倍率 zoom×sx が 2、縦の倍率 zoom×sy が 1（4.4 の例）。`"透明度","透明度",25` で alpha 0.75。`"回転","Z",30` で rz 30。物の時刻 0.25 秒で `"フェード","イン",0.5` が alpha 0.5。どれも `effects` と描画リストに入らない。`obj.effect("座標","X",100); obj.draw()` の draw の `d.ox` が 0（呼んだ時の値＝最後の値）。
5. 無い効果：`obj.effect("モーションブラー")`・`obj.effect("スクリプト制御","スクリプト","obj.ox=1")`・`obj.effect("知らない")`・`obj.effect("拡張描画")` で誤りにならず、何も入らず、ログが名前ごとに1回（`拡張描画` は読み替えた `標準描画` の名前で出る）。ox は 0 のまま。
6. 写し：`obj.effect("円形配置")` だけの文は `effects` に入る（前置き）。`obj.draw(); obj.effect("円形配置")` は何も入らずログ1回。
7. 回数：effect を 20 回呼ぶ文で、16 回目まで扱い、17 回目からは何もせずログ1回。
8. multiobject：`obj.multiobject(2, function() obj.effect("ぼかし","範囲",5) end)` の effect は描画リストに入る（前置きにしない）。
9. multiobject の後の大きさ：`obj.multiobject(2, function() obj.effect("ぼかし","範囲",10) end); obj.ox = obj.w; obj.oy = obj.h` で、ox・oy が元の幅・高さ（効果で広がった大きさが戻る）。
10. 画素：`obj.putpixel(1,1,0xff0000); obj.effect("ぼかし","範囲",5)` で、描画リストが pixels・effect の順（差分を先に出す）。その後の `getpixel` は `"readback"` を出す（下地が gpu）。
11. 大きさの上限：`obj.clearbuffer("obj",4000,10); obj.effect("ぼかし","範囲",100)` は掛けず、`obj.w==4000`、ログ1回。
12. テキストの中の文（`<?obj.effect("ぼかし","範囲",5)?>`）で誤りにならず、何も起きない。
13. 時刻：物の時刻 0.2 秒と 0.7 秒で、途中の `"ぼかし"` の命令は `t`・`len` が 0 で、2つの描画リストが同じ。途中の `"ノイズ"`（変化速度 10）の命令は `t` が 0.2 と 0.7。
14. 速さ：effect を呼ばない文の描画リスト・結果が段階3と同じ（代表の文 5 つで、`list` と `effects` を比べる）。
合格の試験（画素。`cutscene_script_s4_route_draw.gd`）：
15. 前置きの後に draw：`obj.effect("単色化","色",0xff0000,"輝度を保持する",0); obj.draw(-100,0)` で、(700,400) が赤、(1000,400) が空（段階3の本線で同じ文を描いた時と同じ見た目。期待の色は段階3の本線で確かめて試験に書く）。
16. 退行しない：`obj.draw(-150,0); obj.effect("単色化","色",0xff0000,"輝度を保持する",0); obj.draw(150,0)` で、(600,400) と (1000,400) の両方が赤（段階3までと同じく、旧動作の保持で物全体に掛かる）。
報告に書くこと：「4b では途中の effect は旧動作の保持で段階3までと同じ見た目（物全体に掛かる）。順番どおりに掛かるのは 4d から」。

### 4c 描き手の計画と重さの数え方（画面なし。GPU の作りは変えない）
触るファイル：`cutscene_script_render.gd`（`_plan_effect`、`_open_pass` の `weight`、`_reachable`・`buffer_spec` が `effect` を渡す所だけ。`plan_of` からはまだ呼ばない）、`cutscene_object_filter_chain.gd`（static の `stage_count` だけ）、`cutscene_script_effects.gd`（`stage_count` を鎖へつなぐ所、`lua_effect` の1回分の重さの断り）、試験 `tests/cutscene_script_s4_plan.gd`。
作ること：3.6 の「計画と重さ」、3.7 の Lua の断り。
合格の試験（画面なし）：
1. `_plan_effect`：手で作った `state`（`refs` に前の画像）に、ぼかし（範囲 10）の `"effect"` 命令（w 120・h 70・w0 100・h0 50）を渡すと、大きさ 120×70 の閉じた回ができ、その回の最初の項目が前の画像、`effect` に `item`・`half`（50, 25）・`t`・`len`・`stages` が入り、`refs[img]` がその回、`object_image` が img。
2. 重さ：その時 `state.pixels` が `120×70×(1＋stages)` だけ増える。`_open_pass` を weight 無しで呼ぶと今と同じ数え方（段階2・3の試験が変わらないことも合わせて確かめる）。
3. 上限：`state.pixels` が上限近くの時、または回が 32 ある時の `_plan_effect` は回を作らず、`refs[img]` が `refs[prev]`、警告が段階2の形で1つ。
4. 素通し：`item` の無い命令は `refs[img] == refs[prev]`。
5. 渡す形：効果の回を含む `state` から `_reachable` と `buffer_spec` を通した1回分の形に `effect` がそのまま入る。effect の無い回の形は今と同じ。
6. まだつながない：`plan_of` に draw・effect・draw の描画リストを渡しても、効果の回ができない（4b の素通しのまま）。
7. `stage_count`：絵の効果の全部の名前で、`stage_count(既定の item)` が、効果の鎖（画面なしで木に入れて組む）にその効果1つだけを `sync` した時の子画面の数（鎖の `_viewports` の数。`root` を含む）と同じ。サイズ固定を真にした物、ドロップシャドウの影を別オブジェクトで描画を真にした物でも同じく確かめる。描けない名前は 0。
8. `TIMED` の漏れ：絵の効果の全部の名前で、既定の item と、全部の数の項目を範囲の真ん中にした item の2通りを鎖に `sync` し、時刻 0.3 秒と 1.7 秒（長さ 2 秒）で `_apply` の値が違う効果は、全部 `TIMED` にある。`TIMED` の効果は、少なくともどちらかの item で値が違う。
9. Lua の断り：`lua_effect(["発光","強さ",100], 2000, 2000, …, middle = 1)` が `skip = true`（「幅×高さ×(1＋段の数)」が 16,777,216 を超える）。`lua_effect(["発光","強さ",100], 100, 100, …, middle = 1)` は skip なし。`middle = 0`（前置き）の時は重さで断らない。

### 4d 描き手で途中の effect を掛ける（画素）
触るファイル：`cutscene_script_render.gd`（`plan_of` を `_plan_effect` につなぐ、Drawer・BufferPass の効果の鎖、二相、付け替え、読み戻しの絵、解放、画素の数え方、`effect_chain_count()`）、`cutscene_object_filter_chain.gd`（Drawer へ `chain_script`・`loader` を渡す所だけ）、`cutscene_script_control.gd`（3.4 の手順5＝旧動作の保持を消す所だけ）、試験 `tests/cutscene_script_s4_draw.gd`。
作ること：3.6 の「入れ子・描き直し・解放」、3.7。
合格の試験（画素。11・12 は画面なしで見てよい）：
1. 順番：`obj.draw(-150,0); obj.effect("単色化","色",0xff0000,"輝度を保持する",0); obj.draw(150,0)`：左の写しだけの所（600,400）は窓の色、右の写しだけの所（1000,400）は赤（4b の試験16 から変わる所。報告に書く）。
2. load → effect → draw：`obj.load("figure","円",0xffffff,100); obj.effect("縁取り","サイズ",10,"縁色",0x00ff00); obj.draw()`：(800,400) が白、(855,400) が緑、(875,400) が空。
3. ぼかし：`obj.load("figure","四角形",0xffffff,100); obj.effect("ぼかし","範囲",20); obj.draw()`：(800,400) が白、(860,400) が空でなく白でもない、(880,400) が空。効果を付けない同じ文では (860,400) が空。
4. draw の無い文：`obj.load("figure","四角形",0xffffff,100); obj.effect("単色化","色",0x0000ff,"輝度を保持する",0)`：(800,400) が青（最後の自動の描画）。
5. 仮想バッファ：`obj.setoption("drawtarget","tempbuffer",200,200); obj.load("figure","四角形",0xffffff,50); obj.draw(); obj.load("tempbuffer"); obj.effect("単色化","色",0x0000ff,"輝度を保持する",0); obj.setoption("drawtarget","framebuffer"); obj.draw()`：(800,400) が青、(860,400) が空。
6. 前置きの後に draw：4b の試験15 と同じ文・同じ期待の色（前置きの道が変わっていない）。
7. 時間で動く効果：途中の「ノイズ」（変化速度あり）を付けた文で、再生中は2つの時刻の画素が違い、止めて 10 コマ待つ間は描き直さない（効果の鎖の子画面の描き直しの数で見る）。途中の「ぼかし」の文は、再生中も鎖を作り直さず、描き直さない。
8. 子画面の数：同じ文のまま 10 コマ進めても、描き手の子画面の数と `effect_chain_count()` が増えない。物を消すと、すべて木から外れ、`effect_chain_count()` が 0 に戻る。
9. 付け替え：効果の回だった番号がふつうの回になる文へ書き換えると、その鎖が外れて `effect_chain_count()` が減り、回の子画面が Drawer の下の正しい所に戻り、画面が書き換えた後の文の見た目になる。逆の書き換えでも同じ。
10. 1回分の重さ：`obj.clearbuffer("obj",2000,2000,0xffffff); obj.effect("発光","強さ",100)` は Lua が断り（4c の試験9）、白い四角がそのまま描かれ、`obj.w==2000`、ログが1回。落ちない。
11. 合計の重さ：1回分は上限を超えないが、何回か掛けると合計が 16,777,216 を超える文（例：`obj.clearbuffer("obj",1500,1500,0xffffff)` の後にぼかし 範囲1 を数回。回数は段の数に合わせて「合計だけが超える」ように選ぶ）で、超えた回から素通しになり、ログが1回、落ちない。Lua の `obj.w` は全部の効果で広がった値のまま（9章の判断12。`obj.ox = obj.w` で確かめる）で、画面には素通しになる前までの効果の絵が描かれる。
12. 旧動作の保持を外した：`obj.draw(); obj.effect("ぼかし","範囲",12); obj.draw()` の `effects` が空。
13. 前置きの効果だけの文（`obj.effect("ぼかし","範囲",30)`）で、描き手の子画面が作られない（今の速い道のまま）。
14. canvas 全体の上限：効果の回を持つ物を並べて、`大きさ×(1＋段の数)` の合計が 33,554,432 を超えたら、超えた物が描かれず、ログが1回、落ちない。

### 4e 画素の関数との関係と通しの試験
触るファイル：`cutscene_script_control.gd`・`cutscene_script_render.gd`・`cutscene_script_pixels.gd`（直しが要る所だけ）、試験 `tests/cutscene_script_s4_pixels.gd`。
作ること：4.6・4.7 の確かめと、見つかった不具合の直し。AviUtl2 の書き方の文の通しの試験。
合格の試験：
1. （画素）途中の効果の後の読み戻し：`obj.load("figure","四角形",0xffffff,50); obj.effect("単色化","色",0xff0000,"輝度を保持する",0); local c = obj.getpixel(25,25); obj.clearbuffer("obj",50,50,c)`：落ち着いた後、(800,400) が赤。
2. （画素）前置きの効果の後の読み戻し：窓の物で `obj.effect("単色化","色",0x0000ff,"輝度を保持する",0); local c = obj.getpixel(obj.w/2, obj.h/2); obj.clearbuffer("obj",50,50,c)`：落ち着いた後、(800,400) が青。
3. （画素）書いてから効果：`obj.clearbuffer("obj",100,100,0xffffff)`、中央 20×20 を putpixel で赤、`obj.effect("単色化","色",0x00ff00,"輝度を保持する",0)`：(800,400) が緑（差分の後に効果が掛かる）。
4. （画素）multiobject：`obj.multiobject(3, function() obj.load("figure","円",0xffffff,40); obj.effect("単色化","色",({0xff0000,0x00ff00,0x0000ff})[obj.index+1],"輝度を保持する",0); obj.ox=(obj.index-1)*100 end)`：(700,400) が赤、(800,400) が緑、(900,400) が青。
5. （画素）通し：AviUtl2 の書き方に沿った短い文を3つ、文を変えずに貼って動かし、期待の色が出る：(a) 説明書の例と同じ形の「時刻で明るさを変える」文（`i = math.cos(obj.time*math.pi*2)*50; obj.effect("色調補正","明るさ",100+i)`。0.5 秒で窓が元より暗い）、(b) 旧い項目名の文（`obj.effect("縁取り","サイズ",8,"color",0xff0000)`。窓の右の辺の外 4 画素が赤）、(c) 図形を読んで効果を掛けて円形に並べる文（load → effect → 回数の draw）。
6. 段階3の試験・段階2の試験が変えずに合格（effect を使わない文の見た目が変わらない）。

---

## 6. 試験の動かし方
- 画面なし：`<console.exe> --headless --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 画素の試験（画面あり）：`<console.exe> --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 報告には、試験ごとの合格・不合格の数と、不合格の抜粋だけを書く。Windows の作業PCで動かした結果を必ず入れる。

## 7. 報告に書くこと（小段ごと）
変えたファイル、`tools/check_scope.py` の結果、試験の結果、AviUtl2 と違う所（「おおよそ」で近い形にした所）の一覧、推測の目安にした所（旧い効果名・選択肢の番号・`track0` などの読み方）、循環の preload を避けた方法（`load()` か Callable か）、`lua_effect` の戻り値を辞書と配列のどちらにしたか（4b）、「4b〜4c の間は途中の effect が旧動作の保持で物全体に掛かる」こと（4b・4c）、効果の回の子画面の入れ子のつなぎ方と home・二相の順番（4d）、旧動作の保持を外したこと（4d）、上限で止めた所、次の小段への申し送り。

## 8. 独立レビューで見ること
- 前置きの effect だけの文・effect を使わない文の動き・速さ・描画リストが段階3と同じこと（描き手の子画面を作らない）。
- 4b〜4c で、途中の絵の効果が `effects` にも入っていて見た目が段階3と同じこと。4d で外れていること。
- 循環の preload が無いこと（`cutscene_script_effects.gd` が効果の鎖・動きの効果の部品・描き手を preload していないこと、`cutscene_script_render.gd` が効果の鎖・動きの効果の部品を preload していないこと）。
- 帯に付けたフィルタ効果の見た目が変わっていないこと（`grown_rect` に出した計算が同じ）。
- `_open_pass` の weight の既定が 1 で、段階2・3の数え方が変わっていないこと。
- 効果の回の鎖が `release` で必ず捨てられ、子画面が増え続けないこと。鎖の `sync` が回の大きさが決まった後に呼ばれていること。止まった場面で描き直していないこと（時間で動く効果を除く）。描画リストの t・len が `TIMED` の効果にしか入っていないこと。
- スクリプトが渡したファイル名が、全部 `resolve` を通っていること（パターン画像・画像・マスクやマップのファイル）。`FILE_FIELDS`・`TEXT_FIELDS` のどちらにも無い文字の項目に、スクリプトの文字が入らないこと。
- 描き手の比べる値・`plan` に `Image` が入っていないこと。
- 無い効果・写しの効果を途中で呼んだ時に、誤りで止まらず、ログが増え続けないこと（名前ごと・物ごとに1回）。
- 保存形式・`cutscene_filter_fields.gd`・既存の試験を変えていないこと。

---

## 9. 作者に決めてほしいこと（選択肢・理由・おすすめ）

**作者に相談中（2026-12-21、図 ui/aviutl-stage4-effect-decisions.png）。答えを待つ間、取り消せる範囲としておすすめ（12点とも A）で 4a から作り、取り込みは答えの後。答えが出たらここに「決定（作者 日付）」を書く。**

1. **途中の effect の掛け方**（3.2 の表）
   - A（おすすめ）：今ある「帯のフィルタ効果の部品」を、スクリプトの描き手の中でも使う。理由：帯に付けた効果と同じ見た目で、約50種がそのまま使える。効果を2通り作って保たなくてよい。
   - B：スクリプト用に効果を別に作る（数種だけ）。軽いが、見た目がずれ、種類が少ない。
   - C：今のまま（効果はいつもスクリプトの段の前）。load → effect → draw が効かないまま。
2. **前置きの effect（物の絵にまだ何もしていない所で呼んだ効果）**
   - A（おすすめ）：今どおり、物の効果の並びに入れる（速い道）。描く途中の effect だけ新しい道にする。理由：一番よく使う「effect だけの文」が今と同じ速さで、段階1〜3の試験（変えてはいけない試験を含む）がそのまま通る。
   - B：全部新しい道で掛ける。作りは1本になるが、effect だけの文でも子画面が増えて重くなり、変えてはいけない試験の「効果の並びに入る」が通らなくなる。
3. **この作品に無い効果**（モーションブラー、カメラ制御の光源・カメラの効果、オフスクリーン描画、シーンチェンジ、音、スクリプト制御、標準描画など `ROWS` に無い名前）
   - A（おすすめ）：何もしない。名前ごとに1回ログを出し、文は止めない。モーションブラーとカメラ制御の光源は、望めば別 Issue の候補として #239 に記録する。理由：どれも「物の画像1枚に掛ける」形にならない（前のコマの絵や場面全体が要る）。
   - B：近い物で代用する（例：モーションブラー → 動きの向きの方向ブラー、ライトブルーム → 発光）。何か出るが、元と違う見た目になり、どこで代用したか分かりにくい。
   - C：段階4の中で新しく作る。大きな作業になり、段階4が長くなる。
4. **写し・立体・粒の効果を描く途中で呼んだ時**（円形配置・ランダム配置・砕け散る・メッシュ変形・立方体・球体・簡易変形(カメラ制御)・オブジェクト分割・粒子化）
   - A（おすすめ）：何もしない（ログ1回）。前置きで呼んだ時は今どおり効く。理由：これらは物を画面の位置とカメラで描く作りで、スクリプトの描き手の中では動かない。
   - B：スクリプトの段の前へ移して掛ける。何か出るが、順番が違う見た目になる。
   - C：描き手の中でも描けるようにする。作りが大きい。
5. **動きの効果**（座標・拡大率・回転・透明度・振動・フェードなど）
   - A（おすすめ）：obj の値（ox・zoom・alpha など）にその場で足す・掛ける。後の draw にも、最後の物の位置にも効く。理由：帯に付けた時のこれらの効果は、絵ではなく物の位置・大きさ・透明度を変える。スクリプトから呼んだ時も同じ考えにすると分かりやすい。今は何も起きないので、効くようになる。**推測**：AviUtl2 の説明書（lua.txt）には、obj.effect で動きの効果を呼んだ時に obj の値がどう変わるかの記述は無い。帯に付けた時の動きからの推測で、AviUtl2 で実際に確かめてはいない。
   - B：今のまま（効果の並びに入れるが描けないので何も起きない）。
   - C：文の最後にまとめて物の値に掛ける。途中の draw の写しには効かない。
6. **効果で絵の大きさが変わる時**（ぼかし・縁取り・発光で広がる、クリッピングで狭まる）
   - A（おすすめ）：中心を保ち、中心から遠い側に合わせて上下（左右）同じだけ広げた大きさにし、obj.w・obj.h もその大きさにする。片寄る効果（ドロップシャドウなど）は反対側に透明な余白ができる。理由：obj.w を使って並べる文がおおよそ合い、位置の計算（段階2の位置の差）と絡まない。
   - B：AviUtl2 と同じく片寄った大きさにし、中心のずれを obj.cx・obj.cy に入れる。より近いが、段階2の位置の計算と絡んで作りが増える。
   - C：obj.w・obj.h を変えない。絵は広がるが、obj.w で並べる文がずれる。
7. **設定の値の読み方**
   - A（おすすめ）：色は数（0xff0000）でも文字（"ff0000"）でも、選択肢は名前でも番号（0 から）でも、数は文字の "10" でも受ける。AviUtl2 の設定ファイルにある旧スクリプト用の項目名の読み替え（4.3 の表の全部。color → 縁色、seed → シード など）も入れる。旧い YC の色（color_yc）は値の形が分からないので読まない。番号の選択肢は**推測の目安**。理由：ネットにある古いスクリプトをそのまま貼って動く見込みが高い。
   - B：AviUtl2 の今の形（つまみの数・チェック・名前）だけ受ける。古いスクリプトの色や形の指定が効かない。
8. **旧い効果名・番号で選ぶ形**
   - A（おすすめ）：設定ファイルにある物（拡張描画 → 標準描画、標準再生 → 音声再生、アニメーション効果・カメラ効果の番号 → 効果名）を読み替える。加えて、**推測の目安**として、シャドー → ドロップシャドウ、画像ファイル合成 → 画像合成（旧 AviUtl の名前を思い出して書いた。資料には無い）と、アニメーション効果の `track0`〜`track3`・`check0` を「数の項目・チェックの項目の N 番目」として読むこと。違うと分かれば作者の確認のうえで直す。理由：古い登場の効果のスクリプトが、おおよそ動く。
   - B：設定ファイルにある物だけ（推測の分は入れない）。確かな分だけだが、アニメーション効果の古い文は効果が選ばれても値が全部既定になる。
   - C：AviUtl2 の今の名前だけ。古いスクリプトのそれらは何も起きない（ログは出る）。
9. **effect の回数と重さの上限**
   - A（おすすめ）：1回の文で effect は 16 回（今と同じ数。前置き・途中などの合計）。途中の効果は、段階2の描く回 32・物ごとの子画面の画素（約 64 MiB 相当）・canvas 全体（約 128 MiB 相当）の上限の中で数え、1回を「物の大きさ×(1＋効果の段の数)」と数える。理由：新しい上限を増やさず、段階2と同じ考えで重さを抑えられる。ふつうの大きさ（数百画素四方）なら 16 回とも掛けられる。
   - B：途中の効果は 1回の文で 4 回まで。より軽いが、multiobject で個別に色を変える文（5 個以上）が途中で効かなくなる。
   - C：64 回まで。multiobject で多く掛けられるが、1コマが重くなりやすい。
10. **効果を掛けた後に画素の関数で読む時**
   - A（おすすめ）：段階3の読み戻し（1コマ遅れ、止まった場面では落ち着く）をそのまま使う。理由：作りが増えず、段階3と同じ動き。
   - B：色の効果（色調補正・単色化など）だけ CPU でも計算し、同じコマで読めるようにする。同じ効果を2通り作って保つことになり、見た目のずれも起きる。
11. **どの種類の物で obj.effect が効くか**（AviUtl2 の説明書は obj.effect を「メディアオブジェクトのみ」としている。一方で AviUtl2 の更新記録には、フィルタオブジェクトから呼んだ時の直しがある）
   - A（おすすめ）：スクリプト制御を付けられるすべての物（文字の物を含む。文字も AviUtl2 ではメディアオブジェクト）で同じに効く。テキストの中の文（`<?…?>`）では今どおり何もしない。フィルタオブジェクトは、今はスクリプト制御を付けられない（`スクリプト制御` は効果帯だけの効果）ので段階4の対象外とし、`--filter` の別 Issue で決める（申し送り：AviUtl2 の更新に合わせ「フィルタオブジェクトでも効果として掛かる」方向を候補にする）。理由：作りを分けずに済み、説明書の決まりとも食い違わない。
   - B：文字の物では effect を何もしない（ログ1回）。文字の物は1文字ずつ並ぶ作りと絡む心配が無くなるが、文字に色や縁取りを付ける文が効かない。
   - C：文字の物は1文字ずつ（個別オブジェクトとして）掛ける。AviUtl2 の個別オブジェクトの文字に近いが、文字ごとに効果の回が増えて重く、作りも大きい。
12. **途中の効果の後に、Lua の obj.w と実際の絵の大きさが食い違う時**（何回も掛けて合計が重さの上限を超え、描き手が素通しにした時。Lua は描き手の計画より先に動くので、その時点では分からない）
   - A（おすすめ）：Lua の obj.w・obj.h は効果を掛けた値のままにし、絵は前の画像の大きさで中心に描く（ログ1回）。そのうえで、1回分だけで上限を超える効果と縦横 4096 を超える効果は Lua が先に断る（obj を変えない）。理由：よくある「大きな物に重い効果を1回」は食い違わず、残る食い違いは重さの上限いっぱいの珍しい時だけで、ずれも効果の広がりの分（数〜数十画素）に収まる。
   - B：Lua 側でも描き手と同じ数え方（load・draw・画素の回を含む）を全部まねて、超える効果を先に断る。食い違いは無くなるが、同じ数え方を2か所で保つことになり、片方だけ直すとずれる。
   - C：描き手が絵を obj.w・obj.h に引き伸ばして合わせる。大きさは合うが、絵がゆがむ。

用語の補足：
- 効果の鎖：帯に付けたフィルタ効果を、上から順に1枚ずつ掛けていく今の部品。効果ごとに見えない小さな画面（子画面）を使う。
- 前置き：文の頭で、まだ何も描いたり読み込んだりしていない所。
- 子画面（SubViewport）：画面に出さずに絵を描いておける、見えない小さな画面。
- 1コマ遅れ：1つ前のコマの絵が見えてしまうこと。止まった場面では見た目は同じ。
- preload の循環：部品Aが部品Bを読み込み、部品Bも部品Aを読み込む形。Godot では読み込みの順番の問題が起きやすいので避ける。
- 旧動作の保持：新しい作りが全部そろうまでの間、前と同じ見た目を保つために、古い道も残しておくこと。
