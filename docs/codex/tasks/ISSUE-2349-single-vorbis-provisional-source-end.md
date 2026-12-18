# ISSUE-2349：単独の外部Ogg Vorbis配置で捨てていた一時リソース生成を省く

- 担当管理：[#228 c7845971606](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7845971606)。起点 `5d6d3d3323c06795c0215406dae83c9d725e49fc`（`prototypes-02-09`）、専用枝 `dot/2349-single-vorbis-provisional-source-end`。
- この仕様を先行。後続の変更対象は次の3葉のみ。

```scope
allow: prototypes/09_strategy/tests/acceptance/author_single_vorbis_provisional_source_end.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: docs/codex/reports/2026-12-19_ISSUE-2349-single-vorbis-provisional-source-end.md
```

## 対象と保護
- 通常タイムラインへ外部の実Ogg Vorbisを直接1ファイル置き、同じ元パスの通常音声帯1本が確定する場合のみ。展開前の単独元入力を記録し、確定時に元パス・音声パス・配置を照合。既存プロジェクト資源ではなく先頭のVorbis識別パケットが陽性のとき、直後に捨てる仮Inspector用生成を既存の所有者条件で省く。Canvasでの確定取り込みは残す。
- フォルダ、重複指定、混在、対象外を含む入力、WAV/MP3、Opus、プロジェクト資源、動画差替と付属音は変更しない。終端の表示、クリック待ち、再生・停止、音量・定位、履歴、波形、600秒/容量上限、保存、既存試験、Native、CIは維持。全体のファイル検証、無通知の同名差替え検知、速度・メモリ・I/Oや実画面を改善したとはしない。
- #1514の枝・変更には触らず、同じ入口/確定処理の同時統合をしない。いずれかの関連変更が先行した場合は最新起点と担当を記録し、混在・Opus・既存形式・Undoの継続確認まで後続を保留。#1477、#2430は別作業。

## 合格
1. 正規Godot 4.7.2 headless/Dummy、合成入力のみ、別々の所有プロファイル。旧599秒は同じ帯に終端用リソースが2個、新は1個。同じ終端、300秒付近から実再生位置・後半の音の成分、停止/解放を確認。旧の意図不合格と準備不成立は区別。
2. 同じ実Boardで601秒が拒否され保存状態と履歴が変わらず、Undoで元の文書へ戻る。短WAVの再生/停止・2資源を保持。フォルダ/対象外込み/混在/重複の実入力、既存動画差替の拒否、WAV/Opus等の識別対照、既存WAVバッチの短長両順/JUNKも確認。
3. 専用結果の実OS・生stderr・両EOF・終了時の所有残留0を確認。Opusは識別対照と実再生を区別。追加の音源ファイルは登録しない。別担当の査読・現本線合成・既存CIを揃えて統合する。専用合成入力試験は既存CI結果で代用しない。
