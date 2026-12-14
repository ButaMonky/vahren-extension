# 報告：CPU の思考の型（部隊・兵の考え方の差し込み口）（#2023）

## 背景
作者：CPU の思考パターンを後で大幅に足す・改良する。今の考え方を残したまま、新しい考え方を別ファイルで足せるようにした。

## したこと
- `native/core/battle_tactics.h`：差し込み口 `SquadTactics`。本体は次を型に聞く。
  部隊の作戦（plan_squad）・兵の狙い（choose_target）・攻撃しなかった刻みの歩き方（move）・届く敵がいても歩き続けるか（walks_while_engaged）。
- `battle_tactics_ex.cpp`（今の Ex の動き）・`battle_tactics_classic.cpp`（原作の動き）に、本体にあった `MOVE_STYLE_*` の分かれ道の中身をそのまま移した。
- `battle_tactics.cpp`：`Battle::tactics(部隊)` で、部隊の動き方の型（mv.style）から型を選ぶ。足し方は battle_tactics.h の頭。
- 付いて行く・つないだ範囲・退く・道を引くは、どの型でも同じなので本体に残した。

## 確かめたこと
- 照合値 `cb28a9fe94cc8b20`（同じ）。C++ 単体試験 13 本成功（move_style_test＝原作の動きを含む）。
- Godot の戦闘まわりの試験152本（check_issue_1813_move_style を含む）の出力が前の段階と同じ。
- Linux .so・Windows .dll を組み直した。
