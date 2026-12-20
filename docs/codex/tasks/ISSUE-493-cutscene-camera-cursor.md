# ISSUE-493 カメラガイドのポインター

- 管理担当承認: #493 comment-7882456906、#228 comment-7882457201。
- 通常の全体下見でカメラ中心／途中の点は移動、枠の角は対応する斜め、ドラッグ中は手、空白は通常矢印。左右や上下の辺は元から伸ばせないので矢印のまま。
- 押し始めとカーソルの角判定を共有。描画・位置・ズーム計算・履歴・プレビュー・他のツール・製品素材・保存形式を変えない。
- 素材を自作する既存カメラ試験へ明示の camera-cursor モードを追加。通常編集のドラッグ・Undo/Redo・再生への切替も比較。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_camera_guide.gd
allow: prototypes/09_strategy/tests/editor_cutscene_camera_path.gd
```
