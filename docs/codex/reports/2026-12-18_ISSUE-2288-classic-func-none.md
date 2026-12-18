# #2288 原作式の技：func に none（働きなし）を足す

## 決めたこと（作者 2026-12-18）
原作との既定値の差は、移植の変換ツール側で埋める（案A）。Ex で `func` を書かないときは今までどおり `missile`。
原作で `func` を書かない・読めない名前の技（原作の内部値 0、0x59CAE7）は、変換ツールが `"func": "none"` と書く。

## Ex の動き
- 入口が `none` の技は、技の一覧から直接は使わない（原作 0x57C36D・0x545EC5 は func 1〜4 だけ選ぶ）。ほかの技があればそちらを使う。
- 連鎖（next など）で出た `none` の部品は、弾（missile）と同じ道で動き、当たる（原作 0x54DF0D）。C++ では `classic_moves_as_missile` で missile と同じに扱う。
- 当たったときは遠くからの命中（ranged）として数える。
- エディターの「働き」の選択肢に none を足した。

## 変更したファイル
- native/core/classic_core.h（CLASSIC_NONE、classic_moves_as_missile）
- native/core/classic_core.cpp・battle_classic.cpp（missile だけの判定を none にも広げる、直接使わない）
- native/godot/battle_native_classic.cpp（func の下限 0）
- scripts/classic_skill.gd・scripts/strategy/classic_skill_editor.gd
- bin/libbattle.linux.x86_64.so・libbattle.windows.x86_64.dll（#2329〜#2334 の取り込み後の本線から組み直し。本線の .so は古いままだった）
- tests/check_issue_2288_classic_func_none.gd、docs/classic-skill-guide.md

## 確かめたこと
- 新しい試験 15件成功。組み直す前の本線の .so では3件失敗（none を直接使う・次の技に移らない・子が剣として扱われる）。
- 照合値：check_determinism cb28a9fe94cc8b20、check_switch cff916ab0a8e1e91（本線と同じ）。
- 原作式の技・#18xx〜#23xx の試験など約160本を本線と比べ、新しい試験のほかに差は無い。editor_classic_skill_tree 55件成功。
- C++ 単体試験 12/13。classic_battle_test の「召喚：check があれば目標の向こう側 32px」1件は、本線（#2334 取り込み後）でも同じく失敗する既存のもの。

## 残り
- 変換ツール（作者の PC）：dat に func が無い・読めない名前の技に `"none"` を書き、通常技の一覧に入れないようにする。
- 実画面・原作との比較は未実施。
