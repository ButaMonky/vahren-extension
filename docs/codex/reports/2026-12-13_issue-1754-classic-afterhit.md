# #1754 原作式の技：afterhit（当たったときに出す部品）

- ブランチ：`claude/classic-afterhit`（`claude/classic-ray` の上）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.12

## 原作の確かめ方
作者の PC の原作の実行ファイルを読んだ（作者の了解あり）。当たり1回の処理で体力を減らした後、体力が残っていれば afterhit、尽きていれば afterdeath を出す。ユニットに当てる所（0x55ABB0）と、物に当てる所（0x55B080）の両方で同じ。

## したこと
- C++：部品の一覧に `afterhit`（番号 8）を足した。当てる所（`ClassicRunner::strike`）で、倒れなければ afterhit、倒れたら afterdeath を出す。途中保存は版35の中。
- GDScript：欄「当たったときの部品」（afterhit）を足し、部品を指す一覧として C++ に渡す。Lua ではまだ書けないと断る。
- Windows 用の DLL を作り直した。

## 試験
| 試験 | 結果 |
|---|---|
| C++ の試験 7 本 | すべて合格（afterhit の 6 件を足した） |
| check_classic_afterhit（新規） | 失敗 0 |
| 回帰 34 本（原作式 16 本・途中保存・巻き戻し・新方式・召喚・成長・合図・弾） | すべて失敗 0、check_strategy の照合値 9d4e0516a15f36f1 は変わらず |

## まだのこと
- Lua の shot{...} で afterhit をつなぐこと。
- Linux 用の .so の作り直し。
