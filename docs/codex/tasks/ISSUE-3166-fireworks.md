# ISSUE-3166 河川敷の花火大会

作者依頼。#228 #3156。ステージ担当。登録起点 prototypes-02-09 9754429f、登録 codex/hanabi-spec、実装 codex/hanabi。仕様登録後に実装し独立レビュー後に本線とローカルに反映。

双葉川大橋の既存の発射筒と発射台を使う。上昇の尾、開花、色変化と余光、しだれ、型物、時間差のある連発とフィナーレをプログラム描画。風向、停止、破壊後の新規打ち上げ停止、対象外地図、画面外、再入と負荷を検査。C++生成器で花形を事前計算し、描画データを再利用する。battle_view.gd は発射点と時間・風の受け渡しのみ。既存連番・他の演出・反射・影・地形・戦闘計算を変更しない。

```scope
allow: prototypes/09_strategy/tools/fireworks_bake.cpp
allow: prototypes/09_strategy/scripts/fireworks_data.gd
allow: prototypes/09_strategy/scripts/fireworks_data.gd.uid
allow: prototypes/09_strategy/scripts/festival_fireworks.gd
allow: prototypes/09_strategy/scripts/festival_fireworks.gd.uid
allow: prototypes/09_strategy/shaders/festival_fireworks.gdshader
allow: prototypes/09_strategy/shaders/festival_fireworks.gdshader.uid
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_3166_fireworks.gd
allow: prototypes/09_strategy/tests/check_issue_3166_fireworks.gd.uid
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/bin/**
deny: prototypes/09_strategy/data/**
```
