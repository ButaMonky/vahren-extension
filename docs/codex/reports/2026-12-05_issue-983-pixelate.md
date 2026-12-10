# #983 ドット絵化（減色・ディザ・縁取り）

担当：Claude　ブランチ：claude/pixelate（#982 の上に積む）

## 作ったもの
- 共通部品 `scripts/strategy/pixel_palette.gd`（CPU で計算。後でユニット制作ツールから使う）。
  - `make_palette(image, count)`：絵の色から count 色のパレットを作る。色の近さは Oklab（人の目の感じ方に近い物差し）で測る。乱数を使わないので、同じ絵なら必ず同じパレット。
  - `convert_image(image, options)`：縮小（升ごとに濃い画素の平均）→ パレットへ置きかえ → ディザ（ベイヤー、または誤差を広げるフロイド・スタインバーグ）→ 縁取り。元の大きさへ拡大して返すこともできる。
  - `PRESETS`：pico8・gameboy・mono・sepia。`palette_from()` で色の一覧も使える。
- 演出のフィルタ `pixelate`（シェーダー `cutscene_filter_pixelate.gdshader`）。
  - `pixel_size`・`palette`（auto＝元の絵から colors 色／none／custom＝custom_colors／プリセット名）・`dither`（0〜100）と `dither_size`（4 か 8）・`alpha_threshold`・`outline`（空なら縁取りなし）・`match`（color＝色で近いもの／brightness＝明るさだけで。単色のパレット向け）。
  - auto のパレットは、フィルタをかける前の元の絵から作る。

## 確かめたこと
- `tests/cutscene_pixelate.gd`：成功 17、失敗 0。
- 見本：![ドット絵化](images/2026-12-05_pixelate.png)（左から：元の絵／自動 12 色＋縁取り／6px で自動 8 色＋縁取り／ゲームボーイ＋ディザ（明るさで選ぶ））

## 次にやること
- ユニット制作ツールを作るとき、`convert_image` をつないで、取り込んだ絵をドット絵にできるようにする。
- パーティクルを「ドット絵の粒」で描く（Pixel FX Designer のような）ときにも、このパレットと縁取りを使う。
