# #1645 レイヤーの動画ドロップ時に音声を分離
第1段階 #1563。起点303b5e64。2.1.21aの説明書、3メニュー、設定と静的資料を照合。指定した段に落とす動画では既定オフで音声付き動画を1帯、オンで映像と音声を同時刻に配置。音声を置けない重複段は飛ばす。読込を始めた時の指定で配置し、一度で取り消す。既存の変換経路を使用。位置指定なしの旧試験、空シーン設定、デコーダー、再生・配布の拡張は対象外。
#2226 の新規2帯試験には分離オンの前提を明記し全期待値を維持。元の editor_cutscene_media_drop.gd は変更しない。切替と配置、履歴を2解像度・無音隔離で確認し独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_position.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_object.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_isolated_drop.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_video_separation.gd
allow: docs/codex/reports/images/issue-1645-video-separation.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-video-separation.md
```
