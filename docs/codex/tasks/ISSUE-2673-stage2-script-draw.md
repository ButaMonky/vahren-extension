# #2673 段階2：スクリプト制御の「描く」関数をそろえる

親 Issue：#2673（AviUtl2 のスクリプト関数を全部そろえる）。作者決定（2026-12-20）：AviUtl2 のスクリプトの中身を貼れば大体動く形にする。完全一致は求めない（「おおよそ同じ機能があればよい」。乱数や細かい画素の差を解析して合わせることはしない）。
前提：段階1（`ISSUE-2673-stage1-script-read-calc.md`、ブランチ `claude/project-thread-jfbq9q`）が本線に入っていること。土台は #2520（全種類の物が同じ物の出力 `_draw_object` を通る）と #2521（`obj.effect`・`obj.draw` の試作、フィルタ効果の並びの「スクリプト制御(写し)」段と `copy_places`）。

AviUtl2 本体・説明書・解析資料の文章やコードはリポジトリに入れない。以下は説明書を読んで、こちらの言葉で書いた仕様。

この仕様書は段階2の全体の設計と、1つずつ PR にする小段（2a〜2j）を書く。小段は上から順に1つずつ進める（同じファイルを触るので並べて動かさない）。担当・作業ブランチ・PR は小段ごとに #228 に記録する。

```scope
allow: docs/codex/tasks/ISSUE-2673-stage2-script-draw.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_render.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_render.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_assets.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_script_assets.gd.uid
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_filter_chain.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_object_motion_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_message.gd
allow: prototypes/09_strategy/shaders/cutscene_script_draw.gdshader
allow: prototypes/09_strategy/shaders/cutscene_script_draw.gdshader.uid
allow: prototypes/09_strategy/shaders/cutscene_script_blend.gdshader
allow: prototypes/09_strategy/shaders/cutscene_script_blend.gdshader.uid
allow: prototypes/09_strategy/tests/cutscene_script_control_api.gd
allow: prototypes/09_strategy/tests/cutscene_script_s2_*.gd
allow: prototypes/09_strategy/tests/cutscene_script_s2_*.gd.uid
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
deny: prototypes/09_strategy/tests/cutscene_script_control_draw.gd
deny: prototypes/09_strategy/tests/cutscene_object_motion_effects.gd
```

上の scope は段階2全体の合計。各小段の PR では、その小段の「触るファイル」にあるものだけを変える（独立レビューで確かめる）。`cutscene_sample.gd`・`cutscene_message.gd` は 2g だけ、`cutscene_canvas.gd` は 2a・2b・2f・2h・2i・2j だけで触る。
触らない：保存形式（作品 JSON の形）、右パネル（段階5）、`cutscene_editor.gd`、画素の関数（getpixel など、段階3）、`obj.effect` の名前の対応表（段階4）、シーンチェンジ・カメラ制御の型（段階6）。既存の試験 `cutscene_script_control_draw.gd`・`cutscene_object_motion_effects.gd` は変えずに合格させる。

---

## 1. 段階2の範囲

| 関数 | 段階2でやること |
|---|---|
| `obj.draw(ox,oy,oz,zoom,alpha,rx,ry,rz)` | 今の写しを作り替え、X・Y軸回転を効かせる。描く先（フレームバッファ／仮想バッファ）・合成モード・サンプラー・カメラの方向を向く、を守る |
| `obj.drawpoly(…)` | 4つの形すべて（3章 3.4） |
| `obj.load(…)` | figure・image・text・text.layout（textlayout も）・movie・movie.frame・movie.info・layer・before・tempbuffer・framebuffer |
| `obj.setfont`・`obj.getfont` | load("text") の書体・大きさ・装飾・色・太字・斜体・字間・行間 |
| `obj.setoption` | drawtarget（tempbuffer［幅・高さ］／framebuffer）・blend（13種＋仮想バッファ用5種、旧形式の数、"force"）・culling・billboard・sampler・draw_state・focus_mode（値を覚えるだけ）・camera_param・camera_focus（受け取って何もしない。段階6） |
| `obj.getoption` | 段階1の仮の値を、setoption した値と物の設定から出す本物の値に替える |
| `obj.copybuffer(先, 元)` | 先：obj・tmp・cache:名前・frm。元：obj・tmp・cache:名前・frm・image:ファイル。長い名前（object・tempbuffer・framebuffer）も同じ意味 |
| `obj.clearbuffer(先[,色])`・`(先,幅,高さ[,色])` | obj・tmp・cache:名前・frm |
| `obj.multiobject(数, 関数)` | 個別オブジェクトとして何回も描く |
| `mes(文字)`・テキストの `<?…?>` | テキストの物の本文の中の Lua を動かし、mes の文字を差し込む |
| 段階1の残り | `clear_global` を再生の頭で呼ぶ。getoption の本物の値 |

段階2でもまだ何もしない：getpixel・putpixel・copypixel・pixeloption・getpixeldata・putpixeldata（段階3）、setanchor（段階5）、getaudio・pixelshader・computeshader・require（段階6）。

---

## 2. 用語（この仕様書での意味）

- **物の画像**（AviUtl の「オブジェクトの画像」）：スクリプトが描くときの元の絵。大きさ `obj.w × obj.h`、中心が原点。最初は物そのものの絵。`load`・`copybuffer("obj",…)`・`clearbuffer("obj",…)` で差し替わる。
- **フレームバッファ（frm）**：画面。下の段の物がすでに描かれた絵。描く先が frm のとき、描いた物は物の出力として画面に重なる。
- **仮想バッファ（tmp）**：スクリプトが自由に描ける見えない絵。中心が原点。
- **キャッシュ（cache:名前）**：名前を付けて取っておける見えない絵。
- **描画リスト**：Lua の文が呼んだ描く命令を、呼んだ順に並べた表。Lua は絵を作らず、このリストを返すだけ。
- **小段**：1つの PR にする作業の単位（2a〜2j）。

---

## 3. 作り方の設計

### 3.1 全体の流れ（設計の芯）

今の作りは「文が値を返し、canvas がその値で描く」。これを保つ。

1. **採時（計算・画面なし）**：`cutscene_object_motion_effects.gd` が今どおり `ScriptControl.apply` を呼ぶ。Lua の文は obj の値を変え、さらに**描画リスト**を作って返す。Lua は絵に触らない。大きさが要る所（`obj.w`・`obj.h`、`load` の戻り値、`text.layout`）は、画面なしで測れる道具（`cutscene_script_assets.gd`）に聞く。
2. **段にする**：`apply` は描画リストを、物のフィルタ効果の並びに入れる1つの段 `{"filter_name": "スクリプト制御(描画)", "script_draw": 描画リスト, …}` にして返す（今の `copy_places` の段を置き換える）。描画リストが空で、物の画像も変えていなければ段を作らない（今の速い道のまま）。
3. **描く（GPU）**：`cutscene_object_filter_chain.gd` がこの段に来たら、新しい部品 `cutscene_script_render.gd`（以下「描き手」）に描画リストと、その時点の絵（前の段までの結果）・物の画素から描画面の画素への変換 `basis` を渡す。描き手は描画リストを「描く回（パス）」に分け、子画面（SubViewport）で順に描き、最後の絵をこの段の出力にする。

