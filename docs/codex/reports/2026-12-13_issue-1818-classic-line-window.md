# #1818 戦闘中の台詞を、原作どおり顔の絵つきの窓で出す

- ブランチ：`claude/classic-line-window`（`prototypes-02-09` から）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.15
- 原作の解析：研究リポジトリ REF_SIMPLE_BATTLE_ENGINE.md §23（静的。実機の照合はまだ）

## したこと
- battle_view.gd：台詞の層を、頭の上の文字から、画面の下の窓（顔の絵＋文字）に作り直した。大きくなる 16 コマ・出ている `btl_msgtime` コマ・消える 32 コマ、最大 24 個、同じ人の窓の使い直し、顔の絵の外側 2 割のぼかしを原作に合わせた。
- battle_sim.gd：台詞の知らせに、顔の絵（兵種の `face`）と長さ（決まりの `btl_msgtime`、既定 50）を足した。
- main.gd：知らせの顔の絵と長さを窓に渡す。
- C++ と途中保存は変えていない。

## 決めたこと（仮）
- 1 コマ＝1/60 秒。原作で戦闘の 1 コマ（1/100 秒）か描く 1 回かが未確認。読める長さの方を選んだ。
- 窓が重なるときは上へ積む。原作の重なりの調整（0x4C3DC0）は未確認。

## 試験
| 試験 | 結果 |
|---|---|
| check_classic_line（8 項目足した） | 19 / 失敗 0 |
| check_classic_sound・check_classic_multi_skill | 失敗 0 |
| check_issue_1787_battle_view_smalls | 28 OK / 0 NG |
| check_strategy | 値 9d4e0516a15f36f1 は変わらない |

## まだのこと
- 実機での照合（コマの速さ・窓の置き場所・重なり）。
