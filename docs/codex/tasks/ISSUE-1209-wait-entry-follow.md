# ISSUE-1209: プレビューがクリック待ちに入る瞬間の追従

- 起点: c6cb0f0d77acfc63c51ce0f17a37308b5486df7e（確認時の基準645f00646、最初の候補2fca0b959を含む）。
- 管理: #1209 comment-7882116388、#228 comment-7882117487 / comment-7882215419。
- 製品・試験: `prototypes/09_strategy/scripts/strategy/cutscene_editor.gd` のプレビュー `_process` と `prototypes/09_strategy/tests/check_issue_1209_wait_follow.gd` の2パス。管理はこの仕様と専用報告のみ。
- 追従ONで再生から待機に遷移した初回だけ既存の追従処理を呼ぶ。追従OFF、作者が手動横スクロールしたときの既存の追従オプトアウト、待機中の維持、再開は変更しない。
- 48/60fpsの通常プレビューとホイールをWindowsの独立実GPUで照合する。作品の時刻・待ち長・履歴、描画上の別機能、#2444の帯ドラッグ、通常プレイ、保存は対象外。