# #993 GPU の粒に地図と子の粒

担当：Claude　ブランチ：claude/gpu-particles-children（#990 の上に積む）

## 足したもの
- **地図**（Particular の Layer Maps）：絵から出すとき、`emitter.maps` で明るさを使う。
  - `birth`：bright_first（明るい所から先に出る）／dark_first。ワイプの代わりに、絵の明るさで崩れる順を決められる。
  - `size`・`velocity`・`turbulence`（%）：暗い所ほど小さく・遅く・揺れにくく。`invert` で逆。`image` に別の絵を指すと、その絵の明るさを使う。
- **子の粒**（Emit from Parent）：`children` に書く。
  - `mode`：trail（尾。1秒に `rate` 粒）・end（親が消える時に `count` 粒）・bounce（床で跳ねるたびに `count` 粒）。
  - `inherit_velocity`（親の速さを引き継ぐ %）・`color_from_parent`（親の色を混ぜる %）。ほかは粒の項目（寿命・初速・形・グラデーション・重ね方など）。環境の力は親から引き継ぎ、書けば上書き。
  - 親の位置と速さは、シェーダーと同じ式を CPU でも計算して求める。そのため、空気の乱れの雑音を sin で作るのをやめ、整数の計算にした（sin は GPU と CPU で結果がずれる）。試験で CPU と GPU の位置が 1 px 以内で合うことを確かめた。
- **向き `sphere`**：3D の球の全方向へ散ったのを平面に映した形。花火のように中まで詰まる。

## 確かめたこと
- `tests/cutscene_gpu_particles.gd`：成功 45、失敗 0。
- 見本：![花火と彗星を足した見本](images/2026-12-05_gpu-particles-children.gif)

## まだのもの
- 壁、Meander、動きのぶれ（重ね描き）、型（プリセット）、演出エディターの帯。
