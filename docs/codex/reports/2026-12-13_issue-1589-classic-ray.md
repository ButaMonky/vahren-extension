# #1589 原作式の技 段階6：ray・force_ray（射線、見た目だけ）

- ブランチ：`claude/classic-ray`（`claude/classic-wave` の上）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.11

## 原作の確かめ方
作者の PC の原作の実行ファイルを読んだ（作者の了解あり）。
- 読む所（0x59F2B0）：ray の数を前から順に上の8ビットへ（α,R,G,B）。force_ray は on/off。
- 弾を作る所（0x5489AB）：色が 0 でなく、force_ray か撃った人が人の操作する側なら、弾に射線の印を付ける。

## したこと
- C++：部品の `ray_color`・`force_ray`（途中保存の版35の中。版は上げない）。`BattleNative.get_classic_shot_rays()` で弾ごとに8つの値を返す。
- GDScript：`ray_color()` で原作の文字列を読む。ray・force_ray を「見た目」のまとまりに移し、エディターで戦闘に渡る欄として出す。
- on/off で書く欄（force_ray と、#1588 で足した wave_rotate）が「on」の文字でも通るようにした（前は真偽だけで、原作の書き方の部品が読めなかった）。
- Windows 用の DLL を作り直した。

## 試験
| 試験 | 結果 |
|---|---|
| C++ の試験（classic_battle_test・classic_shot_test） | すべて合格 |
| check_classic_ray（新規） | 12 / 失敗 0 |
| 回帰 33 本（原作式 15 本・途中保存・巻き戻し・新方式・召喚・成長・合図・弾） | すべて失敗 0、check_strategy の照合値 9d4e0516a15f36f1 は変わらず |

## まだのこと
- 線を描くこと（弾の描き方、#1689 の側）。どちらの側が人の操作かもそちらで見る。
- 線の始まり・終わり・長さ（原作の描く所はまだ読んでいない）。
- Linux 用の .so の作り直し。
