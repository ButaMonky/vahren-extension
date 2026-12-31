# TASK-3238　乱戦の技の表示分類を一度の描画処理内で再利用する

#228 #3212 #3238、担当Codex。起点84628d57。作者が依頼・許可した2000体戦高速化、仕様登録、C++・Windows DLLと独立レビュー後の取り込み。技の演出をまとめる compact_dense で部品番号から分類を取得した結果を同じ呼び出しの中だけで再利用する。分類表が変わる次の呼び出しには持ち越さない。異なる番号の衝突、未登録、負、連続する同じ番号、再分類を従来のスクリプトと比較。既存の試験と実機2000体で順序・戦闘記録・画像を確認。選別条件、画質、戦闘処理、ステージは変更しない。

```scope
allow: prototypes/09_strategy/native/godot/dense_fx.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: prototypes/09_strategy/tests/check_dense_lookup.gd
deny: prototypes/09_strategy/data/**
```
