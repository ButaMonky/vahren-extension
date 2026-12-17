# #1193 クリック待ちの重複を拒否した目印ドラッグに理由を表示する

統合・分離を問わず、編集タイムラインの目印をドラッグして既にクリック待ちがある同じ時刻へ離し、既存の重複保護が移動を拒否したときだけ、元の「同じ時刻にクリック待ちは1つだけ置けます。」をそのタイムラインの目印帯に表示する。既存ガイドの文字と配色を使い、離した位置に沿って枠内に収める。入力を持たない描画とし、ポップアップ、ツールチップ、フォーカス変更、ログは増やさない。長く残さず、2.5秒で消す。次の目印操作、Esc、場面・パネルの離脱でも消し、古い期限で次の案内を消さない。

重複判定、再生位置の既存の動き、クリック待ち、再生・音声、作品・保存形式・履歴・Undo/Redo、および通過メモ・秒/コマ欄の既存経路は変更しない。共通Layout、書き出し、本編、AviUtl2互換は対象外。

1920×1080／1366×768の実論理寸法で、目印Bを既存のAへドラッグし、保護と作品不変のまま理由だけが見えることを、同一の合成入力試験で旧新比較する。両端への配置、時計・履歴・ログ・入力フォーカスの維持、有効な移動とUndo/Redo、通過メモ、Esc、離脱、旧タイマーと再表示を採点する。Cloudの論理確認とWindowsの実描画・物理入力を区別する。

管理 #228 c7810475700、基点 28b49fcf17afacfbeb5a852ebe7afb0c145d9280、枝 `dot/1193-marker-duplicate-stop-notice`。保護対象を変更できる例外は、この正式仕様1枚の先行コミットに限る。

```scope
allow: docs/codex/tasks/ISSUE-1193-marker-duplicate-stop-notice.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_issue_1193_marker_duplicate_stop_notice.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1193-marker-duplicate-stop-notice.md
```