こうすると、Lua の実行は今と同じく1コマ1回・画面なしで試験でき、重い描画は GPU 側に閉じ込められる。描く命令が無い文（位置を動かすだけ）は今と同じ速さのまま。

段階3（getpixel など）は Lua の実行中に画素を読む必要があり、この作りでは GPU の絵をすぐ読めない。段階3では小さい絵だけ CPU（Image）で同じ描画リストを実行するなどの別の道を考える（段階2では決めない。描画リストを「ただのデータ」にしておくのはそのため）。

### 3.2 描画リストの形（Lua → GDScript）

Lua の表で返す。数の並びは平らな配列にする（Lua の表を Godot へ渡す変換は数が多いと重いので、入れ子を減らす）。`op` ごとの中身：

| op | 中身 | 意味 |
|---|---|---|
| `"load"` | `img`（番号）、`kind`、`w`・`h`、`args`（kind ごとの引数） | 新しい物の画像 `img` を作る（4章） |
| `"clear"` | `buf`、`w`・`h`（省略可）、`color`（省略で透明） | バッファを消す・大きさを変える |
| `"copy"` | `dst`、`src`（`image:` は先に `load` を出してその `img` を使う） | バッファの中身を写す |
| `"draw"` | `to`、`img`、`v`＝{ox,oy,oz,zoom,alpha,rx,ry,rz}、`d`＝{呼んだ時の obj の値と最後の値の差}、`blend`、`sampler`、`billboard` | 物の画像を描く |
| `"poly"` | `to`、`img`、`form`（1〜8）、`n`（3 か 4）、`data`（平らな数の並び）、`alpha`、`blend`、`sampler`、`culling` | 多角形で描く |
| `"effect"` | 名前と項目の組 | 段階2では記録だけ（今の `obj.effect` の作りはそのまま）。段階4で「描く途中に効果を掛ける」に使う |

リストの外に、`draw_state`（frm に描いたか、または setoption で真にしたか）、`obj_changed`（物の画像を差し替えたか）、`effect_all`（`obj.effect()` を引数なしで呼んだか）、`blend`（最後に使った合成モード）を返す。

`to`・`buf`・`dst`・`src` の名前は `"obj"`・`"tmp"`・`"frm"`・`"cache:名前"` にそろえる（object・tempbuffer・framebuffer の長い名前は Lua 側で短い名前に直す）。

**最後の自動の描画**：文が frm に描かず（`draw_state` が偽）、物の画像を差し替えた（`obj_changed`）ときは、描き手が最後に「物の画像を、最後の obj の値で1回描く」を足す。frm に描かず、差し替えもしていなければ、元の物をそのまま出す（段を作らない。ただし tmp・cache だけに描いた文も同じ）。`setoption("draw_state", true)` だけして何も描かない文は、物を描かない。

**後のフィルタ効果**：frm に描いた（`draw_state` が真）ときは、並びでスクリプト制御より後の効果を外す（AviUtl と同じ）。`effect_all` が真なら、後の効果を描く前（スクリプト制御の段の前）へ移す。自動の描画だけのときは後の効果をそのまま掛ける。並びの入れ替えは `cutscene_object_motion_effects.gd` で行う。

**呼んだ時の値と最後の値の差**：canvas は物を「最後の obj の値（pose）」で置く。draw を呼んだ時の obj の値が最後の値と違う文（`obj.ox = x; obj.draw()` を何度も繰り返す文など）のために、draw ごとに「呼んだ時の値 − 最後の値」（ox・oy・oz・rx・ry・rz・cx・cy・cz、zoom と alpha は比）を `d` に入れ、描き手はそれを引数に足して描く。物の元の絵に既に掛かっている不透明度・拡大・回転は二重に掛けない。

### 3.3 絵の入れ物と、重さ・資源の決まり

**選んだ形：絵はすべて GPU の子画面（SubViewport）の絵（ViewportTexture）として持つ。** Image（CPU の画素）は読み込んだファイルの元データだけに使い、ImageTexture にしてから描く。

理由：回転・遠近・合成モードの描画を CPU でやると遅すぎる。今のフィルタ効果の段も子画面を入れ子にして同じコマの中で順に描いているので、同じ作り方にそろえる。

| 入れ物 | 持ち方 |
|---|---|
| 物の元の絵 | 前の段までの絵（描画面の画素）と、物の画素→描画面の画素の変換 `basis`。新しく描き直さない |
| 読み込んだ画像・図形・動画のコマ | ImageTexture。`cutscene_script_assets.gd` が全部の物で共有して覚える（ファイルの変更時刻も鍵に入れる） |
| 文字（load("text")） | 描き手の子画面に canvas の文字の描き方（Callable で借りる）で描く |
| tmp・cache:名前 | 描き手の子画面。書き込むたびに「版」が1つ進む |
| frm（物の出力） | この段の子画面（描画面と同じ大きさ） |
| 下の絵（frm を読むとき、2h） | canvas が作る、舞台と同じ大きさの子画面 |

**版の考え方**：バッファ（obj・tmp・cache）は「今の版」＝どの絵かを指す。`copybuffer(先, 元)` は描かずに、先の版を元の版と同じ絵に向けるだけ（写す手間なし）。バッファに描くときだけ、新しい子画面を1つ作り、まず前の版の絵（または消す色）を敷き、続けて描く。別のバッファがその版を読むと、その子画面は閉じる。こうして描画リストは「前の回の絵だけを読む回」の並びになり、子画面を呼んだ順に入れ子にすれば（内側が先に描かれる。今のフィルタ効果の段と同じ）、同じコマの中で正しい順に描ける。

**画像の向き**：描画用の頂点の UV は「物の画像の中の 0〜1 の位置」で持つ。絵ごとに「0〜1 の位置→その絵の UV」の変換を1つ持ち、シェーダー `cutscene_script_draw.gdshader` がサンプラー（範囲外の扱い）を 0〜1 の位置で処理してから、その変換で絵を読む。物の元の絵（描画面の画素）も、読み込んだ画像も、tmp の一部分も、同じ形で扱える。

**重さと資源の決まり**：
- 子画面は描き手ごとに使い回す（番号で再利用し、大きさだけ変える）。数が減ったら余りを `queue_free` する。
- 子画面は描画リストと入力の絵が変わったコマだけ `UPDATE_ONCE` にする（止まった場面では描き直さない）。比べるのは描画リストの値と入力の絵の RID。
- 上限（超えた分は描かず、物ごとに1回だけ `print("@warn", …)` 相当のログを出す。止めない）：
  - 1つのバッファの大きさ：縦横 4096 まで（`getinfo("image_max")` と同じ）。
  - 1回の文の描く回（子画面）：32 まで。1つの物の子画面の画素の合計：16,777,216（RGBA で 64 MiB）まで。canvas 全体のスクリプト用の子画面の画素の合計：33,554,432（128 MiB）まで。
  - draw：1回の文で 4096 回。drawpoly：四角形 16384 個（三角形なら 32768 個）、分割後の三角形 131072 個。cache の名前：16 個。下の絵を読む物：1コマ 4 個。
  - 読み込んだ絵の共有の記憶：64 個・合計 16,777,216 画素まで（古い物から捨てる。今の `cutscene_figure.gd` と同じ考え）。
