# ISSUE-3146　戦場の水平反射と負荷改善

作者指定の描画Codexが担当し独立レビュー後の本件の取り込みも行う。#228、#3146。対象 prototypes-02-09。登録起点 e16b56a8cde0075c581442cfe4451bf4a411d39d、登録枝 codex/reflection-scope。仕様取り込み後の本線を実装起点として #3146 に記録し、codex/reflection-surfaces で実装する。

## 対象

- 水、水平な鏡面、氷、磨いた床。地形の明示値を優先し、非反射面、地図外、足元の影に反射を出さない。画像の不透明部分と配置の足元から建物両面の接地線、木の根元、兵の足を推定する。元絵から確定しない面は近似と明記する。
- 深度と反射面の標高を使い、遮蔽と高低差を検証する。水だけを時間変化させる。カメラ再入、地形変更、まとめ絵の差替えを検証する。
- 画像解析や反射送信の負荷を測り、Godot 組込処理の利用、重複作業の削減などで改善する。DLL、C++ソース、アセット、ステージ、戦闘計算は変更しない。
- battle_view.gd は反射への接続のみ。#2622 の地形窓更新、#484 の投影影、#521 の行再利用、既存の照明・子オブジェクトを置き換えない。範囲拡張や競合は #228 に戻す。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/surface_reflections.gd
allow: prototypes/09_strategy/scripts/surface_reflections.gd.uid
allow: prototypes/09_strategy/shaders/ex_reflect.gdshader
allow: prototypes/09_strategy/shaders/ex_reflect.gdshader.uid
allow: prototypes/09_strategy/tests/check_issue_3146_reflection.gd
allow: prototypes/09_strategy/tests/check_issue_3146_reflection.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/assets/**
deny: prototypes/09_strategy/data/**
```

## 確認

1. Godot 4.7.2 の --headless --check-only で変更スクリプトを検査する。画面付き --script res://tests/check_issue_3146_reflection.gd で反射範囲とタイミング、接地・高低差・遮蔽を確認。非反射面、同時刻再入は差分0、期待領域での映り込みと水の時刻差は非ゼロ。既存の照明試験も再実行する。
2. EX実機の複数地図で原寸確認し、同じ入力で変更前後の負荷と画素差を記録する。本線の試験結果と分け、未検証項目を明記する。
3. git diff --check、tools/check_scope.py で実装差分NG 0を確認し、報告書を提出する。登録と実装の独立レビューは別に行う。
