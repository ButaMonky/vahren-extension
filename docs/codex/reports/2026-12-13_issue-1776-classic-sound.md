# #1776 原作式の技：sound の欄で効果音を鳴らす

- ブランチ：`claude/classic-sound`（`prototypes-02-09` から）
- 仕様：docs/codex/tasks/CLASSIC-SKILL.md §2.13

## したこと
- C++：部品に音の番号 `sound` を足した。部品が出たら、知らせ `EV_CLASSIC_SOUND` を1回出す（連射でも1回）。途中保存は版35の中に足した。
- GDScript（battle_sim.gd）：部品の `sound`（音の ID）を、戦闘ごとの番号にして C++ に渡す。`play_classic_sounds` が真のときだけ、知らせを `view_events` に積む。
- main.gd：戦闘の画面で `play_classic_sounds` を真にして、`{"type": "sound"}` の知らせを `Audio.se` で鳴らす。
- エディターの欄「音」の説明を直した。
- Windows 用の DLL を作り直した。

## 試験
| 試験 | 結果 |
|---|---|
| C++ の試験 9 本 | すべて合格 |
| check_classic_sound（新規） | 11 / 失敗 0 |
| 回帰（原作式の技・途中保存・召喚・合図など 30 本） | すべて失敗 0、check_strategy の値 9d4e0516a15f36f1 は変わらない |

## まだのこと
- Lua の fire で出した部品の音。
- 音を出した人の位置で左右に振り分けること。
- Linux 用の .so の作り直し。
