# #2673 段階1：スクリプト制御の「読む・計算する」関数をそろえる

親 Issue：#2673（AviUtl2 のスクリプト関数を全部そろえる）。作者決定（2026-12-20）：AviUtl2 のスクリプトの中身を貼れば大体動く形にする。
対象ファイル：`prototypes/09_strategy/scripts/strategy/cutscene_script_control.gd`（主）、呼び出し側の `cutscene_object_motion_effects.gd`（値を渡すのに要る範囲だけ）、新しい試験 `prototypes/09_strategy/tests/cutscene_script_control_api.gd`。
触らない：描く関数（draw・drawpoly・load・effect など、段階2以降）、保存形式、画面（右パネル）、`cutscene_editor.gd`。

AviUtl2 本体・説明書の文章はリポジトリに入れない。以下は説明書を読んで書いた、こちらの言葉での仕様。

## 1. obj の変数（読み取り用を足す）
今ある値（x・y・z・time・frame・totaltime・totalframe・framerate・layer・index・num・w・h・screen_w・screen_h・track0〜3・check0・aspect）に加えて：
- `sx`・`sy`・`sz`：文で書き換えられる拡大率（初期 1）。結果に掛ける（3章）。
- `id`（物ごとに違う整数。seed をそのまま使ってよい）、`effect_id`（同じ物の中の効果の番号。0 でよい）。
- `frame_s`・`frame_e`：場面の頭からの、物の開始・終了フレーム（60/秒、0 から）。帯の開始秒が分からない場合は 0 と totalframe-1。
- `effect_layer`（= layer）、`originframe`（= frame_s + frame）、`scene_id`（0）。
- `layer` は帯の段の番号（1 から）が分かれば入れる。分からなければ今どおり 0。

## 2. 関数
すべて `obj.` 付きで呼べる。`rand`・`rand1`・`mes` は `obj.` を省いても呼べる（mes は段階2なので今は何もしない）。
- `obj.rand(下, 上[, 種, フレーム])`：今の式を保つ。種が正なら物ごとに違う値（物の seed と混ぜる）、負なら全部の物で同じ値（種だけを使う）。種を省くと物ごとの値。
- `obj.rand1([種, フレーム])`：0 以上 1 未満の小数。種の扱いは rand と同じ。
- `obj.getvalue(…)`：3つの形。
  - `getvalue(target[, 時刻, 区間])`：target は 0〜3（track0〜3）、`"track.名前"`（頭書きの変数、4章）、`"x" "y" "z" "rx" "ry" "rz" "cx" "cy" "cz" "sx" "sy" "sz" "alpha" "aspect" "time" "frame_s" "frame_e"`、3つ組の `"pos" "angle" "center" "scale"`（3つの値を返す）、`"zoom"`（100＝等倍）、`"layerN"`（その段に今物があるか true/false）、`"layerN.x"` など（その段の物の値）。`"scenechange"` は段階6まで 0。時刻・区間の指定は今の値で代用してよい（説明に「まだ」と書く）。知らない名前は nil。
  - `getvalue(効果名, 項目名[, …])`・`getvalue(段, 効果名, 項目名[, …])`：物に付いている効果（filters の並び）から、名前（`"ぼかし:1"` で同名の2つ目）と設定画面の項目名で値を返す。無ければ nil。別の段は、値を渡す手段が無ければ nil でよい（報告に書く）。
- `obj.getinfo(名前)`：`"script_path"`＝""、`"filter"`＝false、`"origin_scene_id"`＝0、`"reference_frame"`＝false、`"rendering_id"`＝0、`"saving"`＝false、`"image_max"`＝4096,4096、`"frame_max"`・`"layer_max"`（分かれば実値、無ければ totalframe・100）、`"bpm"`＝120,4,0、`"bpm_list"`＝{{tempo=120,beat=4,start=0,offset=0}}、`"clock"`（起動からの秒）、`"script_time"`（実行開始からのミリ秒）、`"version"`＝こちらの版を表す整数（例 1）。知らない名前は nil。
- `obj.getoption(名前, …)`：`"track_mode"`＝0、`"section_num"`＝1、`"script_name"`＝""、`"gui"`＝false、`"group_info"`＝nil、`"camera_mode"`＝0、`"camera_param"`＝既定のカメラの表、`"camera_focus"`＝nil、`"multi_object"`＝false、`"blend"`＝0、`"culling"`＝false、`"billboard"`＝0、`"drawtarget"`＝"framebuffer"、`"draw_state"`＝false、`"enable_group"`＝false、`"enable_camera"`＝false、`"clipping_object"`＝false、`"clipping_upper_object"`＝false。段階2で本物の値に替える。
- `obj.getpoint(target, …)`：トラックバー移動用。今は `"index"`＝0、`"num"`＝2、`"time"`＝time、`"accelerate"`・`"decelerate"`＝false、`"param"`＝nil、`"link"`＝0,1、`"frame_s"`・`"frame_e"`、`"framerate"`、`"multi_object"`（"index"→index、"num"→num）、整数→その区間の値が無ければ 0、`"timecontrol"`・`"default"`＝0。
- `obj.interpolation(t, …)`：4つの点 p0〜p3 から、p1 と p2 の間の t（0〜1）の位置を、カトマル・ロム曲線で返す。引数の数で次元を決める（4点×1・2・3次元＝5・9・13個）。
- `obj.setoption`・`obj.setanchor`・`obj.data`：段階2・5まで何もしない（data は nil, 0 を返す）。
- 大域の関数：`RGB(r,g,b)`→色の整数、`RGB(色)`→r,g,b、`RGB(r1,g1,b1,r2,g2,b2)`→物の時間の割合（time/totaltime）で混ぜた色。`HSV` も同じ3形（色相0〜360・彩度0〜100・明度0〜100）。`OR`・`AND`・`XOR`（32ビットの整数で）、`SHIFT(a, n)`（n が正で左、負で右の算術シフト）、`rotation(x0,y0,…,x3,y3, 拡大, 角度)`（原点中心に拡大と回転、8つ返す）。
- `print(…)`・`debug_print(…)`：引数をつないで Godot のログ（`print`）に「[スクリプト制御] 」を頭に付けて出す。第1引数が `"@info" "@warn" "@error" "@verbose"` なら水準として扱い、@error は push_warning。関数・userdata は空文字。1回の実行で出す行は 100 行まで。
- `global`：全部のスクリプトで共用の表。値は文字列にして持つ（AviUtl2 と同じ）。演出を最初から再生したときに空に戻す手段（static の消す関数）を用意。
- LuaJIT（Lua 5.1）向けに書かれた文が動くように：`unpack`（今ある）、`math.pow`（無ければ足す）、`table.getn`、`loadstring` は足さない（任意の文の実行を許さない）。`bit` ライブラリ（band・bor・bxor・lshift・rshift・arshift・bnot・tobit）を純 Lua で足す。