- 解放：描き手は `release()` で子画面とテクスチャの参照を全部捨てる。フィルタ効果の段が作り直されたとき・物が消えたとき・`Canvas.present()`（作品を出し直したとき）に必ず呼ばれるようにする。`present()` では読み込んだ絵の共有の記憶も空にする。
- Lua の命令数の上限は 2a で 300000 に上げた（draw 4096 回の記録が 10万では足りなかったため。9章の判断6A「足りなければ上げる」）。メモリ（8 MiB）・文の大きさ（64 KiB）は段階1のまま。

### 3.4 3D の回転（rx・ry）と drawpoly の描き方

Godot の 2D の `draw_polygon`（頂点・色・UV を渡して三角形で塗る）で描く。3D の物（メッシュ）は使わない。描き手の子画面の中に、命令のまとまり（同じ絵・サンプラー・合成モード）ごとに1つの描き手の部品（Control）を置き、その `_draw` で多角形を描く。

**遠近（奥行きで小さく見せる）**：今の物の Z と同じ強さ、`F = 1024`（`Cuts.STANDARD_DEPTH_FOCUS`）を使う。
- frm に描くとき：頂点（物の画素、物の中心が原点、奥行き z）を、まず `basis` で描画面へ写した点 `p` にし、`k = (F + 物のZ) / (F + 物のZ + z)` を求めて、`c + (p − c) × k` に置く。`c` は舞台の中心を、物と同じカメラ・描画面の変換で写した点。こうすると、物の Z の遠近と頂点ごとの奥行きがつながる。
- tmp・cache に描くとき：物の位置などは使わず、バッファの中心を原点に `中心 + (x, y) × F / (F + z)`。
- `F + 奥行き` が 1 以下になる頂点を含む面は描かない（カメラの後ろ）。

**draw の rx・ry**：今の物の X・Y軸回転（`Cuts.standard_matrix`、遠近なしの正面からの投影）と同じ式で回す。こうすると `obj.draw()`（引数なし）と、物そのものの見た目が一致する。rz は中心の回り、zoom・alpha はそのまま、oz は上の `k` で縮める。回した結果、面の幅がほぼ 0（|行列式| < 1e-6）なら描かない。

**drawpoly の四角形**：4つの頂点の z が全部同じなら、写した形は平行四辺形の仲間（アフィン）なので、2つの三角形でそのまま描く。z が違うときは、UV が斜めにずれて見えないように、四角形を 8×8 の格子に分け、格子の点ごとに位置と UV を計算して描く（Godot の 2D は UV を画面上でまっすぐ補間するため）。三角形（頂点数3）は同じ考えで 4 段に分ける。

**裏面（culling）**：写した後の画面の上で、頂点 0→1→2(→3) が時計回り（画面は下向きが y の正）なら表。culling が真（1 か true）で裏なら描かない。

**カメラの方向を向く（billboard）**：今のカメラは正面固定なので、1 は ry を、2 は rx と ry を、3 は rx・ry・rz（カメラの傾きの分）を打ち消す、の近い形にする。

**サンプラー**：`clip`（範囲外は透明。draw の既定）、`clamp`（範囲外は端の色。drawpoly の既定）、`loop`（くり返し）、`mirror`（折り返しのくり返し）、`dot`（拡大しても補間しない。範囲外は透明）。くり返しと範囲外はシェーダーが 0〜1 の位置で処理し、`dot` は部品の `texture_filter` を NEAREST にする。drawpoly に引数で UV を渡したときは、UV を画像の範囲に収める。

**drawpoly の形**（form 番号は描画リストの中だけの番号）：
1. 引数で1枚：`drawpoly(x0,y0,z0, …, x3,y3,z3[, u0,v0, …, u3,v3][, alpha])`。UV は物の画像の画素。省くと画像全体（0,0 / w,0 / w,h / 0,h）。
2. 四角形の表の並び：`drawpoly({{…},{…}}[, alpha])`。中の表の数の個数で見分ける：20＝頂点＋UV（画素）、32＝頂点＋UV＋法線、28＝頂点＋色（r,g,b,a を頂点ごと）、40＝頂点＋色＋法線。
3. 頂点の表の並び：`drawpoly({{x,y,z,…},…}[, 頂点数, alpha])`。中の表の個数で見分ける：5＝位置＋UV（0〜1）、8＝位置＋UV＋法線、7＝位置＋色、10＝位置＋色＋法線。頂点数は 4（既定、四角形）か 3（三角形）。並びの数が頂点数で割り切れない余りは捨てる。
4. 色の形（2・3の色つき）：色は 0〜1 の「透明度を掛け済み」の値。物の画像は使わず、その色で塗る（描き手で透明度を掛けない色に直す：a>0 なら r/a など）。
- 2と3の見分け：最初の中の表の個数で決める。違う形が混ざっていたら、最初の形と同じ個数の表だけ使い、残りは捨てる。
- 法線は段階2では使わない（光の計算はしない）。

**合成モード**：
- tmp・cache に描くとき：none＝普通に重ねる、add・sub・mul は Godot の描き方（blend_add・blend_sub・blend_mul）、screen・overlay・light・dark・brightness・chroma・shadow・light_dark・diff は、まとまりの前に BackBufferCopy（それまでの絵を写す部品）を置き、シェーダーが下の絵を読んで今ある `au2_blend`（`cutscene_object_filter_space.gdshaderinc`、13種）で混ぜる。仮想バッファ用の alpha_add・alpha_add2・rgba_add は加算、alpha_max は普通、alpha_sub は下の絵の透明度を減らす、の近い形でよい。
- frm に描くとき：物の中の描画は上と同じにし、さらに物の出力を下の段へ重ねる合成を、最後に使った合成モードにする（帯の合成モードが「通常」のとき、または "force" のとき）。今の物の出力が持つ5種（通常・加算・減算・乗算・スクリーン）に直せないモードは「通常」にする（おおよそ）。
- 旧形式の数（0〜12）は、上の13種の並びの順に読む。

### 3.5 ファイルを読む安全の決まり（2e で作る。2f・2i・2j も同じ道を通る）

