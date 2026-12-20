# ISSUE-2247 指定投擲弾の表示高さだけを原作に合わせる

- 起点 `3e252dad8862e814c3fe1526d459466aa61e9879`。#2247の投擲全体ではなく、正速度で進む明示設定付きの投擲弾の描画高さだけ。
- 同じ投擲距離の整数半分を半径として、半楕円の高さを既存の描画入力に返す。通常の高さ評価・座標・画像のXと角度・alpha・着地・追撃・当たり・HP・乱数・音を変えない。無指定、真偽値でない設定、落下/ARC、負方向/負高さ、地上や着地後は残す。
- 原作局所の横320pxとheight30では高さ48px。EXの実データ/通常入口と投影は約95→48px、左右/別速度で戦闘比較不変、147の描画対照。正式Windows DLLを取得して素材なしの描画入力、未指定/別方式、既存の戦闘回帰を再確認。原作とEXの着地追撃時刻の差は独立であり変更しない。
- 既存配備への設定追加、原作素材、旧保存形式、現用PCは対象外。

```scope
allow: prototypes/09_strategy/native/core/classic_core.cpp
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/native/core_tests/issue_2247_throw_render_height_test.cpp
allow: prototypes/09_strategy/tests/check_issue_2247_throw_render_height.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2247-throw-render-height.md
allow: docs/codex/reports/2026-12-20_ISSUE-2247-throw-render-height.md
```
