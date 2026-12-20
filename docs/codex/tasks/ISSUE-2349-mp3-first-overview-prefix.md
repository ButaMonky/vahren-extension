# ISSUE-2349 MP3の最初の波形を先に表示する

担当5番。起点 `49d94a62ef5faa01e4c5e70b0310eac93adce376`、作業ブランチ `codex/2349-mp3-first-overview-prefix`。#228 の担当記録に従う。

通常のMP3取り込みでは、既存の波形ワーカーで先頭1.2秒の表示用ピークを先に求め、表示後は従来の波形解析に引き継ぐ。新しいスレッドを増やさず、最終ピーク・時間範囲と再生資源を変えない。取消・参照破棄で不要な表示を残さない。WAV/Ogg・帯のトリム・複数素材の順序・旧セーブ形式は変更しない。

短尺および120秒のMP3で初実画素を比較し、4本一括時の先頭波形と画面応答が従来より悪化しないこと、WAV/Ogg・最終ピーク・取消と正式の波形描画回帰が合格することを確認する。4本の後続待ちの解消は本変更に含めない。

```scope
allow: docs/codex/tasks/ISSUE-2349-mp3-first-overview-prefix.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd
allow: prototypes/09_strategy/tests/editor_cutscene_waveform.gd
```
