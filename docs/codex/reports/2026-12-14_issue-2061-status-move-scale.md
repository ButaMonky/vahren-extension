# #2061 能力を上げる技の移動力の足し算の単位

## 起きていたこと
原作式の能力を上げる技（func status）で direct（足す数）の移動力を、そのまま Ex の移動の速さ（マス/秒）に足していた。作品の移動力は Ex の速さに直すときに小さな数を掛けている（書き出しでは 100 → 1.5 マス/秒）ので、「移動力 +20」が「+20 マス/秒」になり、一部のユニットが元の 10 倍以上の速さで歩いていた。

## 直したこと
- `scripts/classic_status.gd`：兵種の欄 `classic_move_scale`（作品の移動力 1 → Ex の速さ）を `move_scale()` で読み、direct の移動力（attr・add2・yorozu のどれでも）にだけ掛ける。書いていなければ 1 倍で、今までと同じ。% で上げるときと、素早さ（行動の速さ）には掛けない。

## 確かめたこと
- tests/check_issue_2061_status_move_scale.gd：7 件通過。check_classic_status 25 件・check_issue_1894_classic_status 24 件通過。check_determinism の値は前と同じ（cb28a9fe94cc8b20）。
- 作者の PC の中の移植データ（classic_move_scale を付けて書き出し直した物）で全員を戦わせ、歩く速さを測った。直す前は技を持つ人の歩く速さが 20〜70 マス/秒あったのが、元の 1.5〜4 マス/秒に戻った。
