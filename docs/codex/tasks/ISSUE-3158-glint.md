# ISSUE-3158 共通のきらめき

作者追加依頼。#3156 #228。本線 prototypes-02-09 a0466b0a、登録 codex/glint-spec、実装 codex/crystal-glint は #3160 と本登録の取り込み後に着手。独立レビュー後に本線とローカルへ反映。

- 氷や水晶に鋭く冷たい光、お菓子に柔らかい星。共通の追加レイヤーで動かし反射対象外。既存の光や動きには重ねない。画面外・停止・損傷と破壊、再入を検査。C++生成器で共通の連結画像を事前生成。画像内の発光候補を再利用し、多数時の負荷と静止時を比較する。
- battle_view.gd は表示する物の登録・状態更新・時間の受け渡しに限定。地図、素材原本、既存の影・反射・天候と戦闘計算には手を入れない。

```scope
allow: prototypes/09_strategy/tools/glint_bake.cpp
allow: prototypes/09_strategy/scripts/glint_pixels.gd
allow: prototypes/09_strategy/scripts/glint_pixels.gd.uid
allow: prototypes/09_strategy/scripts/glint_effect.gd
allow: prototypes/09_strategy/scripts/glint_effect.gd.uid
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_3158_glint.gd
allow: prototypes/09_strategy/tests/check_issue_3158_glint.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/shaders/**
```
