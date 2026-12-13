# #1645 1コマ送りと戻しの案内
第1段階 #1563、8031b35e。担当 Dot、#228。再現記録 https://github.com/ButaMonky/vahren-extension/issues/1645#issuecomment-7679470640
_sync_timeline_transport() の1コマ送り・戻しのヒント2文のみ。PageUp/Downは既定で移動量A、矢印は再割当できるため固定キー案内を外す。動作と端の無効理由は変えない。中央の往復・端・再割当の既存試験を無音実行し、範囲検査と報告・独立レビュー・CIを行う。試験ファイルは変更しない。
```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: docs/codex/reports/2026-12-14_ISSUE-1645-frame-tooltip.md
```
