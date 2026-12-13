# #1645 レイヤー編集から子シーンを開く
#1563 第1段階。起点3f3d1c45。AviUtl2 2.1.21a のAlt＋ダブルクリックで親の位置を変えずに埋め込みシーンを開く。既存のシーン一覧と同じ子編集を使う。子の位置は編集中の親ごとに保持し、作品データには追加しない。通常ダブルクリック・Alt単独・ドラッグ・鍵・非シーン、子から戻る操作、2解像度の描画、独立レビュー・範囲検査・CIを確認。外部イベント参照の編集、シーン一覧の再設計は含めない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1645_open_child.gd
allow: docs/codex/reports/2026-12-13_ISSUE-1645-open-child.md
allow: docs/codex/reports/images/issue-1645-open-child.png
```
