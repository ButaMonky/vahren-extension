# #1588 原作式の技 段階6：wave（波のように進む）

- ブランチ：`claude/classic-wave`（`claude/classic-special` の上）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.10

## 原作の確かめ方
解析資料に wave が無かったので、作者の PC の原作の実行ファイルを Ghidra と objdump で読んだ（作者の了解あり）。
- 読む所（0x59D2A0）：`on`・`free`・`hold`・`interval`・`oneside`・`fix`・`min`・`max`・`rotate` と数だけの項目。角度は 数 × 0.01 × π/180。
- 弾を作る所（0x548F05）：始めの向き（oneside の確率で数の符号、そうでなければ乱数）、mode 1 は −向き × 90 度から、fix があれば 0 度。
- 1コマの動き（0x54D1F7）：もとの向き＋ずれで進み、その後でずれを変える。mode 1 は ±90 度で折り返し、mode 2 は interval ごとに折り返す。折り返さない確率が hold。fix のあいだはずれ 0。

## したこと
- C++：部品の wave の欄、弾のずれと向き（`wave_angle`・`wave_sign`）、1コマの計算 `step_wave`。途中保存の版35の中に足した（版は上げない）。
- GDScript：`wave_values` で原作の文字列を読む。エディターでは「動きの型」のまとまりに入れ、戦闘で効く欄として出す。
- Windows 用の DLL を作り直した。

## 試験
| 試験 | 結果 |
|---|---|
| C++ の試験 7 本（classic_shot_test に wave を5件足した） | すべて合格 |
| check_classic_wave（新規） | 12 / 失敗 0 |
| 回帰 32 本（原作式 14 本・途中保存・巻き戻し・新方式・召喚・成長・合図・弾） | すべて失敗 0、check_strategy の照合値 9d4e0516a15f36f1 は変わらず |

## まだのこと
- Linux 用の .so の作り直し。
- rotate の絵の向き（描き方の側、#1689）。原作で wave を止める印（意味が未確認）。
