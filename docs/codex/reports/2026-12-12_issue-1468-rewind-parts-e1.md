# #1468 巻き戻しの部品 段階E1：見本「時戻しの爆弾」と作者向けの一覧
- コミット：a60fab7a（ブランチ claude/project-thread-3c1jb4、起点 a2dd0da0。#1489 の修正の後）
- 仕様：docs/codex/tasks/BATTLE-REWIND-PARTS.md §6・§7 E1・§8 E1
## 変えたファイル
- data/strategy/b04_skill_sample/scenario.json：技 b04_rewind_bomb、状態 b04_possessed・b04_bomb_mark（人材には付けない）
- scripts/strategy/lua_author_reference.gd：場所「戻る直前」「時限の印」、段階B〜Dの関数、組み合わせの例3本。封印は通常の近接攻撃も止めることを書いた
- tests/check_rewind_bomb_sample.gd（新規）：作者の技の流れを1本通す（§8 E1 の 1〜7）
- tests/editor_lua_author_reference.gd：命中時の件数 20→31 だけ
- docs/codex/tasks/LUA-INFO-CATALOG.md：skill_sealed・timer_left を ○ に
## 見本の流れ
味方1人に rewind_save(味方)・使い手は skill_seal → 味方が倒れたら戻る直前の Lua で周りの敵に印（show・boom）を付け、使い手の封印を外す → 時が戻る → 倒れた刻みに boom の印の敵へ unit_damage 120。
## 試験
- check_rewind_bomb_sample 39/0（#1489 の修正前は 32/7。この試験で #1489 を見つけた）
- check_b04_skill_sample 26/0、editor_b04_skill_sample 28/0、editor_lua_author_reference 22/0
- check_battle_rewind 101/0、check_battle_rewind_lua 88/0、check_battle_timers 73/0、check_battle_skill_seal 45/0、check_lua_unit_hp 36/0、check_target_select_lua 35/0
- check_strategy 照合値 9d4e0516a15f36f1（変わらず）、check_battle_checkpoint 26/0
- check_authored_scenario_roundtrip 54/0、check_strategy_authoring 16/0、check_game_catalog 64/0 ほか b04 を読む試験すべて成功
## 独立レビュー
承認。小さい点：見本の説明文に「撃破の経験値は使い手へ」を書いてもよい。見本の対象（届く距離6・半径6の円からランダム1人）は作者が後で調整できる。
## 仕様から外れた所
- E1-7 の一覧の確認は新しい試験の中で行った。一覧は1関数1行にした。味方を倒す操作は adjust_unit_hp で行った（段階Dの試験と同じ）。
## 残り
- 段階E2（技の編集画面に「戻る直前の Lua」「印の Lua」の欄とボタン）。
