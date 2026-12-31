# TASK-3228　派生技の登録時に照合済みの範囲を利用

作者が許可した #3212 の移植技処理・C++・Windows DLLと仕様書。担当Codex、#228 #3228、起点0c23f5ec。技を兵種に登録するとき固定部品の派生先を検査し、検査済みの先頭から連続する範囲だけは繰り返さない。後から追加された部品、範囲外を指す部品、後でつなぎ直す部品、一時的なLua部品を含む場合も従来と同じ時点で登録の可否を決める。戦闘、保存形式、上限やルールの変更なし。旧新の登録結果・時間、決定性、複数技・召喚、独立レビュー、別ローカル実機と本線検査で確認する。

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_classic_registration.gd
deny: prototypes/09_strategy/data/**
```
