# ISSUE-3178 水平面への部材ごとの反射
作者の登録・統合依頼 #228 #3178。起点 88cf509f。登録 codex/plane-3178-scope、実装 codex/plane-3178。独立レビュー後に作者許可で取り込む。
## 目的
等角投影の柱・上梁・柵の傾きと床側面・欄干を画像から推定。水面、鏡、氷、床の反射で部材の位置を保つ。ステージ識別・素材編集・通行や影の変更をしない。
```scope
allow: prototypes/09_strategy/scripts/surface_reflections.gd
allow: prototypes/09_strategy/scripts/reflection_structure.gd
allow: prototypes/09_strategy/scripts/reflection_structure.gd.uid
allow: prototypes/09_strategy/shaders/ex_reflect.gdshader
allow: prototypes/09_strategy/tests/check_issue_3178_plane.gd
allow: prototypes/09_strategy/tests/check_issue_3178_plane.gd.uid
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/assets/**
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
```
## 試験
Godot 4.7.2、既存反射・橋と新規試験、EX 複数地図で比較。git diff --check、tools/check_scope.py 実装 NG 0。
