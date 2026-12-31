# TASK-3236　攻城判断の区域番号を一括転送する

#228 #3212 #3236、担当Codex。起点96f66899。作者が依頼・許可した2000体戦の高速化、仕様登録、C++・Windows DLLと独立レビュー後の取り込み。移動種ごとの区域番号をGodotへ渡す際に一括で書き込む。配列の長さと順序、負の値、取得後の配列の独立性、空配列を確認。既存の城壁・攻城試験とローカル2000体戦を比較。公開API、地形と命令、素材は変更なし。

```scope
allow: prototypes/09_strategy/native/godot/battle_native_read.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_region_copy.gd
deny: prototypes/09_strategy/data/**
```
