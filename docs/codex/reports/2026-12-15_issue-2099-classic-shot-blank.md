# #2099 原作式の弾：絵の無い部品・影を舞台で切り替える、image = @@

## したこと
- `data/rules.json`：classic_shot_blank（"line"＝光の線・既定、"none"＝描かない）と classic_shot_shadow（既定 true）。
- `scripts/battle_sim.gd`：舞台に書いた classic_shot_blank・classic_shot_shadow を決まりより先に使う（STAGE_LOOK_RULES）。
- `scripts/classic_shot_looks.gd`：configure で2つを読む。image = @@ を caster_image にする。
- `scripts/battle_view.gd`：絵の無い弾は blank_style が line のときだけ光の線。影は shadow が真のときだけ。caster_image は撃った人の兵種のチップを使う。

## 確かめたこと
- check_classic_shot_looks 55 件・editor_classic_shot_looks 15 件 通過。見た目だけなので照合値は変わらない。
- 作者の PC で、原作の作品を移した舞台に none・false を書き、光の玉と影が消えること、@@ の部品が使った人の絵（青く染めた残像）で描かれることを写真で確かめた。
