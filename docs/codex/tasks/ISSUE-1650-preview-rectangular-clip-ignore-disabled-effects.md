# #1650 通常図形・PNGの矩形クリッピングと他付加の明示OFF

先行仕様。起点 `935287a7141fbbf2306885a224e45f026689f042`。[公式起点追補](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7824705103)。既存の [担当範囲](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7820399053) と [対象の明確化](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7820418975) を保つ。試験実行は別途の正式貸与時のみ。旧d5e5候補／要約74・88はバイト同一性を証明できないため、包含・参照・復活しない。

## 変更内容

編集下見で、もともと単独矩形クリッピングが適用できる通常の図形（角丸・非角丸）または静止PNGだけ。有効な矩形クリッピングが同帯に1件、他の付加が全て真偽値の明示OFFかつ正規入力なら、単独と同じ四辺を使う。OFF位置の前後に依らず、設定・保存・履歴・選択・元RGBAと姿勢・他帯・既存描画の順序は変えない。有効2件以上、有効0、別種だけ、中心変更ON、図形型の背景、破損値は既存のまま。陰性で無効な項目に偽のデフォルトを与えない。

製品変更は `cutscene_preview_rectangular_clip.gd::enabled_edges` の単独有効選択のみ。既存 `stamp / _ordinary / slice`、Canvas/PreviewCanvas/Sample、Guide/Pair、Glow、他の合成、本編、保存、既存保護試験と動画専用 `_frame_clip_art` は変更しない。別勘定の#2415共通選別への接続（必要になっても別範囲）や追加shaderなし。

## 試験・赤の扱い

新専用実Boardの同一ソースで、既存のPNGドロップ、メニュー項目シグナル、四辺SpinBox、既存見出しOFF、Undo/Redo、停止時刻を使う。対象はPNG／角丸／非角丸。単独、両ON、OFF、Redo、OFF先頭、他帯、明示中心変更ON、全OFF、0辺、背景、不正OFFを対照。OFF・Redo・OFF先頭だけが既存物理1件条件で失敗する見込み（3素材×3、未実測）。入口や既存対照が落ちた場合は再現成立と扱わず製品を変更しない。既存用 `--editor-wired --figures`、画素 `--pixels`、標準ランナー/CIはこの実Board専用と別。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_rectangular_clip.gd
allow: prototypes/09_strategy/tests/editor_issue_1650_preview_rectangular_clip_ignore_disabled_effects.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1650-preview-rectangular-clip-ignore-disabled-effects.md
deny: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_sample.gd
deny: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
deny: prototypes/09_strategy/tests/editor_issue_1650_preview_rectangular_clip.gd
```
