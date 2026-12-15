# #1645 空白の右クリックで動画ファイルを追加

2026-12-15 Codex、wave1226。C:/Users/Saito/.codex/worktrees/wave1226/vahren-extension、prototypes-02-09 起点 ce4f2db1、codex/1645-video-object。docs/codex/tasks/ISSUE-1645-video-object.md は46ed74ed。実装・試験は本報告と同じコミット。PR番号は提出後 #228 に記録。

## 第1段階の結果

実機メニュー調査.csv「レイヤー空白」では動画ファイルは有効。隔離したAviUtl2 2.1.21aでポップアップ呼び出し時に例外終了したため、試験プロジェクトに種類だけを指定し読み直し、ファイル空、再生位置0、速度100、ループ再生と音声付きはオフを確認（帯追加348）。実機で追加直後に窓が開くかは未確認。開発版は既存の空白メニューと同じ3秒を上限に帯を置き、右欄でファイルを指定する。指定前は描画しない。

![開発版の設定欄と追加した帯](images/issue-1645-video-object.png)

- cutscene_blank_menu.gd、cutscene_editor.gd から既存のコマ送り帯に接続。cutscene_video_object.gd の initialize で中央等倍に設定、build で右欄を構築、apply で既存の非同期取り込み結果を同じ帯に反映。別の場面に移った場合は従来の破棄経路を使用。
- cutscene_sample.gd、cutscene_canvas.gd で位置（秒）、速度（1〜400%）、繰り返し、音声を連動。帯の尺は維持し、映像末尾は最終コマを保持。音声の速度変更はピッチも変わる。既存ドロップの映像・音声分離は維持。
- 既存のFFmpeg展開方式。直接再生、可変フレームレート補正、YUV、複数ストリーム選択、配布時の付属音声参照、長時間連続同期は今回未確認・未対応。作者手操作、実機との画素単位の比較も未実施。図形は別作業。

## 検証

Godot 4.7.2、隔離デスクトップ・gl_compatibility・Dummy。res://tests/ 以下を --script で実行。独立レビュー後、音声付きMP4とGIFの先頭・最終コマ番号の検査を追加。再レビューで要修正なし。

- editor_issue_1645_video_object.gd 58成功。1920×1080と1366×768で右クリック、子メニューを右キー・Enter、設定、取消・再実行。ファイル選択窓の表示後にfile_selectedを送信。両解像度でGIF、1920では音声付きMP4へ差し替え、赤いコマ・音声プレーヤー・速度・ループを照合。音は出していない。初回の組み込みクラス名衝突、追加試験の型推論エラーは修正済み。
- editor_issue_1645_add_current 22成功。editor_cutscene_media_drop は隔離窓でドロップ後0本のまま1失敗。非アクティブ窓でのマウス位置依存を避け、試験内の専用経路 --headless --audio-driver Dummy、VAHREN_REQUIRE_MEDIA_IMPORT=1 で全76成功。隔離窓のドロップ失敗の原因は未確定。
