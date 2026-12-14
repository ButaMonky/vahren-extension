# #2017 大きな光などの演出の弾が、出た直後に消える・画面に出ない

## 何が起きていたか
- 原作式の技で、str（攻撃）も効果も無い演出の弾が、出た所のそばの人に「当たった」として、出た直後に消えていた（hard が 0 の弾は当たると終わる）。戦場全体を覆う光などの演出が見えなかった。
- 戦場全体を覆うほど大きな弾は、中心が画面の外にあると描かれなかった。
- resize_x_max などの別名の欄が欄の表に無かった。

## 直したこと
- `scripts/classic_skill.gd`：`visual_only`。str・add・add2・knock・attack_us・offset が無く、当たったときに次の部品を出すことも無い弾は、damage −2（当たりを調べない）にして C++ に渡す。damage を書いた部品は書いた値を守る。仮。
- `scripts/battle_view.gd`：画面の外かどうかを、弾の大きさの半分だけ広げて調べる。
- `scripts/classic_skill.gd`：resize_x_start・min・max、resize_y_start・min・max を欄の表に足した（今までも値は読んでいた）。

## 仮にした理由
- 原作のデータ（作者の作品）では、効果（add・knock）のある部品 851 個のうち 834 個に str がある。当たって 0 ダメージにしたい部品は str を fix*0 と書いている。str も効果も無い部品は約 7100 個あり、演出に使われている。
- 原作の当たりの関数（0x54C9AA〜0x54CA5E、当たった時 0x54DAE0）では、str（Skill +0x27C）はダメージを与えるかどうかにだけ使い、当たって終わるかどうか（hard、+0x1C4）には使っていない。当たる相手を探す関数（0x4E5860・0x4E6110）の中で str を見る所は見つけていない。動いている原作で確かめるまで仮とする。

## 確かめたこと
- `tests/check_issue_2017_visual_parts.gd`：16 成功。
- check_determinism（cb28a9fe94cc8b20 のまま）、check_classic_skill 171、check_classic_missile 20、check_classic_motion 13、check_issue_1800_hakushin_stuck 10、check_issue_2013_drop_time 8、check_battle_hooks 110、check_battle_checkpoint 26：成功。
