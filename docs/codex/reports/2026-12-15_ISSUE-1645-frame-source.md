# #1645 フレームバッファと直前オブジェクトの帯

第1段階 #1563、2026-12-15。wave1226（.codex/worktrees/wave1226/vahren-extension）、prototypes-02-09 1f355e4a → codex/1645-frame-source。範囲 docs/codex/tasks/ISSUE-1645-frame-source.md c983219c。実装と報告は同一コミット、#228 に記録。

レイヤー編集の空白から add_track("frame_buffer") と add_track("previous_object") を呼び、選択した段と時刻に帯を追加。標準描画の下の設定は cutscene_frame_source.gd の build が担当。実機352（AviUtl2 2.1.21a）で設定を省略して保存したとき、アルファチャンネルを維持はオン、フレームバッファをクリアはオフ。直前オブジェクトには固有の保存項目がなく、標準描画だけを表示した。合成処理は後続。

![設定変更後の開発版](images/issue-1645-frame-source.png)

Windows隔離・無音、Godot 4.7.2。editor_issue_1645_frame_source は試験側の型推論エラーを修正後、1920×1080と1366×768で75成功。追加、選択、個別切替、再選択、取消・再実行と作品検査。関連のモデル49、図形65、動画58成功。独立レビューで取り込みを妨げる指摘なし。やり直し後はデータを検査し、右欄の再表示までは未検査。実機と同条件での画像比較、作者の手操作は未確認。
