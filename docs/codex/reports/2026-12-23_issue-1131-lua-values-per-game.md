# #1131 地形Luaの保存値を作品ごとに分ける（2026-12-23）

- 起点：`prototypes-02-09@c6c6871`、作業枝 `claude/project-thread-td9l18`
- 担当：Claude（スレッド「見本の物語を最後まで遊べるようにする」）

## 見つけた不具合
地形Luaの `save_value` / `load_value` と戦闘開始の記録は `user://terrain_lua_values/<世界名のハッシュ>/` に置かれていた。
置き場が「世界名」だけで決まり、遊んでいる作品（見本・登録作品・試遊）を区別していなかったため、
同じ世界名（空なら「共通」）を使う別の作品どうしで値が混ざった。#1131 の合格条件「Lua save_value/load_value は所属作品だけを参照する」に反する。

## 直したこと
- `bridge.gd` に `game_data_folder()` を追加。セーブの置き場（`save_path`）と同じ考え方で作品の区分名を返す。
  - 直接起動・標準ゲーム：空（従来の置き場のまま）
  - 見本：`examples`、登録作品：作品ID（`author_…`、正しいIDだけ）、試遊：`trial/<区分>`
- `terrain_lua_context.gd` の置き場を `values_dir()` にまとめ、区分があれば `user://terrain_lua_values/games/<区分>/<世界名のハッシュ>/` を使う。
- 保存の形（中身）は変えていない。見本・登録作品で以前に保存した値は新しい置き場からは見えなくなる（完成前は古い保存を読めなくてよい、という作者方針 #1482 に従い変換は作らない）。

## 試験
- 新規 `tests/check_issue_1131_lua_values_per_game.gd`：10成功・0失敗（作品A/B・見本・直接起動・試遊で値が混ざらず、元の作品へ戻ると自分の値が読める。不正な作品IDは置き場に使わない）。
- 関連：`lua_trusted` 27/0、`check_terrain_lua_weather` 9/0、`check_terrain_lua_effects` 16/0。

## 未確認・残り
- 登録解除の通常の画面はまだ無い（Codex の 12/20 の検証どおり）。解除した作品の保存値の掃除はしていない。
- 戦闘再開・サムネイル・素材の作品ごとの分離は、既存の試験（`check_launcher_same_name_games`、`check_game_save_profiles` ほか）で本線のまま合格を確認。