`cutscene_script_assets.gd` の1つの関数 `resolve(path)` だけが、スクリプトから渡されたファイル名を本物の場所に直す。ほかの所でファイル名を直接開かない。
- 基準の場所は **作品のフォルダ**。今は作品の素材を読む基準と同じ `res://data/strategy/`（canvas の `SOURCE_BASE` のフォルダ）。後で世界ごとのフォルダに変わるとき1か所で替えられるよう、`root` の値として持つ（試験では一時フォルダに替えられる）。
- 相対の名前は作品のフォルダからの場所として読む。区切り `\` は `/` に直し、`.`・`..` を畳んでから（`bundled_path.gd` の `normalize`・`is_inside` を使う）、作品のフォルダの中（中そのものを含む）でなければ断る。
- 断る名前：作品のフォルダの外の絶対の場所、`user://` で外を指すもの、`//server`・`\\server` の形、ドライブ名以外の `:`（Windows の別の流れ `a.png:x` を防ぐ）、空・制御文字を含むもの。
- 読める種類：画像は png・jpg・jpeg・webp・bmp・tga・svg、コマ送り素材は 2j の決まり。ほかの拡張子は断る。
- ファイルの大きさ 64 MiB まで、画像の縦横 4096 まで。超えたら断る。
- `res://` のものは書き出したゲームでも読めるように、今の `Rig.read_image` と同じく `ResourceLoader` を先に使う。
- 書き込む関数は作らない。シンボリックリンク（別の場所を指すファイル）の先はたどって確かめない（今の `bundled_path.gd` と同じ限界。報告に書く）。
- 断った・読めなかったときは `false`（movie 系は 0）を返し、物の画像は変えない。ログは同じファイル名で1回だけ。

### 3.6 大きさを測る道具（Lua から呼ぶ）

`cutscene_script_assets.gd` に、画面なしで動く `measure(kind, args) -> Array` を置く。Lua からは、`run` の前に LuaAPI の `push_variant` で渡した関数として呼ぶ（Callable を Lua の関数として呼べることを最初の小段で確かめる。だめなら、Lua が「測ってほしい物」を返して GDScript が測り、もう一度 Lua を動かす2回の実行にする。どちらにしたかを報告に書く）。
- `"object"`：物の元の画像の大きさ。採時に `kind`・帯・pose から測る：立ち絵＝絵の大きさ（ヘッダーだけ読み、覚える）、コマ送り＝1コマの大きさ、図形＝図形の大きさ、テキスト＝4章の文字の測り方、メッセージ窓＝幅・高さ、背景・演出・選択肢・粒子＝舞台の大きさ（1920×1080）×拡大率。測れなければ 0,0。
- `"image"`：w, h（読めなければ 0, 0）。`"text"`：w, h, cx, cy。`"movie"`：総時間・総コマ数・コマの速さ・w・h。
- 1回の文で 256 回まで。結果は同じ入力なら同じ（覚えておく）。

描き手は、Lua の w・h と canvas が知っている物の範囲が少しずれても困らないよう、物の元の画像の UV を「0〜1 の位置 × canvas の物の範囲」で写す（Lua の w・h で割ってから使う）。

---

## 4. 関数ごとの決まり

### 4.1 draw
`obj.draw([ox, oy, oz, zoom, alpha, rx, ry, rz])`：省いた値は 0（zoom・alpha は 1）。描く先は setoption の drawtarget（既定 frm）。frm：物の位置・拡大・回転・不透明度に、引数を足して（zoom・alpha は掛けて）描く。tmp：物の位置などは使わず、バッファの中心から引数の位置に、引数の拡大・回転・不透明度だけで描く。今の物の画像を描く（load した後なら読み込んだ絵）。

### 4.2 load
`obj.load([種類,] …)`：種類を省くと、最初の引数の形から推す（数なら "layer"、拡張子が画像なら "image"、コマ送り素材なら "movie"、それ以外の文字は "text"）。成功したら物の画像を差し替え、`obj.w`・`obj.h` を新しい大きさにし、`obj.cx`・`obj.cy` は 0 に戻す（text の揃え指定は 4.3）。
- `"figure", 名前[, 色, 大きさ, 線の幅, 角丸, 縦横比]`：名前は `Cuts.FIGURE_TYPES`（円・四角形・三角形・五角形・六角形・星型・ハート・背景）か、作品のフォルダの SVG。色の既定は白、大きさの既定は 100、線の幅 0 は塗りつぶし。縦横比は今の図形と同じ向き（正で横が縮む）。描くのは今の `cutscene_figure.gd` の図形の作り方。w・h は大きさと縦横比から Lua で出す（測る道具は SVG だけ）。
- `"image", ファイル`：3.5 の決まりで読む。
- `"text", 文字[, 速さ, 時間, 揃え]` と `"text.layout"`（`"textlayout"`）：4.3。
- `"movie"`・`"movie.frame"`・`"movie.info"`：2j（9章の判断3）。
- `"layer", 段[, 効果]`：その段（1 から）に今いる物の出力の絵。効果が真ならその物のフィルタ効果の後の絵、偽なら前の絵。大きさは舞台の大きさ（その物が画面のどこにいるかを含んだ絵。9章の判断7）。自分の段・段が無い・その段に物が無い・段が範囲外なら false。
- `"before"`：自分の段のすぐ上の番号（段 − 1）の物を、効果ありで読むのと同じに扱う（おおよそ）。無ければ false。
- `"tempbuffer"[, x, y, w, h]`：tmp の今の版（範囲を付けたらその部分、左上が原点の画素）。tmp がまだ無ければ false。
- `"framebuffer"[, x, y, w, h][, 透明度を保つ]`：下の絵（2h）。範囲は画面の画素（左上が原点）。透明度を保つが偽（既定）なら、透明な所も不透明にする。

### 4.3 文字：setfont・getfont・load("text")
- `obj.setfont(名前, 大きさ[, 装飾, 色1, 色2, 太字, 斜体, 字間, 行間])`：1回の文の中だけ効く。名前は OS の書体の名前（今の `TextFace.styled` の SystemFont）か、作品のフォルダの書体ファイル（3.5 の決まり、拡張子 ttf・otf・woff・woff2）。空は既定の書体。装飾は今のテキストの物と同じ 0〜6（標準・影付き・影付き(薄)・縁取り・縁取り(細)・縁取り(太)・縁取り(角)）。色の既定は白と黒。
- `obj.getfont()`：setfont と同じ並びで今の値を返す。名前の既定は ""。
- `load("text", 文字[, 速さ, 時間, 揃え])`：今の書体で文字を絵にする。テキストの物と同じ印（`<#色>`・`<<`、改行）を読み、大きさの印 `<s大きさ[,書体]>` も読む（読めない印は文字のまま）。速さと時間を渡すと「時間 × 速さ」文字まで出す。揃え（0〜17）を渡すと、文字の絵の中心の位置を `obj.cx`・`obj.cy` に入れる（横書き 0〜8 は左上・中央・右下などの9通り、縦書き 9〜17 は横書きの近い揃えで代用してよい）。文字が空なら false。テキストの物の上では使えない（false）。
- `load("text.layout", …)`：同じ引数で、絵を作らずに w, h（揃えを渡したら cx, cy も）を返す。物の画像は変えない。
- 測った大きさと描いた絵の大きさは、縁取り・影も含めて ±2 画素で一致させる（測るのは `TextFace` の静的な関数、描くのは canvas の文字の描き方を Callable で借りる）。

