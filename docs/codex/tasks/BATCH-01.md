# BATCH-01：4つの作業を続けて行う（005c → 005b → 008 → 012）

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` にこの文書を入れたコミットがあること）

## 0. やること
次の 4 つを、**この順番で**1つずつ行います。それぞれの仕様書を最初から最後まで読んでから始めてください。

| 順 | 仕様書 | 作業ブランチ | 元にするブランチ | 差分 |
|---|---|---|---|---|
| 1 | `TASK-005c_effects-data.md` | `codex/TASK-005c-effects-data` | `prototypes-02-09` | `TASK-005c.diff` |
| 2 | `TASK-005b_move-types.md`（**C++。AGENTS.md 7 章**） | `codex/TASK-005b-move-types` | `codex/TASK-005c-effects-data` | `TASK-005b.diff` |
| 3 | `TASK-008_terrain-types-panel.md` | `codex/TASK-008-terrain-types-panel` | `codex/TASK-005b-move-types` | `TASK-008.diff` |
| 4 | `TASK-012_effects-panel.md` | `codex/TASK-012-effects-panel` | `codex/TASK-008-terrain-types-panel` | `TASK-012.diff` |

（仕様書と差分はすべて `docs/codex/tasks/` にあります。）

## 1. 決まり
1. **1 つの作業 = 1 つのブランチ = 1 つの PR = 1 つの報告書。** 2 つの作業を 1 つのコミットや PR に混ぜない。
2. 2 番目からは、**前の作業のブランチから**新しいブランチを作る（`git switch -c <作業ブランチ> <前の作業ブランチ>`）。まだ取り込まれていないので、`prototypes-02-09` から作ると差分が当たりません。
3. PR の行き先（base）：1 番目は `prototypes-02-09`。2 番目からは**前の作業のブランチ**にする（GitHub で差分がその作業の分だけに見えるように）。PR の本文の最初の行に `BATCH-01 の n 番目` と書く。
4. 各作業の「確認の手順」を全部やり、出力をそのまま報告書に貼る。`check_scope.py` の `--base` は、その作業の**元にしたブランチ**（`origin/...`）にする。
5. **どこかで 1 つでも失敗したら、そこで止まる。** 失敗した作業の報告書に「どの手順で・何が出たか」をそのまま書いて push し、PR を作り（題に `【失敗で停止】` を付ける）、**次の作業には進まない**。自分で直そうとしない（仕様書と差分の通りに当てて失敗したなら、直すのは Claude の役目です）。
6. 差分が `git apply` で当たらないときも失敗として止まる。`--3way` や手での書き換えはしない。
7. 合格の試験（各仕様書の「変えてはいけない」）は変えない。
8. 最後まで終わったら、4 つの PR の番号と、各作業の照合値・成功数の行を 1 つの表にして返事に書く。

## 2. 照合値のまとめ（どの作業の後でも変わらないもの）
| 試験 | 照合値・結果 |
|---|---|
| `check_determinism` | `cb28a9fe94cc8b20` |
| `check_switch` | `cff916ab0a8e1e91` |
| `check_strategy` | `dcedb91280542acf` |
| `check_effects` | `82ce807572a4cf71` |
| `check_terrain_effects`（005c から） | `e98d8714e5bed192` |
| `check_move_types`（005b から） | `e451754a4e21329a` |
