# TASK-3230　拡大する技の連番をGPU内で切り出す

#228 #3212 #3230、担当Codex、起点6a53d4ab。作者の移植技の高速化、画質・戦闘結果の維持、仕様登録・独立レビュー後の本線取り込み依頼に基づく。技の拡大描画でGPU上にある画像の全体を読み戻す待ちを避ける。対応するRGBA8画像の整数範囲に限り描画スレッドで1コマを直接転送する。利用できなければ従来処理を維持。CPU側に画像の控えを追加しない。描画、解放、隣のコマとの境界、従来経路を試験し、別版のローカル本体では移植2000体で比較する。ステージ、戦闘、DLL、保存形式に変更なし。

```scope
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/tests/check_shot_frame_copy.gd
deny: prototypes/09_strategy/data/**
```
