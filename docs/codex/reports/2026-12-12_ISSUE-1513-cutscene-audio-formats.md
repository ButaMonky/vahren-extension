# #1513 演出エディターの音声取り込み形式を増やす

## 使えるようになったもの

- WAV・Ogg Vorbis・MP3は元ファイルを使用。音声ファイルも画像・動画と混ぜて既存のタイムラインに落とせる。
- 追加対応は FLAC、M4A/M4B、AAC、Opus（.opus、Ogg内のOpus）、OGA、AIFF/AIF/AIFC、WMA、CAF、AC-3/E-AC-3、AMR、AU、MKA、WavPack、Monkey's Audio。FFmpegで48 kHz／16 bitのステレオPCM WAVへ変換する。
- 音声帯の素材選択でも追加形式を使える。帯の範囲・設定は維持し、差し替えはひとつの履歴になる。章の下見と配布にはWAVを使うため、受け取り側のFFmpegは不要。
- ドロップと変換は入力1ファイル128 MiB、ドロップ1回の音声合計256 MiBまで。変換は1ファイル10分まで。対象の長さが上限を超える場合は切らずに拒否する。既存帯のWAV等の直接選択にはこれらの取り込み上限を足していない。

## 実装・確認

`cutscene_media_import.gd` の音声読込は既存のローカル、取消、時間、出力上限を共有する。`cutscene_editor.gd` は既存のドロップと音声帯のファイル選択を変換につなぐ。変換を始めた場面と帯が維持される場合だけ適用し、別操作の履歴には混ぜない。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 演出の素材ドロップ（音声形式、ファイル選択、配布移設と章再生を含む） | 75 | 0 |
| 既存画像のドロップ | 19 | 0 |
| コマ送り | 33 | 0 |
| 既存演出音の検査 | 26 | 0 |
| 変更範囲検査 | 4 | 0 |

Windows Godot 4.7.2、ヘッドレス・Dummy音声。代表形式の他に、WMA、CAF、AC-3、E-AC-3、AU、MKA、WavPack、M4B、OGA、Ogg内Opus、AMR-NBをデコーダー単体で確認。上限を超えるWAVと、長さ情報のない601秒の音声も拒否した。独立レビューの容量上限と履歴に関する指摘を解消した。

Monkey's AudioはFFmpegのデコーダー対応を確認した段階。実マウス、実機聴取、別PCは未確認。範囲は演出エディターの音声帯と素材ドロップ。

起点 `ade12e741d5c1c539a6e09e68cc694c46659428f`、枝 `codex/1513-cutscene-audio-formats`、場所 `C:/Users/Saito/.codex/worktrees/cutscene-media-drop/vahren-extension`、範囲登録 `6e864434`。
