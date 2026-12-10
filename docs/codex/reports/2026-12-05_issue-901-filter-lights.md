# #901 演出のフィルタ（第3段）：生成する光

- 担当：Claude ／ 起点：claude/cutscene-filters-texture（PR #899 の上）／ ブランチ：claude/cutscene-filters-light
- 元：作者の見本（AE の放射状の背景・ワープ・レンズフレア16種・アニメ風の虹の輪とキラキラ・光の爆発）。

## 足したもの（`cutscene_filters.gd`、シェーダー `cutscene_filter_light.gdshader`）
| type | 呼び名 | 主な項目 |
|---|---|---|
| radial_streaks | 放射の筋（集中線・ワープ） | count・center_x/y・inner（中心の抜き）・length_min/max・width・speed（外へ流れる。負で内向き）・variance・color_a/b（間の色でばらつく）・intensity・seed・light_only |
| light_rays | 光芒 | rays・length・width・jitter（角度と長さのばらつき）・rotation・core・color・core_color |
| lens_flare | レンズフレア | center_x/y（光の位置）・光芒（rays 他）・core・streak（横の筋）・ghosts／ghost_size（六角のゴーストが光から画面の中心を通る線に並ぶ）・halo_radius／halo_width（虹の輪）・sparkles（キラキラ、時間でまたたく）・color・streak_color |

- 光は加算で元の絵に足す。`light_only` で光だけ（透明の上）にもできる。
- 位置・長さ・太さは「短い辺の半分」に対する %。横長の画面でも丸く見える。

## 見本（`data/cutscene_textures/`）
ワープ・放射状の背景・光の爆発・レンズフレア（暖色）・レンズフレア（青）・アニメ風のフレア：
![見本](images/2026-12-05_issue-901-lights.png)

作者の見本との違い：光芒はまだ細く短め、ゴーストの形は六角のみ（丸・輪は無し）、フレアの柔らかいにじみは弱め。必要なら数値か種類を足す。

## 試験
- 新規 `tests/cutscene_filters_light.gd`（画面あり）：24/0。放射の筋（中心の抜き・筋がある・種・時間で流れる・光だけ）、光芒（筋の向き・芯）、レンズフレア（光の位置・虹の輪の色・ゴーストの並び・キラキラ）、見本6つの検査と描画、検査1種。
- 第1段 28/0・第2段 27/0（変わらず）。
