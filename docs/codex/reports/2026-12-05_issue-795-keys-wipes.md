# #795 クロマキーと、抜き・切り替え・その他のフィルタ

- 担当：Claude ／ 起点：claude/cutscene-filters-shapes（PR #906 の上）／ ブランチ：claude/cutscene-filters-keys

## 足したもの（シェーダー `cutscene_filter_key.gdshader`）
| type | 呼び名（AviUtl） | 項目 |
|---|---|---|
| chroma_key | クロマキー | color（抜く色）・similarity（近さ）・softness（境目のぼかし）・spill（色のにじみ取り） |
| color_key | カラーキー | color・similarity・softness（RGB の近さ） |
| clip | クリッピング | top・bottom・left・right（px） |
| wipe | ワイプ | kind（circle・rect・clock・horizontal・diagonal・blinds）・progress（%）・feather・invert・angle・blinds・center_x/y |
| mosaic | モザイク | size |
| vibrate | 振動 | x・y（px）・rate（1秒に何回ずれるか）・seed |
| rgb_shift | 色ずれ | distance・angle |
| invert | 反転 | strength |
| sharpen | シャープ | strength |

- クロマキーの近さは、明るさを除いた色の成分（YCbCr の CbCr）を**明るさで割ってそろえて**測る。影で暗くなった緑も、明るい緑と同じしきい値で抜ける。
- にじみ取りは、残った所から「抜く色の方向の色み」を引く（緑のふちが灰色寄りになる）。
- 振動と色ずれは余白を広げる（はみ出しても切れない）。

## 見本
上：自作の緑背景の絵（左）→ クロマキー＋にじみ取りで抜いて紫の背景に置いた所（右）。
下：ワイプ（円・時計・斜め・ブラインド、ふちのぼかし 12px）の 30%（上の段）と 65%（下の段）。
![クロマキーとワイプ](images/2026-12-05_issue-795-keys-wipes.png)

## 試験
- 新規 `tests/cutscene_filters_keys.gd`（画面あり）：18/0。クロマキー（明るい緑・影の緑が抜ける・人物は残る・にじみ取り）、カラーキー、クリッピング、ワイプ（0%/100%・円・時計・横・ブラインド・反転）、モザイク、振動（時間で変わる・余白）、色ずれ（赤は右・青は左）、反転、シャープ、検査。
- これまでの段：28・27・24・14・23（すべて合格のまま）。

## 残り
- 抜く色を絵の上でスポイトで選ぶのは、フィルタの設定画面（TASK-118）で。
- 場面の切り替え（前の場面と次の場面の間）として使うのは、演出のシーンチェンジ（AviUtl のシーンチェンジ）を作る時に、このワイプを使う。
