# #1635 シーンリストの＋と－
wave1226 f15d0278 第1段階。AviUtl2 2.1.21aの作成画面の実測値・選択肢を使用。＋と新規作成メニューから同じ画面を開く。OKでRootのタイムラインに帯を置かず、作品の編集用リスト editor_scenes に独立面を追加し切り替える。既存の行き来と履歴を利用。独立面を起点に埋め込みの編集を確認し、独立面の構造と内容を既存の入力検査に含める。－と削除は作成した独立面だけに限定しRootで取消可能。名前・設定欄は編集面に保持。ゲーム再生・配布・動画出力処理は対象外。プリセットと出力関連の未接続部を記録。2解像度で比較・実操作、独立レビュー、CI。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_dialog.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_heading.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_scene_navigation.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_list_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1635_scene_create.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1635-scene-create.md
allow: docs/codex/reports/images/issue-1635-scene-create.png
```