### 4.4 setoption・getoption
- setoption の値は1回の文の中だけ覚える（文ごとに既定に戻る）。知らない名前は何もしない。
- drawtarget："framebuffer"／"frm" → frm。"tempbuffer"／"tmp"[, w, h] → tmp。w・h を渡したら、その大きさの透明な tmp を新しく作る（版が進む）。w・h が無く tmp もまだ無ければ、描くときに何もしない。
- getoption の本物の値：`drawtarget`（"tempbuffer"／"framebuffer"）、`blend`（setoption した値そのもの。まだなら段階1と同じ 0）、`culling`・`billboard`（setoption した値。まだなら段階1と同じ）、`draw_state`、`multi_object`（multiobject の中だけ true）、`enable_camera`（帯の見出しの「カメラ制御の対象」）、`clipping_upper_object`（見出しの「上のオブジェクトでクリッピング」）、`camera_param`（setoption した表。まだなら段階1の既定）。`camera_mode`・`group_info`・`enable_group`・`clipping_object`・`script_name`・`gui` は、採時に分かる値があれば入れ、無ければ段階1のまま。値を渡すのは `context`（`cutscene_object_motion_effects.gd`）。

### 4.5 copybuffer・clearbuffer
- `copybuffer(先, 元)`：先の大きさは元の大きさになる。成功で true。
  - 元 `"image:ファイル"`：3.5 の決まりで読んだ画像。
  - 元 `"frm"`：下の絵（2h）。先 `"frm"`：元の大きさが画面と同じときだけ、元の絵を画面の左上に合わせて物の出力に重ねる（下の段を消しはしない。おおよそ）。違えば false。
  - 先 `"obj"`：物の画像を差し替える（`obj.w`・`obj.h` も替わる）。
- `clearbuffer(先[, 色])`・`clearbuffer(先, w, h[, 色])`：色を省くと透明。obj・tmp・cache は大きさを変えて（渡したとき）その色で埋める。`"frm"` は大きさを変えられない。色を渡したら、物の出力の一番下にその色の画面いっぱいの四角を敷く（下の段を覆う）。透明で消すことは、下の段を消せないので何もせずログを1回出す（おおよそ）。
- cache の名前は1回の文の中だけ有効（9章の判断2）。

### 4.6 multiobject
`obj.multiobject(数, 関数)`：数は 0〜4096 に収める。0 から 数−1 まで、`obj.index` をその番号、`obj.num` を数、`getoption("multi_object")` を true にして関数を呼ぶ。毎回、呼ぶ前に obj の値（ox・oy・oz・rx・ry・rz・zoom・alpha・aspect・cx・cy・cz・sx・sy）と物の画像を覚えておき、呼んだ後に「その時の物の画像を、その時の obj の値で1回 frm に描く」（関数の中で自分で frm に描いたときは足さない）。その後で覚えた値に戻す。終わったら index・num を元に戻し、1回でも描いていれば `draw_state` を真にする。関数が返した時間のずらし（秒）は段階2では使わない（obj.time を変えない。おおよそ）。個別オブジェクトごとに後のフィルタ効果を掛けることはしない（おおよそ）。

### 4.7 mes とテキストの中の `<?…?>`
- テキストの物の本文の `<?` と `?>` の間を Lua の文として動かす。1つの本文の中の全部のかたまりは、上から順に1回の実行で動かし、変数を共有する。`mes(文字)`（`obj.mes` も同じ）は、今のかたまりの位置に文字を足す。かたまりは消え、足した文字に置き換わる。足した文字の中の `<#色>` などの印は、今までどおり読む（文字送りの前に置き換えるため）。
- obj の値はそのテキストの物の値（時刻・コマなど）。本文の大きさは 64 KiB まで、かたまりは 64 個まで。誤りのときは、そのかたまり以降を空にしてログを出す（止めない）。`?>` が無い `<?` は文字のまま。
- 置き換える場所は `cutscene_sample.gd` の `_sample_text`（文字送りの `Message.reveal_text` の前）。Lua を動かす関数は `ScriptControl.expand_text(本文, 値) -> String`。
- テキストの物以外のスクリプト制御で `mes` を呼んでも何もしない（今と同じ）。

### 4.8 段階1の残り
- `ScriptControl.clear_global()` を、`Canvas.present()`（作品を出し直したとき）と、`seek` で時刻 0 に戻したとき（再生の頭）に呼ぶ。
- getoption の本物の値は 4.4。

---

## 5. 小段の一覧

各小段は1つの PR。作業ブランチは `<担当の接頭辞>/2673-stage2<記号>`（例 `claude/2673-stage2a`）。起点は前の小段が入った本線（2a だけは段階1の PR が入った本線）。どの小段も「既存の `cutscene_script_control_draw.gd`・`cutscene_script_control_api.gd`・`cutscene_object_motion_effects.gd` が今どおり合格」を合格条件に含む。画素の試験は今の `cutscene_script_control_draw.gd` と同じやり方（画面ありで実行し、`Canvas` と `PreviewCanvas` の両方で、帯を出して数コマ待ち、画面の画素を読む。許す差は色の各成分 3／255、位置は ±2 画素）。読み込みに使う画像は試験の中で一時フォルダに作り、作品のフォルダ（`root`）をそこへ替えて試す（素材をリポジトリに入れない）。

| 小段 | 中身 | 依存 |
|---|---|---|
| 2a | setoption・getoption の本物の値、clear_global、描画リストの記録（Lua だけ） | 段階1 |
| 2b | 描き手の土台と draw（rx・ry・合成・サンプラー・billboard、後の効果の扱い） | 2a |
| 2c | drawpoly の全部の形、遠近、裏面 | 2b |
| 2d | tmp・cache・copybuffer・clearbuffer・load("tempbuffer")・版 | 2c |
| 2e | ファイルを読む安全の決まり、大きさを測る道具、load("figure")・load("image")・"image:" | 2d |
| 2f | setfont・getfont・load("text")・text.layout | 2e |
| 2g | multiobject、mes と `<?…?>` | 2f |
| 2h | フレームバッファ（下の絵）：load("framebuffer")・frm の copy・clear | 2g |
| 2i | load("layer")・load("before") | 2h |
| 2j | movie・movie.frame・movie.info | 2i（判断3の答え） |

