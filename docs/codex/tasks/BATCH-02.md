# BATCH-02：4つの作業を続けて行う（009 → 010 → 011 → 013）

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` にこの文書を入れたコミットがあること）
- 決まりは BATCH-01 と同じ。違う所は 1 章の 6・7。

## 0. やること
次の 4 つを、**この順番で**1つずつ行います。それぞれの仕様書を最初から最後まで読んでから始めてください。

| 順 | 仕様書 | 作業ブランチ | 元にするブランチ | 差分 |
|---|---|---|---|---|
| 1 | `TASK-009_tile-import.md` | `codex/TASK-009-tile-import` | `prototypes-02-09` | `TASK-009.diff` |
| 2 | `TASK-010_tile-make.md` | `codex/TASK-010-tile-make` | `codex/TASK-009-tile-import` | `TASK-010.diff` |
| 3 | `TASK-011_height-tools.md` | `codex/TASK-011-height-tools` | `codex/TASK-010-tile-make` | `TASK-011.diff` |
| 4 | `TASK-013_map-settings.md` | `codex/TASK-013-map-settings` | `codex/TASK-011-height-tools` | `TASK-013.diff` |

（仕様書と差分はすべて `docs/codex/tasks/` にあります。C++ を変える作業はありません。）

## 1. 決まり
1. **1 つの作業 = 1 つのブランチ = 1 つの PR = 1 つの報告書。** 2 つの作業を 1 つのコミットや PR に混ぜない。
2. 2 番目からは、**前の作業のブランチから**新しいブランチを作る。
3. PR の行き先（base）：1 番目は `prototypes-02-09`。2 番目からは**前の作業のブランチ**。PR の本文の最初の行に `BATCH-02 の n 番目` と書く。
4. 各作業の「確認の手順」を全部やり、出力をそのまま報告書に貼る。`check_scope.py` の `--base` は、その作業の**元にしたブランチ**（`origin/...`）。
5. **どこかで 1 つでも失敗したら、そこで止まる。** 試験の出力に `ERROR`・`SCRIPT ERROR`・「できませんでした」・「いいえ」・`NG` が出たら、終了コードが 0 でも失敗。失敗した作業の報告書に「どの手順で・何が出たか」をそのまま書いて push し、題に `【失敗で停止】` を付けた PR を作り、次へ進まない。自分で直さない。
6. **試験は `library/` と `data/maps/` に一時的なファイルを作り、最後に消します。** 試験のあとに `library/試験_…` や `data/maps/_test_weather_…` が残っていたら消し、コミットに入れない。もし試験が途中で落ちて残ったなら、それも報告書に書く。
7. **Claude が途中で直しを入れたとき**（止まったあと、Claude が `prototypes-02-09` に試験や差分の直しを入れ、それを `git merge origin/prototypes-02-09` で取り込んだとき）：`check_scope.py` で NG になったファイルが、**Claude が `prototypes-02-09` に入れたファイルだけ**なら、それは失敗ではありません。報告書にそのファイルの一覧を書いて先へ進んでください。（BATCH-01 の TASK-012 で、これが原因で止まりました。）
8. 最後まで終わったら、4 つの PR の番号と、各作業の照合値・成功数の行を 1 つの表にして返事に書く。

## 2. 照合値のまとめ（どの作業の後でも変わらないもの）
| 試験 | 照合値・結果 |
|---|---|
| `check_determinism` | `cb28a9fe94cc8b20` |
| `check_switch` | `cff916ab0a8e1e91` |
| `check_strategy` | `dcedb91280542acf` |
| `check_climb` | `13ab8986ad71cb77` |
| `check_effects` | `82ce807572a4cf71` |
| `check_terrain_effects` | `e98d8714e5bed192` |
| `check_move_types` | `e451754a4e21329a` |

## 3. 新しい合格の試験
| 作業 | 試験 | 成功数 |
|---|---|---|
| 009 | `tests/editor_tile_import.gd` | 56 |
| 010 | `tests/editor_tile_make.gd` | 43 |
| 011 | `tests/editor_height_tools.gd` | 29 |
| 013 | `tests/editor_map_settings.gd` | 39 |
