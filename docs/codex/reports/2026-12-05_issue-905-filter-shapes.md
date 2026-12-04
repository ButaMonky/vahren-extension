# #905 演出のフィルタ（第4段）：図形・模様の塗り・ざらざらの陰影

- 担当：Claude ／ 起点：claude/cutscene-shockwave（PR #903 の上）／ ブランチ：claude/cutscene-filters-shapes
- 元：作者の見本（丸と点がはじけるシェイプアニメ・扇形が回る切り替え・幾何学模様の背景・ざらざら陰影のフラットイラスト）。

## 足したもの（シェーダー `cutscene_filter_shape.gdshader`）
| type | 呼び名 | 主な項目 |
|---|---|---|
| shape | 図形（AE：シェイプレイヤー） | kind（circle・ring・sector・rect・polygon・star・line）・center_x/y（%）・size（px）・aspect・thickness・stroke／line_width（線だけ）・sides・inner_ratio・start_angle／end_angle（扇）・**trim_start／trim_end（線の描き始め／終わり＝トリムパス）**・rotation・corner（角の丸め）・color・opacity・**リピーター**（copies・copy_rotation・copy_scale・copy_offset_x/y・copy_opacity・anchor_x/y） |
| pattern | 模様の塗り | pattern（stripes 斜線・dots ドット・halftone 明るさで点の大きさが変わる）・spacing・width・angle・color・opacity・inside_only |
| grain_shade | ざらざらの陰影 | angle（影の側の向き）・depth・strength・grain（粒の大きさ）・shadow・highlight・highlight_strength・seed |

- 塗り（fill）に `behind`（今の絵の下に敷く）を足した。形を先に描いて陰影を付け、最後に背景を敷く、という順番ができる。
- ざらざらの陰影は、透明な所だけでなく色が大きく変わる所（別の形との境）も「ふち」とみなす。
- **TASK-118 の「図形オブジェクト」（演出の帯の種類）とは別物**。こちらはフィルタの中の生成で、素材作り・物の飾りに使う。帯の図形を作る時は、この距離の式（SDF）を使い回せる。

## 見本（`data/cutscene_textures/`、時間 0.1・0.3・0.5・0.9 秒）
上から：丸と点がはじける／扇形が回る切り替え（影つき）／幾何学模様の背景／ざらざらの陰影。
![見本](images/2026-12-05_issue-905-shapes.png)
![陰影](images/2026-12-05_issue-905-flat-grain.png)

## 試験
- 新規 `tests/cutscene_filters_shapes.gd`（画面あり）：23/0。円・輪・扇・四角の角の丸め・星・線だけ・トリムパス・線・リピーター（回転・ずらしと縮小）・縞・形の中だけの模様・ハーフトーン・陰影の向き・下に敷く塗り・見本4つ（検査・時間で動く）・検査2種。
- 第1段 28・第2段 27・第3段 24・衝撃波 14（すべて合格のまま）。

## 残り
- 図形を自由な形（ベジェ）で描く・形を変化させる（モーフ）は、図形を描く画面ができてから。
- テロップのグラデーション塗り・ぷっくりのハイライトは、文字（TASK-121）と一緒に。
