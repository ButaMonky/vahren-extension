# #1942 原作式の技：当たった時の光（flash・flash_image・flash_anime）

## したこと
- 原作を解析した（仕様 CLASSIC-SKILL.md §2.30）。flash が 0 より大きいときだけ光り、大きさ (flash+1)×16 px、濃さ min(255, (flash+2)×32)。
  flash_image は「名前0、名前1…」のコマ送りで、コマの数は flash_anime（省略は anime）。
- `classic_shot_looks.gd`：style に flash_size・flash_alpha・flash_anime。`flash_amount`・`flash_life`。
- `battle_view.gd`：光の絵を (flash+1)×16 px の四角に、コマを順に出す。光が出ている長さはコマの数で決める。
- 見た目だけの変更（戦闘の計算・照合値は変わらない）。

## 確かめたこと
- `check_classic_shot_looks`（成功 50）。flash_image だけでは光らない（原作どおり）ように前の試験の期待を直した。

## 仮のところ
- 出す所は弾が消えた所（原作は当たった相手）。1コマの長さ。
- `editor_classic_shot_looks` は画面が要るので、この PC では走らせていない（CI で確かめる）。
