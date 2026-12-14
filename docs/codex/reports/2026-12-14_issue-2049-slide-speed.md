# #2049 slide_speed の単位（滑る技が瞬間移動になる）

## 調べたこと（原作、静的解析）
- 読み込み（0x59ABBE〜0x59ABCE）：slide_speed は整数を fild し、0.01（0x63B070）を掛けて技 +0x258 に double で置く。knock_speed（+0x1F0）と同じ形。
- 使う所（0x545032・0x5793F5）：+0x258 が 0 なら技の種類ごとの既定の速さ。0 でなければ、技の func（+0x40）が 1（sword）か 5（status）のときは既定の速さ × +0x258、それ以外は +0x258 をそのまま速さにする。滑る距離 ÷ 速さで要るコマ数を出す（1 以上）。

## 直したこと
- `scripts/classic_skill.gd`：slide_speed を数 × 0.01 にして C++ へ渡す。sword・status は既定の 4px/コマに掛ける。0・書いていないは渡さない（C++ の既定 4px/コマ）。欄の説明を直した。
- `tests/check_classic_cancel.gd`：slide_speed 4（以前の px/コマ）を 400（新しい単位で同じ速さ）に直した。

## 確かめたこと
- 新しい試験 `tests/check_issue_2049_slide_speed.gd`：5 成功。
- check_classic_cancel 12、check_determinism（cb28a9fe94cc8b20 のまま）、check_classic_skill 171、check_classic_missile 20：成功。
- 手元の移植データで、slide 400・slide_speed 1500 の技を持つ部隊が1刻みで 12.5 マス動いていたのを見つけて調べた。
