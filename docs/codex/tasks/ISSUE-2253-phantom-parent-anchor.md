# ISSUE-2253 残像付きカットインの親画像の入場位置

担当3番。起点 c2d4e61c12f61894f4525019474aad456213dc81。ブランチ dot/2253-phantom-parent-anchor。
管理記録：#2253 comment-7880611590 / #228 comment-7880611725。

前PR #2607 と同じ厳密な移植対象・既存イベント印を利用し、親絵の入場中だけを原作の最終アンカー位置に表示する。既存のfrom/to、残像の数・位置・透明度、親の段階α、停止と解除、退場、別技、音、HPを変えない。退場・停止時間の原作差は別の確認範囲とし、既存の停止時間を固定短縮しない。画像・DLL・配備データ・旧セーブは変更しない。
受入：素材なしの左右と非対象対照、Windows実素材の左右・入場/終端の実画素、実移植グラフの自然発動/HP、停止フラグ保持。原作は局所実命令でゲーム全体実プレイは未確認。

```scope
allow: prototypes/09_strategy/scripts/battle_cutin.gd
allow: prototypes/09_strategy/tests/check_issue_2253_phantom_parent_wake.gd
```
