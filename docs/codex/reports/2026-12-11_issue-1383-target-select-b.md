# Issue #1383 成長⑤b：補助の技 ally_buff のデータと戦闘

- ブランチ：claude/project-thread-3c1jb4（起点 d27c29ef＝⑤a 取り込み後）
- 仕様：docs/codex/tasks/BATTLE-TARGET-SELECT.md（§1・§3・§8 ⑤b）
- 担当：architect（実装）、reviewer（独立レビュー：承認）、親（報告・PR）

## したこと
- combat_skill.gd：新しい技の種類 `ally_buff` と `target` の欄。`target_problem()` が誤りの理由を文で返す。ほかの種類の技に `target` があれば誤り。
- battle_sim.gd：人材の番号（ID の文字順）と目印（地図の地点・区域を名前の文字順）を作り、補助の型に対象選びとかける状態を登録。出撃・増援・途中保存の復元・地図切替で付け直す。作品に無い名前は -2 で渡し、警告は戦闘ごとに1回。`EV_BUFF` ごとに「かけたときの Lua」を1人ずつ動かす。
- battle_growth.gd：`EV_BUFF` は読み飛ばす（補助では経験値は入らない。入れたいときは「かけたときの Lua」の exp_add）。
- 見本 b04：状態 `b04_song`、補助の技 `b04_song`（渡し唄）・`b04_cheer`（掛け声）を追加（まだ誰にも持たせていない。既存の技は変えていない）。

## 決めた所
- 人材の番号と目印は、補助の技がある戦闘でだけ登録する（補助の技が無い戦闘の途中保存を版28以下のままにするため）。⑤d で `select_units` を使うときに条件を広げる。
- 目印は戦闘開始時の地図のものだけ。地図を切り替えても切替先の地点・区域は増えない（切替のたびに地点・区域が変わる作品では、後で見直す）。
- 地点と区域が同じ名前のとき、`base_mark` は地点を先に探す。
- `pick: "lua"` は ⑤d までは誰にもかけず、警告を出す。
- 状態が作品に無い補助の技は登録しない（`valid()` が先に弾くので、データが食い違ったときだけ）。

## 試験
- 新規 check_ally_buff_skill 31/0（4種の対象、再使用の間隔、途中保存後の名指し、名前の無いものの警告、valid の真偽）。
- check_b04_skill_sample 26/0、check_ally_heal 11/0、check_growth_battle 11/0、check_growth_exp 33/0、check_battle_checkpoint 26/0、check_skill_hit_lua 39/0、check_friendly_fire_skill 24/0、check_growth_lua 43/0、check_strategy の照合値 9d4e0516a15f36f1（変化なし）。

## 残り
- 地図切替を経た途中保存の復元と、版28からの復元での人材番号の付け直しは、直接の試験がない（処理は入れてある）。
- ⑤c スキルエディター、⑤d Lua。
