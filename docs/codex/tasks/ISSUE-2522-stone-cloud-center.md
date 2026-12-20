# ISSUE-2522 賢者の石の雲の描画中心

担当3番。起点 9a693817d2a595fbe3bd0b07558a021c5ddb4c66、ブランチ dot/2522-stone-cloud-center。
管理：#2522 comment-7880741594 / #228 comment-7880741714。

6属性の実移植の雲のref、部品の形状、所有ユニット型、元のhtnチップ寸法・足を一致させ、相対描画中心だけを合わせる。明示・省略の異なる既存の vt_draw をそのまま保存する。所有者なし/不一致、チップ違い、別技・誤型は従来表示。弾の位置・高さ・追随・HP・判定・音・補間・加算・配備設定・素材・保存を変更しない。
素材なし84対照、通常経路12条件の実移植・平地/移動段差、実素材描画18枚で元の描画と中心差だけを比較。原作は矩形・親参照・頂点の局所実命令のみで、ゲーム全画面・絶対座標比較ではない。

```scope
allow: prototypes/09_strategy/scripts/battle_sim.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/tests/check_issue_2522_stone_cloud_center.gd
```
