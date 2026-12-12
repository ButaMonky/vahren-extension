# 作業報告　#1480 演出へのGIF・動画ドロップ

- 担当 Codex。起点 `c9096e74`、枝 `codex/1480-cutscene-media-drop`、仕様 `docs/codex/tasks/ISSUE-1480-cutscene-media-drop.md`。
- 作業場所 `C:/Users/Saito/.codex/worktrees/cutscene-media-drop/vahren-extension`。[担当記録 #1480](https://github.com/ButaMonky/vahren-extension/issues/1480#issuecomment-7645807141)・[#228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7645806875)。

## 操作と結果

- 編集面の既存ドロップ入口でGIF・動画とPNGを混ぜられる。アニメーションの透過、各コマの長さを既存コマ送り帯に保持。音声は元の時間差を補ったステレオ48 kHz WAVの帯を同じ開始位置へ置く。場面より長ければ場面を伸ばし、PNGの従来の長さは保つ。
- 変換は別スレッド。採用前に素材と配置を確認し、一度のUndo／Redoで全体を扱う。アクティブな場面を切り替えたり、壊れたファイルを混ぜたりした場合は変換素材を回収する。
- 取り込みには作者環境のFFmpeg／ffprobeを使う。素材を展開して同梱するため、移設先での再生は既存のPNG・WAV読み込みを使用。拡張子、形式、ローカルファイルのプロトコルを制限。上限は30秒、幅・高さ1920、900コマ、入力64 MiB、展開後256 MiB。実際の上限は条件のうち最初に届く値で決まる。

## 確認

Windows Godot 4.7.2、ヘッドレス・Dummy、隔離プロフィール。FFmpeg N-125875。

| 試験 | 合格 | 失敗 |
| --- | ---: | ---: |
| editor_cutscene_media_drop | 21 | 0 |
| editor_cutscene_image_drop | 19 | 0 |
| editor_cutscene_frame_clip | 33 | 0 |

新しい試験は窓のドロップ信号、透過と100／300 msのGIF、音声付きMP4の取り込み、PCMの音声遅延、前後シーク、UndoとRedo、壊れた混在素材の一括拒否、場面切り替え、元GIF／MP4と制作側キャッシュを外した配布先での章再生を照合。全試験で標準エラーなし。

別の変換単体試験で、VP9透過WebMとMOV・MKV・OGVを確認。破損、31秒の入力、1プロセス30秒とログ2 MiBの上限、絵文字を含むパス、音声が遅れて始まる場合も確認した。場面終了時のキャンセルを実行中のプロセスへ届け、途中ファイルを回収する。処理中のPIDがキャンセルで終了することを単体試験で確認した。

## 残り

物理マウスと実際の音声機器での操作は未確認。長尺または高解像度の動画向けには、素材を圧縮したままシーク・再生する経路が必要。
