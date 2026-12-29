# TASK-3183　戦闘の天候描画と大規模戦の計測

作者が #3183 の仕様登録、C++、Windows DLL を明示許可。起点 89729d40。既存の天気状態に連動して29種類の表示、編成での天候指定と霧濃度、地形と水際に応じる粒子を追加する。霧の模様・深度は等倍を保つ。ローカル専用の影・反射・暗視ルールは持ち込まない。ステージや戦闘乱数・保存形式は変更しない。既存の技や物の演出を維持する。旧拡張では未登録クラスを呼ばない。

標準降水の二重化を避けるため、gimmick_view の rain 登録だけを制御する。入力台本・保存照合は加工しない。

## 確認
Windows release で同じ種の決定性を確認。照合値は変えない。編集画面の選択、天候遷移、等倍の画素と負荷、実地図の2000体移動中の各フレームを調べる。60fps維持の可否を遅いフレームも含めて報告。検証用の増強はテスト内だけとする。

```scope
allow: prototypes/09_strategy/native/godot/weather_field.h
allow: prototypes/09_strategy/native/godot/register_types.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/data/strategy/rules.json
allow: prototypes/09_strategy/tests/check_weather_render.gd
allow: prototypes/09_strategy/tests/bench_weather_pan.gd
allow: prototypes/09_strategy/scripts/gimmick_view.gd
allow: prototypes/09_strategy/tests/check_weather_render.gd.uid
allow: prototypes/09_strategy/tests/bench_weather_pan.gd.uid
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/ex_atmosphere.gd
allow: prototypes/09_strategy/scripts/ex_atmosphere.gd.uid
allow: prototypes/09_strategy/scripts/weather_scene.gd
allow: prototypes/09_strategy/scripts/weather_scene.gd.uid
allow: prototypes/09_strategy/scripts/weather_catalog.gd
allow: prototypes/09_strategy/scripts/weather_catalog.gd.uid
allow: prototypes/09_strategy/scripts/field_environment_picker.gd
allow: prototypes/09_strategy/scripts/field_environment_picker.gd.uid
allow: prototypes/09_strategy/scripts/test_battle_picker.gd
allow: prototypes/09_strategy/shaders/ex_sky.gdshader
allow: prototypes/09_strategy/shaders/ex_sky.gdshader.uid
allow: prototypes/09_strategy/shaders/ex_fog.gdshader
allow: prototypes/09_strategy/shaders/ex_fog.gdshader.uid
allow: prototypes/09_strategy/shaders/weather_drops.gdshader
allow: prototypes/09_strategy/shaders/weather_drops.gdshader.uid
allow: prototypes/09_strategy/shaders/ex_dusk.gdshader
allow: prototypes/09_strategy/shaders/ex_dusk.gdshader.uid
deny: prototypes/09_strategy/native/third_party/**
deny: prototypes/09_strategy/bin/*.so
```
