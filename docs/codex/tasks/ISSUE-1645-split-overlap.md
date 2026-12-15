# #1645 別段へ分割片を重ねて配置
第1段階 wave1226 d598de75。AviUtl2 2.1.21aで分割した帯を別段で同時刻に置けることを実測。単独と複数の本体移動で同時刻になる場合に移動側の再生用グループを分ける。重ならない場合、クリッピングの土台の参照、同段の衝突回避、#1512の共通移動関数と検証は維持。音声時計・履歴・元の帯・選択外への影響を確認。旧ガイド試験では独立可能な場合と参照保護のケースを区別。重ねた分割片の補間にだけ任意の元ID motion_origin_id を保持。ファイル形式の切り替え・C++の変更なし。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_lane_drop.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_split_drop.gd
allow: docs/codex/reports/2026-12-15_ISSUE-1645-split-overlap.md
allow: docs/codex/reports/images/issue-1645-split-overlap.png
allow: prototypes/09_strategy/scripts/strategy/cutscene_key_tools.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_motion.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_split_drag.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_split_overlap.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_same_lane_drop.gd
```
