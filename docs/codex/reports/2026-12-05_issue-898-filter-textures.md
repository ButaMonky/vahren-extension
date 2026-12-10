# #898 演出のフィルタ（第2段）：手順で作るテクスチャと衝撃波テクスチャの見本

- 担当：Claude ／ 起点：0129339（claude/cutscene-filters＝PR #896 の上）／ ブランチ：claude/cutscene-filters-texture
- 元：作者が「重要」と言った AE の「かんたんな衝撃波テクスチャのつくり方」（12/5 00:50）。

## 足したもの（`cutscene_filters.gd` の種類）
| type | 呼び名（AE／AviUtl） | 主な項目 |
|---|---|---|
| fill | 塗り／単色 | color・keep_alpha |
| linear_wipe | リニアワイプ／ワイプ | completion（%）・angle・feather |
| noise | フラクタルノイズ | size・contrast・brightness・seed・evolution・speed（時間で流れる）・complexity・multiply |
| turbulent_displace | タービュレントディスプレイス | amount・size・seed・evolution・speed・complexity |
| wave_warp | 波形ワープ／ラスター | wave（sine・semicircle・noise）・height・width・angle・phase・speed |
| polar | 極座標／極座標変換 | mode（rect_to_polar・polar_to_rect）・interpolation |
| directional_blur | ブラー（方向）／方向ブラー | angle・length |
| radial_blur | CC Radial Blur（Fading Zoom）／放射ブラー | amount・center_x・center_y（%）・fading |
| levels | レベル補正 | input_black・input_white・gamma・output_black・output_white（0〜255）・alpha |
| luma_key | ルミナンスキー | level・softness・invert |
| colorize | 着色（グラデーションマップ） | dark・mid・bright・use_alpha |
| matte | ルミナンスキーマット／アルファマット | mode（luma・alpha）・invert・filters（マットを作る別の手順） |

- 絵が無くても `setup(null, filters, 大きさ)` で透明な画面から作れる（素材作り）。
- `matte` は中に別の手順を持ち、その絵の明るさ（か透明度）で切り抜く。
- 新しいシェーダー：`cutscene_filter_generate`・`cutscene_filter_warp`・`cutscene_filter_noise.gdshaderinc`。既存の blur（放射ブラー）・color（レベル補正・ルミナンスキー・着色）・composite（マット）を広げた。
- 検査：選択肢（波の形など）・種類ごとの範囲（ノイズの明るさは -200〜200）・マットの中の手順も調べる。

## 衝撃波テクスチャ（データ1つ：`data/cutscene_textures/shockwave_ring.json`）
作者の手順どおり：輪＝塗り→リニアワイプ×2（帯）→タービュレント→波形ワープ（半円）→波形ワープ（ノイズ）→方向ブラー→極座標。マスク＝ノイズ（コントラスト高め・明るさ低め）→放射ブラー（外へ薄れる）→ぼかし→レベル補正。ルミナンスキーマットで合わせ、レベル補正で明るくして金色に着色、グロー。

途中の絵（帯 → 方向ブラー → 極座標で輪 → マスク → 仕上がり）：
![手順](images/2026-12-05_issue-898-shockwave-steps.png)
![仕上がり](images/2026-12-05_issue-898-shockwave.png)

- データの数値を変えれば「広がり具合（帯の位置）・線の細かさ（波の幅）・ぼけ方（方向ブラー）・削り具合（マスクのノイズとレベル）」を変えられる。
- 置き場所は Issue の担当コメントで data/effects/textures/ と書いたが、既にある data/effects.json と紛らわしいので data/cutscene_textures/ にした。

## 試験
- 新規 `tests/cutscene_filters_texture.gd`（画面あり）：27/0。塗り・ワイプ・帯、ノイズ（模様・同じ種で同じ・種で変わる・時間で流れる）、波形ワープ、タービュレント、極座標（輪・中が空く・角が透明）、方向ブラー、放射ブラー（外へだけ伸びる）、レベル補正、ルミナンスキー、着色、マットと反転、検査2種、衝撃波（検査・中が空く・角が透明・筋と隙間・金色）。
- 第1段 `tests/cutscene_filters.gd`：28/0（変わらず）。

## 残り
- 画面で数値をいじって下見しながら作る道具（素材を作る窓）と、作った素材の保存・呼び出し。演出の帯への繋ぎ込みは TASK-118。
- 衝撃波を広げて消す動き（拡大＋透明度のキー）は、演出の帯の基本の項目（TASK-117）で付く。
