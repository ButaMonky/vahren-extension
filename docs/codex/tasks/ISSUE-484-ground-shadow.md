# ISSUE-484　地形・オブジェクトの投影と日陰の受光

- 影の実装・不具合修正は Claude Code、描画Codex は調査引き継ぎと報告を担当。#228 で調整。作者依頼による先行登録。登録起点 ea866e20f78dc7395bba6e0562390a7dfb467494、対象 prototypes-02-09。
- この仕様を独立レビュー後に取り込んでから、実装の起点 SHA と担当を #484 に記録し、独立コピーの claude/484-ground-shadow で作業する。登録と実装は別々に検査・レビューする。取り込みは作者または指名担当が行う。
- #521 の高速化は Claude Code 担当。#2622 と重なる battle_view.gd の地形窓更新は、担当間で受け渡し順を #228 に記録するまで保留。#3139 の再入補正が先に入れば再利用し、未収録なら担当合意後にこの範囲で一度だけ導入する。#3136 の地形合成補正は別件。#3138 と #3140 は資料。

## 実装と境界

1. 本線の既存深度形式を使い、地形窓の安定したサンプリング、影の登録・破棄・再入、地形遮蔽、投影と受光用シェーダーの接続を先に移植する。ローカル実行版の一括置換は禁止。
2. 画像の輪郭・足元から厚みと形状を推定し、建物・樹木・道標・大型画像・同寸ループ連番に適用する。矩形代用を復活させない。連番は足元固定、同一輪郭を共有し、容量不足ならクリップ全体を既存の輪郭投影に戻す。破壊時に古い影を残さない。
3. 同一光源の重なりは最も強い遮蔽を使い、地形の日陰でユニット・建物・樹木の受光も抑える。ユニットの既存接地影は維持。#484 の朝夕の光向き・長さとユニット自身の長い投影は別途検証が必要で、この移植だけで Issue 全体を閉じない。
4. キャッシュ戦略・先読み・ネイティブ転送・戦闘計算・ステージ・素材は変更しない。別ファイルや別担当の変更が必要なら作業を保留し #228 に戻す。

```scope
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/shaders/grounded_shadow.gdshader
allow: prototypes/09_strategy/shaders/terrain_cast.gdshaderinc
allow: prototypes/09_strategy/shaders/terrain_window_sample.gdshader
allow: prototypes/09_strategy/shaders/sprite_batch.gdshader
allow: prototypes/09_strategy/tests/check_issue_484_sunlight.gd
deny: prototypes/09_strategy/native/**
deny: prototypes/09_strategy/data/**
deny: prototypes/09_strategy/assets/**
deny: prototypes/09_strategy/bin/**
```

## 実装の確認手順

- 本線起点と候補を同じ Godot 4.7.2、時刻・カメラ・乱数で比較する。専用試験は本線だけで動く生成画像と地形を用意し、影なし、平地、6px以下の段差、48px超の崖、同種と異種の影の重なり、日陰の受光、透明な隙間、画面外からの再入、破壊差分を確認する。
- 試作09で battle_view.gd の --headless --check-only と、画面付き --script res://tests/check_issue_484_sunlight.gd を実行。影無効時の対象外変化、同時刻の再入差、連番更新と再構築の差、破壊収束後と再構築の差はそれぞれ0画素。影が出ない偽陽性を避け、期待領域の暗化と重複時の濃度も判定する。
- 実機で複数地図の原寸画像と読込・描画時間、使用した版と未確認項目を記録。EX固有の素材がない場合は代替と区別し、ローカル版の結果を本線の合格に流用しない。
- tools/check_scope.py にこの仕様と実装起点を渡し NG 0、git diff --check、独立レビュー、#228 への結果報告を経て実装の取り込みを判断する。
