# ISSUE-2348：透過WebMの元時刻と画素を読む独立Reader

- 承認：作者 2026-12-17 11:00:01 JST。担当 Dot 1番、担当管理 #228 comment 7792314335。
- 起点：`631fe903445fa6d549cc7ec19a697e3b56c10ed3`、枝 `dot/2348-alpha-webm-reader`。前提 #2351 / #2354。
- 旧仕様を変更しない。新規仕様1枚のみが作者の個別例外。範囲検査器は変更せず、正確なパスの個別例外を独立照合する。

```scope
allow: docs/codex/tasks/ISSUE-2348-alpha-webm-reader.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_frame_reader.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_video_nut_packet.gd
allow: prototypes/09_strategy/tests/editor_issue_2348_alpha_webm_reader.gd
allow: docs/codex/reports/2026-12-17_ISSUE-2348-alpha-webm-reader.md
```

## 要件

1. Windowsの既設FFmpegとGodot 4.7.2を使う独立部品。旧MP4/H.264 I420の入口・4枠・旧仕様・旧試験を変更しない。新入口は正規ローカルWebMの最初の非表紙VP9、8bit実YUVA420p、固定偶数の実寸最大1920×1080、入力1GiB以下。既存パス・所有子の防護を共有。スケール・RGB化・別FFmpeg/製品ffprobe・素材の副生成・依存導入なし。
2. 入力側 `-c:v libvpx-vp9`、出力側は非表紙先頭映像、`-noautoscale -pix_fmt +yuva420p -copyts -enc_time_base demux -fps_mode passthrough` などの実測済み固定引数で、標準v3単一rawvideo NUTをstdoutから読む。真の実α全255を受理し、タグだけの不透明は補完せず0コマ・一般化エラー。有効先頭ヘッダー1本と同期点でよく、互換の反復にも対応。未知構造、寸法、境界、時刻、規格にあるヘッダーCRCを照合し、部分パケットを渡さない。
3. コマごとに同一packetの整数PTS、有理time base、画素、世代。呼出側が確認した整数usのコンテナ起点F、映像起点V0、局所目標T/前読みPを受け、入力相対 `V0+P-F`。出力だけでは正当VFRと復号中の欠落入力を区別できない。
4. 既存の子・読み取り上限・単一キューを使用。透過は組立を含め論理画素最大2枠（FHD 10,368,000 B）。生stderrや素材パスは公開しない。取消時は旧世代を破棄し、stdout閉鎖後、所有者のAPIで実終了を確認した場合だけ新規αセッション。未確認は再起動せず理由を返す。正常EOF・部分・失敗・取消を区別。
5. 共有Canvas/Sample/Editor/ObjectGuide/素材取込・短尺PNG/GIF・音声処理・GPU・保存・ゲーム本編・配布・動画出力は変更しない。独立Readerが合格しても、効果付きゲームの1080p/30fps・実音同期・配布合格にはならない。

## 受入

1. 新専用試験で既存Readerの追加入口不在をREDにしてから、限定差分を実装。check-only、Windows 4.7.2、headless実Dummy、隔離user://、既設FFmpegと自作素材。旧回帰を既存ファイルのまま別実行。
2. 製品入口A音声先行6コマ（元整数PTS、実α）、B全255実α3コマ、C偽タグ0コマ・非正常。Aで327msを284/359msが挟む。純ヘッダーでCRC、反復、断片、部分0。実子で満杯2枠、正の退出証拠・旧世代0、再開。元SHA不変、連番/中間0。旧I420と短尺既存入口を回帰。未確認・環境不成立は合格に数えない。
3. 変更パス・独立査読・CIを確認。別枝で提出し、本線とゲーム本編を変更しない。