### 2a 設定の値と描画リストの記録（画面なし）
触るファイル：`cutscene_script_control.gd`、`cutscene_object_motion_effects.gd`（context に見出しの値を渡す）、`cutscene_canvas.gd`（`present` と時刻 0 の `seek` で `clear_global`）、試験 `tests/cutscene_script_control_api.gd`（段階1の試験に足す。段階1の期待値は変えない）。
作ること：4.4 の setoption の記録と getoption、3.2 の描画リストを Lua で作って `run` の結果に入れる（`draw`・`poly`・`clear`・`copy`・`load` の op。この小段では描かない。`apply` は今の写しの作りのまま）。obj.draw・drawpoly の引数の読み方と上限、drawpoly の形の見分け（3.4）もここで作る。
合格の試験（画面なし）：
1. `setoption("drawtarget","tempbuffer",100,50)` の後 `getoption("drawtarget")=="tempbuffer"`、`setoption("blend","add")` の後 `getoption("blend")=="add"`、何もしなければ段階1の値（blend 0 など）。
2. `setoption("draw_state", true)` が getoption と結果の `draw_state` に出る。
3. draw 2回・drawpoly（4つの形それぞれ）・clearbuffer・copybuffer の文で、描画リストの op の並び・`to`・`form`・`n`・数の個数が期待どおり。混ざった形は最初の形だけ。割り切れない余りは捨てる。
4. 上限：draw 5000 回で 4096 個、四角形 20000 個で 16384 個、文は誤りにならない。
5. `obj.ox=-300; obj.draw(); obj.ox=300; obj.draw()` で、1つ目の `d.ox` が −600、2つ目が 0。
6. `global.a = 1` の後に `Canvas.present()` を呼ぶと、別の文から `global.a` が nil。
7. 見出しの「カメラ制御の対象」を切った帯で `getoption("enable_camera")==false`。

### 2b 描き手の土台と draw
触るファイル：新しい `cutscene_script_render.gd`（と .uid）、新しいシェーダー `shaders/cutscene_script_draw.gdshader`（と .uid）、`cutscene_object_filter_chain.gd`（「スクリプト制御(描画)」の段で描き手を使う。`SCRIPT_COPIES` の段は使わなくなるが、`ENTRY_COPIES` などほかの写しは変えない）、`cutscene_script_control.gd`（`apply` が新しい段を返す、`obj.w`・`obj.h` の仮の値）、`cutscene_object_motion_effects.gd`（後の効果を外す・前へ移す）、`cutscene_canvas.gd`（描き手が要る値を渡す範囲だけ）、試験 `tests/cutscene_script_s2_draw.gd`。
作ること：3.1〜3.4 の作りのうち、描く先が frm の draw と、最後の自動の描画。子画面の使い回し・`UPDATE_ONCE` の決まり・上限・`release`。obj.w・obj.h は、この小段では物の範囲を描き手が知っているので、Lua には `context` で渡せる分（メッセージ窓の幅・高さ、図形の大きさ）だけ入れ、残りは 2e の測る道具で埋める。
合格の試験（画素。物は今の試験と同じ、中心 800,400・幅 400・高さ 200 の不透明なメッセージ窓）：
1. `obj.draw(0,0,0,1,1,60)`：縦が半分。(800,400±40) は塗られ、(800,400±70) は空。
2. `obj.draw(0,0,0,1,1,0,60)`：横が半分。(800±80,400) は塗られ、(800±130,400) は空。
3. `obj.draw(0,0,0,1,1,90)`：何も見えない。
4. `obj.ox=-300; obj.draw(); obj.ox=300; obj.draw()`：x 500 と 1100 の所に写し、800 は空。
5. 描く命令の無い文（`obj.ox = 10`）では、描き手の子画面が1つも作られない（木の中の子画面の数を数える）。
6. `obj.setoption("draw_state", true)` だけ：何も見えない。
7. スクリプト制御の後に色調補正（明るさを上げる）を付けた物：`obj.draw()` では明るくならない。先頭に `obj.effect()` を書くと明るくなる。描かない文では明るくなる。
8. 下の段に青い窓を置き、上の物で `obj.setoption("blend","add"); obj.draw()`：重なりの色が足し算の色。
9. `obj.setoption("billboard",3); obj.draw(0,0,0,1,1,60)`：縦が元の高さのまま。
10. 同じ文のまま 10 コマ進めても、描き手の子画面の数が増えない。物を消すと（帯の無い作品を出す）、子画面がすべて木から外れる。
11. 既存の `cutscene_script_control_draw.gd` の obj.draw の画素の試験が変えずに合格。

### 2c drawpoly
触るファイル：`cutscene_script_render.gd`、`cutscene_script_draw.gdshader`、`cutscene_script_control.gd`（必要な範囲）、試験 `tests/cutscene_script_s2_poly.gd`。
作ること：3.4 の drawpoly のすべて（遠近・格子に分ける・裏面・サンプラー・色の形）。
合格の試験（画素。色の分かれた絵が要る所は、試験で作った左半分赤・右半分青の 200×100 の PNG を立ち絵として置く）：
1. `drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0)`：物の中心に 100×100 の四角、(中心±70) は空。
2. UV で左半分だけ：四角の中が全部赤。
3. 色の形（頂点の表 `{x,y,z,1,0,0,1}` ×4）：赤い四角（絵の色を使わない）。
4. 三角形（頂点数3）：三角形の内側の点は塗られ、斜めの辺の外側の点は空。
5. 4点とも z=1024：大きさが半分（舞台の中心へ寄る分も含めて期待の位置を計算する）。
6. 奥だけ z を大きくした台形：手前の辺は端まで塗られ、同じ x の奥の辺は空。格子に分けたので、四角の中心の色が UV の中心の色（左右の境）になっている。
7. `setoption("culling",1)` で反時計回りの四角は描かれず、時計回りは描かれる。
8. `setoption("sampler","loop")` で UV を 0〜2w にした四角：右半分にも赤と青がくり返す。`clamp` では右の外側が端の色（青）。draw の既定 `clip` では外側が透明。
9. 四角形 20000 個：落ちずに 16384 個まで描く。

### 2d 仮想バッファ・キャッシュ・copybuffer・clearbuffer
触るファイル：`cutscene_script_render.gd`、`cutscene_script_control.gd`、`cutscene_script_draw.gdshader`、`cutscene_script_blend.gdshader`（合成モード。下の絵を読む合成を分けた、2026-12-21 追記）、`cutscene_object_filter_chain.gd`（解放・再描画の呼び出し）、試験 `tests/cutscene_script_s2_buffers.gd`。
作ること：3.3 の版と子画面の入れ子、tmp・cache への描画（物の位置を使わない）、load("tempbuffer")、obj・tmp・cache の copybuffer・clearbuffer、tmp・cache の合成モード。
合格の試験（画素）：
1. `setoption("drawtarget","tempbuffer",800,400); obj.draw(-200,0); obj.draw(200,0); obj.load("tempbuffer"); setoption("drawtarget","framebuffer"); obj.draw()`：2つの窓が並んで見え、`obj.w==800`。
2. `obj.ox=300` の後に tmp へ描いても、tmp の中では中心に描かれる（読み直して描いた結果で確かめる）。
3. `copybuffer("cache:a","obj"); clearbuffer("obj"); copybuffer("obj","cache:a")`：元の窓が見える。
4. `clearbuffer("obj",50,50,0xff0000)`：50×50 の赤い四角、`obj.w==50`。
5. `load("tempbuffer",0,0,100,100)`：tmp の左上の部分だけ。
6. tmp に重なる2回を `blend "add"` で：重なりが足し算の色。`"screen"` でもスクリーンの色（BackBufferCopy の道が動く）。
7. cache の名前 17 個目は false。4097×10 の clearbuffer は 4096 に収める。
8. 描く回が 32 を超える文：落ちずに 32 回まで描き、ログが1回出る。

