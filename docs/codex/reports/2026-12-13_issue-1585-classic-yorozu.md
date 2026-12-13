# #1585 原作式の技 段階6：yorozu（補足の設定）

- ブランチ：`claude/classic-yorozu`（`claude/classic-status` の上）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.8

## したこと
- `scripts/classic_skill.gd`：yorozu を読む `yorozu_values` を足した。弾の技では `type`・`radius`・`thm` を、回る向き・回る半径・山の高さの上限の欄として C++ へ渡す（同じ意味の欄が無いときだけ）。
  - エディターでは yorozu を「動きの型」のまとまりに移し、戦闘で効く欄として出す。
- `scripts/classic_status.gd`：能力ごとの値も同じ読み方を使う。
- C++ と途中保存は変えていない（.so・.dll の作り直しは不要）。

## 試験
| 試験 | 結果 |
|---|---|
| check_classic_yorozu（新規） | 11 / 失敗 0 |
| check_classic_*・editor_classic_*（ほか 11 本） | すべて失敗 0 |
| check_strategy | hash 9d4e0516a15f36f1（変わらず） |

## まだのこと
- 作者のデータの yorozu には、special の技で使う名前（部隊の数など）も多い。#1586 で読む。
