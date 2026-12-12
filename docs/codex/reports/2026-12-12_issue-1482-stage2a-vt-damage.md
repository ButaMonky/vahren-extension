# #1482 段階②a 原作のダメージの式

仕様 [BATTLE-VT-COMBAT.md](../tasks/BATTLE-VT-COMBAT.md) §3・§3.1・§3.2・§6。作品の `rules.combat` が `"vt"` のときだけ新しい式。旧方式の計算・乱数・途中保存は不変。

## したこと
- C++ `Battle::attack`：解析どおりの式（威力の元5種＋固定×str%、耐性倍率表、c1・c2 の乱数、round の位置、段階0＝致死・10＝0、str 0＝0、固定は守りと最低値なし、damage_range_adjust、btl_min_damage、最後に高い所の補正）。回復の技も str があれば A×pct/100。
- UnitType に magic・magdef・dext・属性ごとの耐性段階、技に str 種類・pct・str_ratio・attr・range_adjust。入口 `set_unit_type_vt`・`set_vt_rules`（表は地図切替後の途中保存の読み戻しで登録し直す）。表の既定は C++ に持たせ、`data/rules.json` は変えない（今の途中保存を読めなくしないため）。
- GDScript：`unit_stats.gd` に属性の番号付け・`str` の読み取り（`{"type","pct"}` か `"attack*100"`）・C++ へ渡す値、`battle_sim.gd` で新方式のときだけ登録、`structures.gd` で城壁なども耐性・魔守りを持てる。
- `data/attributes.json`（`vahren-attributes` 版1）：原作の属性11・状態異常10＋効果の耐性名 cold。
- 既存の試験 check_vt_stat_names の1項目を「60刻み歩いた後の位置が同じか」で比べるように直した（新方式ではダメージが変わるため。目的は不変、レビューで確認）。

## ビルド
- Linux：`GODOT_CPP=/tmp/gcpp scons platform=linux target=template_release`（godot-cpp は基準と同じく build_profile なし）→ 3,017,568 バイト。
- Windows：`GODOT_CPP=/tmp/gcpp scons platform=windows target=template_release use_mingw=yes`（MinGW-w64 g++ 13.2.0 posix）→ 2,554,368 バイト。依存は KERNEL32・msvcrt のみ（基準と同じ）。Windows 実機では未実行。

## 試験（Linux・Godot 4.7.2 ヘッドレス）
| 試験 | 成功 | 失敗 |
|---|---:|---:|
| check_vt_damage（追加） | 41 | 0 |
| check_vt_stat_names | 37 | 0 |
| check_strategy（照合値は基準の .so と同じ） | 全件 | 0 |
| 戦闘の関係する既存試験24本 | 23本 全件 | check_ground_skill 5件（基準でも同じ5件） |
| C++ core_tests 5本 | 5 | 0 |

## 残り
- 作品ごとの attributes.json の読み込み（今は同梱の一覧、stage の `_attributes` で差し替え可）。
- 段階②b 行動の速さ、③ 魔力と回復、④ 状態異常、⑤ 制作画面、⑥ Lua。
