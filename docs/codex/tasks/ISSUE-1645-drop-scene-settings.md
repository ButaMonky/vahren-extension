# #1645 空のシーンへのドロップ時にシーン設定を合わせる
#1563 第1段階。起点51461389。2.1.21aの説明書932行、実機メニュー3点・既定値0・静的調査に基づく。単一動画を空のレイヤー編集へ落とし、このオプションが有効なときだけ元素材の有効な寸法・フレームレート・音声周波数を既存シーン設定欄とステータスへ反映。動画追加と同じ履歴で戻す。変換前情報を利用し、ゲーム・描画サイズ・時間計算・変換方式は触らない。関連試験、2解像度の隔離描画、独立レビュー。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_blank_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_import.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_drop_scene_settings.gd
allow: docs/codex/reports/images/issue-1645-drop-scene-settings.png
allow: docs/codex/reports/2026-12-15_ISSUE-1645-drop-scene-settings.md
```