### 2e 読み込みの安全と図形・画像
触るファイル：新しい `cutscene_script_assets.gd`（と .uid）、`cutscene_script_control.gd`（測る道具を Lua に渡す、load・copybuffer の "image:"）、`cutscene_script_render.gd`、`cutscene_canvas.gd`（`present` で共有の記憶を空にする）、試験 `tests/cutscene_script_s2_load.gd`。
作ること：3.5・3.6、load("figure")・load("image")、copybuffer の "image:"、obj.w・obj.h の測り方（"object"）。
合格の試験：
1. （画面なし）`resolve`：`a.png`・`sub/a.png`・`sub/../a.png` は中、`../a.png`・作品のフォルダの外の絶対の場所・`C:/Windows/win.ini`・`//server/a.png`・`\\server\a.png`・`a.png:x`・`a.txt`・空は断る。
2. （画面なし）大きさを測る：試験で作った 30×20 の PNG で `load("image","x.png")` が true、`obj.w==30`、`obj.h==20`。無いファイルは false で w・h は前のまま。4097×1 の画像は false。
3. 立ち絵の物で、文の頭の `obj.w`・`obj.h` が絵の大きさ。
4. （画素）`load("figure","円",0xffffff,100)`：中心が白、(±45,±45) は透明、`obj.w==100`。`"四角形"` の線の幅 10：中心は透明、辺は白。
5. （画素）`load("image","x.png")` の後 `obj.draw()`：画像の色が見える。`copybuffer("obj","image:x.png")` も同じ。
6. 同じ画像を2つの物で読んでも、共有の記憶の数は1。`present()` で 0。

### 2f 文字
触るファイル：`cutscene_script_assets.gd`（文字の測り方）、`cutscene_script_render.gd`、`cutscene_script_control.gd`、`cutscene_canvas.gd`（文字の描き方を Callable で渡す範囲）、`cutscene_object_motion_effects.gd`（テキストの物の印を渡す、2026-12-21 追記）、試験 `tests/cutscene_script_s2_text.gd`。
作ること：4.3。
合格の試験：
1. （画面なし）`getfont()` の既定（名前 ""）、`setfont("",40,3,0xff0000,0x000000)` の後は同じ値が返る。次の文では既定に戻る。
2. （画面なし）`load("text.layout","あいう")` が w>0・h>0 を返し、`obj.w` は変わらない。揃え 4 を渡すと4つ返る。
3. （画素）`setfont("",60,0,0xffffff); obj.load("text","AB")`：測った w・h の四角の中に白い画素があり、その外（±3 画素より外）には無い。
4. （画素）`load("text","<#ff0000>A")`：赤い画素がある。
5. `load("text","AB",1,0)`：0 文字なので false。テキストの物の上で `load("text",…)` は false。

### 2g multiobject と mes
触るファイル：`cutscene_script_control.gd`（multiobject、`expand_text`）、`cutscene_sample.gd`（`_sample_text` で `expand_text` を呼ぶ所だけ）、`cutscene_message.gd`（`<?` を印として扱う必要があれば）、試験 `tests/cutscene_script_s2_multi.gd`。
作ること：4.6・4.7。
合格の試験：
1. （画面なし）multiobject の中で `obj.index` が 0〜4、`getoption("multi_object")` が true、終わった後は index・num・ox が元に戻る。描画リストに draw が5つ。
2. （画素）`obj.multiobject(5, function() obj.load("figure","円",0xffffff,40); obj.ox = (obj.index-2)*100 end)`：x が 600・700・800・900・1000 の所に白い円。
3. （画面なし）本文 `A<?mes("B")?>C` のテキストの物を採時すると、表示の文字が `ABC`。`<?n=1?><?mes(tostring(n+1))?>` が `2`（かたまりの間で変数を共有）。`<?mes(string.format("%d", obj.frame))?>` がコマの番号。
4. （画面なし）誤りのかたまり `<?error("x")?>` があっても、前の文字は出る。`?>` の無い `<?` は文字のまま。
5. AviUtl2 の説明書の「個別オブジェクトとして複数描く」型の文（文字の表を1文字ずつ load して横に並べる）がそのまま動く（画素で、横に並んだ文字の白い画素の塊が文字の数だけある）。

### 2h フレームバッファ（下の絵）
触るファイル：`cutscene_canvas.gd`（下の絵の子画面）、`cutscene_script_render.gd`、`cutscene_script_control.gd`、`cutscene_script_assets.gd`（読む物を1コマ4個まで数える）、`cutscene_object_motion_effects.gd`（数える鍵を渡す）（2026-12-21 追記）、試験 `tests/cutscene_script_s2_frame.gd`。
作ること：下の絵＝この物より下の段の物を重なり順に描いた、舞台と同じ大きさの子画面。描画面を持つ物はその出力の絵を（合成モード付きで）、持たない物（背景など）は `_draw_object` でもう一度描く。下の絵が要る物だけ作り、要らなくなったら捨てる。load("framebuffer")、copybuffer の "frm"（元・先）、clearbuffer("frm")。動く場面で1コマ遅れることは許す（止まった場面では正しいこと）。
合格の試験（画素。下の段に青い窓、上の段にスクリプトの物）：
1. `obj.load("framebuffer"); obj.draw(0,300)`：青い窓の写しが 300 下に見える。
2. `copybuffer("tmp","frm"); obj.load("tempbuffer",600,300,400,200); obj.draw()`：同じ。
3. 透明度を保たない（既定）と、下の絵の透明な所が黒く不透明になる。保つと透明のまま。
4. `clearbuffer("frm",0x00ff00)`：画面全体が緑（青い窓も隠れる）。
5. 大きさの違う tmp からの `copybuffer("frm","tmp")` は false。
6. 下の絵を読む物を6つ置くと、5つ目以降は false でログが1回出る。

### 2i レイヤーと直前
触るファイル：`cutscene_canvas.gd`（ほかの段の物の出力の絵を描き手へ渡す）、`cutscene_script_render.gd`、`cutscene_script_control.gd`、`cutscene_script_assets.gd`（段の絵を1コマ8種類まで数える）、`cutscene_object_motion_effects.gd`・`cutscene_sample.gd`（作品を渡して段の表を作る）（2026-12-21 追記）、試験 `tests/cutscene_script_s2_layer.gd`。
作ること：4.2 の layer・before。ほかの段の物の絵は、その物の出力（効果の前／後）の絵を参照する。互いに読み合う物があっても止まらない（前のコマの絵を読むことになってよい）。
合格の試験（画素）：
1. 段1に青い窓、段2のスクリプトの物で `obj.load("layer",1); obj.draw(0,300)`：青い窓の写しが 300 下。
2. 段1の窓に色調補正を付け、`load("layer",1,true)` では補正後の色、`false` では補正前の色。
3. 物の無い段・自分の段は false。
4. 段1と段2が互いに `load("layer")` しても、10 コマ進めて落ちない。
5. `load("before")` が段 − 1 の物を読む。

