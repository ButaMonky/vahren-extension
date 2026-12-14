# #2020 台詞の窓の顔の絵：決まった色を透明にする（face_colorkey）

## 調べたこと（原作）
- 原作は context の face_colorkey（R, G, B）を読み（文字列 0x6365D4、読むのは 0x4257F0 の中の 0x425902）、3 つそろっていれば TransparentBlt でその色を抜いて顔の絵を描く。無ければ BitBlt（透明にしない）。
- その後、丸く端をぼかす（0x403700〜、色 (0,0,1) の点は透明）。これは Ex にすでにある。
- TransparentBlt は「ちょうど同じ色」だけを抜くので、絵の縁で背景と混ざった点は背景の色の縁取りとして残る。

## 直したこと
- `scripts/chroma_key.gd`（新規）：
  1. 色の差がとても小さい点を透明にする（原作と同じく、つながっていない所も）。
  2. 透明にした所から 2 px 以内の点だけ、近くの「背景から離れた点」の色の平均を前景の色とみなして、c ≈ a・前景 + (1 − a)・背景色 になる濃さ a を求め、背景の色を抜く。
  3. 透明な点の色を、となりの見える点の色で埋める（縮めるときに背景の色がにじまないように）。
- `scripts/battle_sim.gd`：舞台の face_colorkey を台詞の知らせ（face_key）に載せる。
- `scripts/battle_view.gd`・`scripts/main.gd`：顔の絵を縮める前に透明にする。

## 確かめたこと
- `tests/check_issue_2020_face_colorkey.gd`：12 成功（背景が透明・縁の背景の色が抜ける・離れた似た色が残る・縮めてもにじまない・書き方を読める）。
- check_classic_line 19、editor_dialogue_timeline_copy 38、check_determinism（cb28a9fe94cc8b20 のまま）、check_battle_checkpoint 26、check_battle_hooks 110：成功。
- 作者の PC の顔の絵（原作のデータ）で見た目を確かめた（緑の縁取りが残らない）。絵はリポジトリに入れていない。
