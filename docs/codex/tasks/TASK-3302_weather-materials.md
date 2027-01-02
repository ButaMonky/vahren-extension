# TASK-3302　地形更新後に現在の素材だけを降水用に分類する

#3302 #228。描画高速化Codex。起点25b38071、codex/used-weather-materials。作者の地形・天候の高速化、C++・DLL、独立レビュー後の取り込み許可による。

戦闘で選択済みの地形番号のうち使用中の番号をC++で抽出。雨雪の接触面の種類は既存の規則で都度分類し、地図全体の接触情報と屋根を従来どおり生成する。旧DLLや番号を持たないプレビューは従来経路。範囲外、重複、素材変更、波紋、決定性および実戦の描画を確認。

```scope
allow: prototypes/09_strategy/native/godot/weather_field.h
allow: prototypes/09_strategy/scripts/weather_scene.gd
allow: prototypes/09_strategy/tests/check_weather_render.gd
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/data/**
```