### 2j 動画
触るファイル：`cutscene_script_assets.gd`、`cutscene_script_render.gd`、`cutscene_script_control.gd`、`cutscene_canvas.gd`（必要な範囲）、試験 `tests/cutscene_script_s2_movie.gd`。
作ること：9章の判断3の答えに従う。おすすめ（A）の場合：作品のフォルダの中の「コマ送り」の素材（今のコマ送りの物と同じ形の JSON、`cutscene_frame_clip.gd` の `valid` で確かめる）を動画として読む。`"movie", ファイル[, 秒]`（省けば物の時刻）でそのコマを物の画像にし、総時間を返す。`"movie.frame", ファイル[, コマ]` で総コマ数を返す。`"movie.info", ファイル` はコマ数・速さ・1 を返し、物の画像は変えない。mp4・webm などの本物の動画ファイルは、今は 0 を返す（動画の物が再生につながった後の別の Issue で対応）。
合格の試験：
1. （画面なし）3コマ・10 コマ/秒の素材で `movie.info` が 3, 10, 1、`movie.frame` が 3、`movie` が 0.3。
2. （画素）コマごとに色の違う素材で、秒 0.15 のときに2コマ目の色。
3. `.mp4` は 0、物の画像は変わらない。作品のフォルダの外は 0。

---

## 6. 試験の動かし方
- 画面なし：`<console.exe> --headless --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 画素の試験（画面あり）：`<console.exe> --path prototypes/09_strategy --script res://tests/<名前>.gd`
- 報告には、試験ごとの合格・不合格の数と、不合格の抜粋だけを書く。Windows の作業PCで動かした結果を必ず入れる。

## 7. 報告に書くこと（小段ごと）
変えたファイル、`tools/check_scope.py` の結果、試験の結果、AviUtl2 と違う所（「おおよそ」で近い形にした所）の一覧、Callable を Lua から呼べたか（2a・2e）、上限で止めた所、次の小段への申し送り。

## 8. 独立レビューで見ること
- Lua が絵やファイルに直接触っていないこと（描画リストを返すだけ。ファイルは `resolve` だけ）。
- 子画面の数が増え続けないこと、`release` の漏れが無いこと、止まった場面で描き直していないこと。
- 3.5 の安全の決まりを全部の読み込み（image・figure の SVG・書体・動画・"image:"）が通っていること。
- 既存の試験を変えていないこと。

---

## 9. 作者に決めてほしいこと（選択肢・理由・おすすめ）

**決定（作者 2026-12-20）：8点ともおすすめの A。**

1. **3D の見え方**（rx・ry と drawpoly の奥行き）
   - A（おすすめ）：draw の rx・ry は今の物と同じ「遠近なし」（正面からまっすぐ見た形）、drawpoly の頂点の奥行きは「遠近あり」（今の Z と同じ強さで、遠いほど小さい）。理由：`obj.draw()` と物そのものの見た目がそろい、drawpoly の立方体などは立体に見える。
   - B：両方「遠近あり」。AviUtl の見た目に近いが、物そのものの X・Y軸回転（遠近なし）と draw の写しの見た目がずれる。そろえるなら物の回転も直す別の作業が要る。
2. **仮想バッファ（tmp）・キャッシュ（cache）を物どうしで共有するか**
   - A（おすすめ）：物ごと・1回の文の中だけ。理由：作りが単純で、描く順番の心配がない。ほとんどのスクリプトは自分の中だけで使う。
   - B：全部の物で共有（AviUtl と同じ）。ある物が描いた tmp を別の物が読める。ただし物の描く順番を GPU の上でそろえる作りが大きくなり、1コマ遅れも起きやすい。
3. **動画（load("movie")）**
   - A（おすすめ）：作品の中の「コマ送り」の素材だけを動画として読み、mp4 などの本物の動画ファイルは今は「読めない（0）」を返す。理由：今の本物の動画の部品（FFmpeg を使う）はまだ再生の画面につながっておらず、読むのに時間がかかる（スクリプトの中ですぐ絵を返せない）。
   - B：本物の動画も、今の動画の部品につないで読む。最初の何コマかは空になり、重い。動画の物が再生につながった後のほうが安全。
   - C：段階2では動画を作らない（2j を後回し）。
4. **読み込める場所**
   - A（おすすめ）：作品のフォルダ（今は `data/strategy`）の中だけ。理由：配った作品を遊ぶ人の PC の、ほかのファイルを読まれない。
   - B：A に加えて、素材ライブラリ（エディターが決めた素材の置き場）も許す。素材を作品へ写さずに使えるが、配った後に無いファイルを指しやすい。
5. **load → effect → draw の順番**（読み込んだ図形にぼかしを掛けてから描く、など）
   - A（おすすめ）：段階4（effect の段）で作る。段階2では描画リストに effect の位置を記録だけして、効果は今どおり「スクリプト制御の段の前」で掛ける。理由：段階2が大きくなりすぎない。記録しておくので段階4で作り直しにならない。
   - B：段階2に入れる（2k を足す）。よく使われる書き方なので早く動くが、フィルタ効果の部品を描き手の中で入れ子に使う作業が増える。
6. **Lua の命令数の上限**（1回の文で動かせる計算の量。当時 100000、2a で 300000 に上げた）
   - A（おすすめ）：今のまま始め、2g で説明書の例や手元のスクリプトを動かして足りなければ、そのとき上げる。理由：上げると重い文で画面が止まりやすくなる。
   - B：今のうちに 10 倍（1,000,000）にする。粒を何百も描く文がそのまま動きやすい。
7. **load("layer") の絵の大きさ**
   - A（おすすめ）：舞台の大きさ（1920×1080）の絵として読む（その物が画面のどこにいるかを含む）。理由：今の物の出力がその形なので簡単。
   - B：その物の大きさに切り出す（AviUtl に近い）。物の範囲を採時で集める下準備が要る。
8. **フレームバッファへ描くときの合成モード**
   - A（おすすめ）：物の出力の合成は今ある5種（通常・加算・減算・乗算・スクリーン）にし、ほかの8種は「通常」で代用する（物の中の描画は13種とも効く）。
   - B：物の出力の合成も13種にする（層の合成のシェーダーを広げる。触るファイルが増える）。

用語の補足：
- 子画面（SubViewport）：画面に出さずに絵を描いておける、見えない小さな画面。
- 遠近：遠い物ほど小さく見せること。「遠近なし」は、斜めにしても遠い側が小さくならない描き方。
- UV：絵のどこを貼るかを表す位置（0〜1）。
- サンプラー：絵の外側を指したときにどうするか（透明・端の色・くり返しなど）と、拡大したときに滑らかにするかの決まり。
- 1コマ遅れ：別の物の絵を使うとき、1つ前のコマの絵が見えてしまうこと。止まった場面では見た目は同じ。
