# #1990 押し合いの半径（原作 radius_press）

## 何をしたか
- 兵種の欄 `radius_press`（マス）を足した。書いてあれば、人どうしの押し合い（`Battle::push_pair`）にだけ使う。
- 書いていなければ今までどおり `radius` で押し合う。照合値（check_determinism）は変わらない。

## 原作の動き（静的な読み取り）
- 0x572258〜0x5722DD：radius（px）。0 や無しなら絵の大きさ × 0.75 + 0.5。4〜60 に収めて Unit +0x228。
- 0x5722F9〜0x572371：radius_press。radius × 値 × 0.01（無しなら 50）を丸め、4〜60 に収めて +0x22C。
- 目標を探すとき（0x4E5770・0x4E580B）は +0x228 を使う。

## 決め事（おすすめで進めた）
| 決め事 | 選んだ物 | 理由 |
| --- | --- | --- |
| 単位 | マス（0.05〜4） | Ex のほかの大きさの欄（radius など）と同じ単位にそろえる。原作の % は作品の書き出しで掛け算をする |
| 途中保存 | 入れない | 兵種の準備で毎回作り直す欄。突撃の欄（#1929）と同じ扱い。保存の形を変えない |
| 大きい人の押し合いの調べる範囲 | radius と radius_press の大きい方 | 押し合いの半径の方が大きい兵種でも、遠い区画の人を見落とさない |

## 確かめたこと
- tests/check_issue_1990_radius_press.gd：3 passed（radius だけ、radius_press 0.2、範囲の外の値）
- check_determinism：cb28a9fe94cc8b20（変わらない）
- check_classic_skill 165、check_issue_1940_move_type_terrains 11、check_battle_checkpoint 26、check_checkpoint_after_switch 19：失敗 0

## 残り
- 無し。