## 3. 結果を物に戻す
今の ox・oy・oz・rx・ry・rz・zoom・alpha・aspect・cx・cy・cz に加えて、`sx`・`sy` を掛ける。こちらの物は「拡大率 scale と縦横比 aspect」しか持たないので、元の幅・高さの倍率 bx・by（scale と aspect から出す）に sx・sy（と zoom）を掛け、新しい倍率から scale と aspect に戻す（大きい方を scale、比を aspect）。sz は今は使わない。数でない値は今と同じく誤りにする。

## 4. 頭書き（`--track@` など）の既定値
文の頭（最初の、`--` で始まらない行より前）の行を読む。段階5で右パネルのつまみにするまでは、既定値を Lua の変数に入れるだけ。
- `--track@名前:項目名,最小,最大,既定[,単位,…]` → 変数 `名前` に既定値。`getvalue("track.名前")` も既定値。
- 旧形式 `--track0:項目名,最小,最大,既定` 〜 `--track3:` → `obj.track0`〜`track3`。
- `--check@名前:項目名,既定` → 既定が 0/1 なら数、true/false なら真偽。旧形式 `--check0:項目名,既定` → `obj.check0`（真偽）。
- `--color@名前:項目名,既定`（0xRRGGBB）→ 数。`--file@名前:項目名`→ ""。`--select@名前:項目名=既定,表示=値,…`→既定値。`--value@名前:項目名,既定`→ 既定の Lua の値（数・文字列・`{…}` の表）。表は安全のため、数・文字列・入れ子の表の文字だけを許す小さな読み手で読む（load で実行しない）。
- そのほかの頭書き（`--trackgroup@` `--font@` `--figure@` `--text@` `--data@` `--param:` `--dialog:` `--information:` `--label:` `--filter` `--type@` `--version:` `--hide@` `--group:` `--separator:` `--pixelshader@` `--computeshader@` など）は読み飛ばす。`--dialog:`（旧形式）は `名前/chk,変数名=既定;…` の並びから変数の既定値だけ入れる。
- 文の本体は今までどおり（頭書きは Lua の注釈なので実行には影響しない）。

## 5. 制限
- 命令数の上限・メモリ・64 KiB の上限は今のまま。
- 呼び出しの結果は「同じ入力なら同じ」（clock・script_time を除く）。

## 6. 合格の試験 `tests/cutscene_script_control_api.gd`
画面なしで `ScriptControl.run(文, 値)`（または apply）を呼んで確かめる。最低限：
1. rand：同じ種・コマで同じ、種が正なら物（seed）ごとに違い、負なら同じ。rand1 が 0〜1 未満。
2. getvalue の各形（数・"track.名前"・3つ組・zoom=100・知らない名前で nil・効果名と項目名）。
3. getinfo・getoption・getpoint の既定値。
4. interpolation：t=0 で p1、t=1 で p2、1・2・3次元。
5. RGB・HSV の3形、OR・AND・XOR・SHIFT（負の右シフト）、rotation（90度）。
6. print が誤りにならない（ログに出る）。global が別の文と共有される。
7. bit ライブラリ、math.pow、table.getn。
8. sx・sy の結果：sx=2 で横だけ2倍になる（scale と aspect の換算）。
9. 頭書き：`--track@vx:速度,-10,10,3` で `vx==3`、旧 `--track0:` で `obj.track0`、`--check@a:A,1` で数 1、`--check@b:B,true` で真、`--select@`・`--value@`（表）・`--dialog:`。
10. AviUtl2 の説明書の例のような短い文（`obj.ox = obj.ox + vx * obj.time` を頭書き付きで）がそのまま動く。
既存の `cutscene_script_control_draw.gd`・`cutscene_object_motion_effects.gd` が今どおり合格すること。
