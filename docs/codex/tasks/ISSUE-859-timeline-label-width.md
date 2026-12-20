# ISSUE-859 タイムラインの段名列幅

対象 #859 の段名列幅だけ。許可パス: `prototypes/09_strategy/scripts/strategy/cutscene_editor.gd`, `prototypes/09_strategy/scripts/strategy/cutscene_timeline_scale.gd`, `prototypes/09_strategy/tests/editor_issue_859_timeline_label_width.gd`。管理仕様 `docs/codex/tasks/ISSUE-859-timeline-label-width.md` は別コミット。既定96論理px、通常レイヤー表示・非再生・見出しの列側境界7px内の無修飾左ドラッグのみ、幅96〜min(420, ウィンドウ45%を基本、下限96)、ダブルクリックで既定へ。時間目盛り・帯ヒット/編集、フッター倍率・矢印、再生位置と作品辞書は維持、幅の永続化・種別色・高さ・プレビュー・素材は変更しない。Windows通常画面125%で長い日本語の全文表示、境界、復帰、上下限、帯操作、時間座標、作品不変を回帰で確認。

管理記録: #859 comment-7880353429 / #228 comment-7880353611。開始 c9fd9d9e35fd653591ce5a4468502941fc373bb9。

```scope
allow: docs/codex/tasks/ISSUE-859-timeline-label-width.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_timeline_scale.gd
allow: prototypes/09_strategy/tests/editor_issue_859_timeline_label_width.gd
```

