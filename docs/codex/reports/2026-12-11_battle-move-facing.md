# 戦闘：右クリック長押しドラッグを「向き＋前線」に変更

- 作者決定（2026-12-11 カード）：案A。押した点が前線の中心、ドラッグの向きが部隊の向き、幅は部隊数で自動。図は `/mnt/project-files/ui/squad-drag-options.png`。先の PR #1353（引いた線が前線）を置き換える。
- C++：`Battle::order_move_facing(squad, p, facing)` を追加。着いたとき（移動命令が終わる所）に `sq.facing` と隊長の向きを指定の向きに揃える。新しい欄 `has_arrive_facing / arrive_facing` は**保存（チェックポイント）に入れない**（復元すると向きの指定だけが消え、移動は続く。保存形式は変更なし）。通常の `order_move` は指定を消す。長さ0・非有限の向きは無視。
- GDScript：`battle_sim.gd` に `order_move_facing`、`battle_move_line.gd` に `front_ends`（前線の両端）、`main.gd` の `_command_line` と描画（橙の矢印と前線）。短いクリックは従来どおり。
- ビルド：Linux の .so と Windows の .dll を作り直して同梱（mingw のクロスビルド。Windows 実機では未確認）。
- 試験：`core_tests/arrive_facing_test.cpp`（C++）、`tests/check_battle_move_facing.gd`（3件）、`tests/check_battle_move_line.gd`（11件）。既存の friendly_fire（C++・GDScript）、勝ち条件、貫通弾の試験も成功。
- 未対応：実画面の操作確認、前線の幅の調整（部隊数で自動の最小間隔4マス）、隊列（横一列/かたまり）の切替との関係。

## レビュー後の修正
- 向き指定は、攻撃・追従・解除・地図切替・自動AIの攻撃切替など、移動命令を上書きする全ての所で消す。C++ 試験に「攻撃で上書き」「追従で上書き」を追加。
- 注意：命令の記録（order_log）は "move" のみで、向きは記録しない。描画の前線の長さは目安（実際の幅は部隊数×間隔）。
