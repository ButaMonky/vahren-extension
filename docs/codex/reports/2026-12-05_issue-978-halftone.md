# #978 演出のフィルタにハーフトーン

担当：Claude　ブランチ：claude/cutscene-halftone（#977 の上に積む）

## 作ったもの
- フィルタの種類 `halftone`（シェーダー `cutscene_filter_halftone.gdshader`）。絵を升目に分けて、升ごとの値で点の大きさを変える。
  - `shape`：circle（丸）・square（四角）・diamond（ひし形）・ring（輪）・line（線）。
  - `source`：luma（明るい所ほど大きい）・alpha（濃い所ほど大きい）・linear（from→to の直線のグラデーション）・radial（from を中心に to までの円のグラデーション）。`invert` で逆。`contrast` で強める。
  - `spacing`（升の大きさ）・`angle`（升目の傾き）・`stagger`（1段おきに半分ずらす）。
  - `min_size`・`max_size`（升に対する %）。100% を超えると点どうしがつながる。点の面積が値に比例するよう、半径は平方根で決める。
  - `offset_x/y` と `speed_x/y`：升目を動かす（流れるハーフトーン）。
  - `color`（空にすると升の元の色）・`back_color`（空にすると透明）・`inside_only`（透明な所に点を置かない）・`over_original`（元の絵の上に重ねる）。
- 1つの点がとなりの升へはみ出せるよう、まわり 3×3 の升を調べる。

## 確かめたこと
- `tests/cutscene_halftone.gd`：成功 16、失敗 0。
- 見本：![ハーフトーン](images/2026-12-05_halftone.png)（上：グラデーションに丸・四角（傾き 8 度）・線。下：文字を少しぼかしてから輪のハーフトーン）
