# ISSUE-1513 演出の音声取り込み形式を増やす

担当 Codex。起点 `ade12e74`、枝 `codex/1513-cutscene-audio-formats`。親 #1160、関連 #1480・#228。

- WAV・Ogg Vorbis・MP3 は従来の直接読込を保つ。追加形式は FFmpeg で持ち運べるPCM WAVに変換する。
- 既存のタイムラインへのドロップと音声帯の素材選択から取り込む。動画と画像が混じるドロップ、取り消し、場面を閉じた場合の回収と、移設先の通常再生を維持する。
- 変換は作者側のローカル素材に限る。出力・時間・入力サイズを制限し、長すぎる素材を黙って切らない。追加形式の代表を実際に変換して確認する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_media_import.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/editor_cutscene_media_drop.gd
allow: docs/codex/reports/2026-12-12_ISSUE-1513-cutscene-audio-formats.md
```
