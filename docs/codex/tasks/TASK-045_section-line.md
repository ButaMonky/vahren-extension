# TASK-045：断面の場所は自分で決めるまで動かない／地図の上にはっきり出す
- BATCH-07 の 1。試験 `tests/editor_section_line.gd`。
```scope
allow: prototypes/09_strategy/scripts/editor/section_view.gd
allow: prototypes/09_strategy/scripts/editor/section_math.gd
allow: prototypes/09_strategy/scripts/editor/editor_main.gd
allow: prototypes/09_strategy/scripts/editor/tool_height.gd
allow: prototypes/09_strategy/tests/*.gd
allow: prototypes/09_strategy/tests/*.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```
## 決まり
- **マウスを動かしただけでは断面は変わらない**（今の「マウスの列についていく」をやめる。「固定」のチェックは消す）。断面を決める方法：
  - 地図の上で **S キー**：マウスの下のマスを通る断面にする（今の向き＝横の列／縦の列のまま）。
  - 地図の上で **Shift+S**：向きを切り替える（横の列 ⇔ 縦の列）。窓の上の帯のボタンでも切り替え。
  - 「線を引く」は今のまま（2 回クリック）。線のときは、両端を地図の上でドラッグして動かせる（端の印をつかむ）。
  - 窓の上の帯に **「この列を 1 つ上／下」（横の列なら y−1／y+1、縦なら x−1／x+1）** のボタンと、キー **[ と ] … は使われているので PageUp／PageDown**。
  - 窓の上の帯に、今の断面の場所を数値で出し、直接打てる（横の列なら y、縦なら x、線なら両端の x, y）。
- **地図の上の表示**（どのモードでも、断面の窓が出ている間）：
  - 断面のマスの並びを、目立つ色（`Color(1, 0.85, 0.2)`）の太い線と、各マスの薄い塗りで出す。
  - 始め（窓の左端）に「始」、終わり（窓の右端）に「終」の印と、向きの矢印。
  - TASK-044 の「幅」があるときは、帯の外側の線も出す。
  - 真上の画面でも同じ。
- 窓の左右の端に、始めと終わりのマスの座標を出す（例：「(0, 12)」「(63, 12)」）。
## 試験で確かめること
1. マウス（`_hover`）を動かしても断面のマスの並びが変わらない（窓の上にマウスがあるときも、地図の上でも）。
2. S キーの入力で、マウスの下のマスを通る断面になる。Shift+S で向きが変わる。
3. PageUp／PageDown・ボタンで 1 つずつ動く。地図の端で止まる。
4. 数値を打つと、その場所になる。範囲外の数は端に切り詰める。
5. 線の端をドラッグで動かせる（端の印の 8px 以内をつかむ）。
6. 地図の上の表示に使う点の並び（関数で取り出せるようにする）が、断面のマスの並びと同じ。「始」「終」の位置が両端。真上の画面でも同じ。
7. 今の断面の試験（TASK-038・044）が通る（ぶつかる行だけ直してよい）。
