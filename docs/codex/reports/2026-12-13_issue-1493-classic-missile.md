# #1493 原作式の技 段階2：弾の基本（C++）

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §2・§3（段階2）。解析資料 REF_SIMPLE_BATTLE_ENGINE §5・§11 に合わせた。ブランチ `claude/classic-skill-2`（段階1の `claude/classic-skill-1` の上に積んでいる）。

## 作ったもの
- `native/core/classic_core.h`・`.cpp`（新規）：部品・技・弾の形と「弾の係」ClassicRunner。原作の飛び道具の1反復どおりに、待ち → 動く（homing）→ 終わり（time・range、next_last）→ next_interval → 当たりを調べるコマか（動く弾・止まった弾・damage −1／−2 以下）→ 当たり（bom なら範囲の全員、onehit、hard 0 なら貫かない）→ 当たったときの次の部品、を1コマずつ進める。新しい弾はそのコマの終わりに一覧へ入れる（更新の途中で一覧を変えない）。
- `native/core/battle_core.*`：兵種に原作式の技を持たせ、攻撃の回に入口の部品を出す。当たりは新方式のダメージの式（部品の str・attr）に高い所の補正を掛ける。原作の1秒100コマは「刻み × 100 ÷ tick_rate の切り捨て」まで進めて合わせ、弾の無い間は数えない。ダメージの式を技の欄だけで呼べる形（`vt_damage_of`・`vt_strength_of`）に分けた（計算は変えていない）。
- `native/core/battle_checkpoint.cpp`：原作式の技を登録した戦闘だけ版32で保存し、飛んでいる弾を書く。読み戻しでは部品の表と型の技の番号を、登録し直した今の値で残す。ほかの戦闘の版は変えない。
- `native/godot/battle_native.*`：`supports_classic_skill`、`add_classic_part`、`set_classic_part_next`、`add_classic_skill`、`set_unit_type_classic_skill`、`get_classic_shots`（8つ組）。
- `scripts/classic_skill.gd`：入口から辿れる部品に番号を振る `resolve`（別の技の部品・輪は同じ番号）、C++ へ渡す形 `native_part`、射程 `reach_tiles`。
- `scripts/battle_sim.gd`・`strategy/squad_authoring.gd`：隊長の原作式の技を型に登録（読めない技は知らせて普通の兵）。入口の部品の mp を消費魔力に。
- `scripts/battle_view.gd`：弾を仮の光の線で描く（絵は段階4）。

## 段階2で決めたこと（解析で確かめきれていないものは「仮」）
- **next〜next4（仮）**：一覧の部品を全部出す。`next_order` なら一覧から1つずつ順に出す。解析資料でも一覧ごとの違いは未確定のため。`pair_next`・`just_next` は読み込みと参照の確認だけで、まだ出さない。
- **rush の角度（仮）**：`rush_degree` ずつ、真ん中が 0 になるように左右に開く。`rush_interval` コマずつ遅らせる。
- **sword**：最初のコマに狙う相手へ1回当て、相手の所から次の部品を出して終わる（隣にいるかは今の射程の判定）。
- **当たりの形**：弾の四角（w×h px）とユニットの円（半径 × 32px）の重なり。味方には当たらない（attack_us は後の段階）。
- **弾の数の上限**：1つの発動から 512 発、全体で 4096 発。部品の輪はここで止まる。
- 時間の終わりは当たりの判定より先（原作の順）。止まった弾 hard 5・time 20 なら当たりは f＝0・5・10・15 の4回。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| C++ `core_tests/classic_shot_test.cpp`（新規・弾の係） | 23 成功・0 失敗 |
| C++ `core_tests/classic_battle_test.cpp`（新規・戦闘につないだ所と途中保存） | 13 成功・0 失敗 |
| C++ 既存の単体試験5本（arrive_facing・friendly_fire・skill_seal_hp・target_select・unit_growth） | すべて失敗 0 |
| `tests/check_classic_missile.gd`（新規） | （DLL を作り直してから記入） |

## 残り・注意
- Linux 用の `.so` はこの PC（WSL なし）では作れない。作り直せる環境（Claude Duet・作業用の Linux 環境）で作って同梱し、照合値を比べる必要がある。
- 段階3（回復 #1494）、段階4（動きの型と見た目 #1495）、段階5（Lua #1496）は別の PR。
