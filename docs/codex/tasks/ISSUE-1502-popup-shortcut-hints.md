# ISSUE-1502 三つのメニューに現在のショートカットを表示する

第1段階 #1563。担当は #228 コメント 7796921540、起点 788497b8、作業枝 `dot/1502-popup-shortcut-hints`。従来の #1502 はキーと既存操作の接続を維持し、本件では次の3行だけ、右列に現在の割り当てを表示する。

| 表示元 | 項目 | 既存の操作名 |
| --- | --- | --- |
| 上部の編集メニュー | オブジェクトを分割 | オブジェクトを分割 |
| 帯の右クリックメニュー | 分割 | オブジェクトを分割 |
| プレビュー再生部のメニュー | 再生 | プレビュー再生・一時停止 |

- 再表示で現在値を使う。主割当を優先し、主が空なら副を使い、両方空なら右列を消す。Ctrl、Shift、Alt の組み合わせも既存書式で表示する。
- 項目選択での実行と既存ショートカットの経路を変更しない。右列の表示から別の発火を登録しない。項目名、有効状態、選択、履歴、作品、再生位置に表示だけで影響しない。
- 3行の実メニューを使い既定・再割当・主副・解除を旧新対照し、通常選択とキーの実行がそれぞれ1回であることを確かめる。専用Windowsで統合／分離、2論理寸法の右列と文字切れ、既存のショートカット設定・上部メニューの正式回帰を確認する。物理または描画が未確認なら別記する。
- 対象外：停止ほかの項目、入力・表示の全パネル展開、メニュー配置規則、設定ファイル、メニュー独自書体、ゲーム・動画。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_popup_style.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_main_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_band_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_context.gd
allow: prototypes/09_strategy/tests/editor_issue_1502_popup_shortcut_hints.gd
allow: docs/codex/reports/2026-12-17_ISSUE-1502-popup-shortcut-hints.md
```
