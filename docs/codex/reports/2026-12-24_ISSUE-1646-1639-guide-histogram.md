# #1646 案内の文と #1639 ヒストグラムの残り

## 直したこと
- #1646：「Altキー+左クリックで右クリック操作」がオンの間は、本体・頂点・空き場所の案内でも Alt の操作を出さず、使える条件を示す（回転輪と同じ方法）。
- #1639：無効のマスクを同じファイルで選び直した後、取り消し・やり直しで有効になるとヒストグラムが古いままだったのを直した。同じIDの帯へ結び直すので、取り消し後に手でオンにした場合も追従する。保存形式・履歴の中身は変えていない。

## 試験（Linux / Godot 4.7.2 / xvfb）
- 新規 `editor_issue_1639_histogram_mask_history`：修正前は3経路が失敗（29成功・3失敗）、修正後 32成功・0失敗。
- 新規 `editor_issue_1646_guide_alt_hint`：4成功・0失敗。
- `editor_issue_1646_preview_context`：331成功・0失敗（Alt設定オン時の期待する案内を更新）。
- `author_1639_histogram_shared_mask_reenabled` 10/0、`reloaded_mask_png` 54/0、`monitor_panels` 412/0。`reloaded_png`、`author_overlap_pick_hint` は終了コード0。
- `editor_cutscene_object_guide`：30成功・1失敗（「Ctrlで選んだ別の立ち絵も同じ距離を一度の操作で動く」）。変更前のコードでも同じ失敗。

## 未確認
- Windows の実画面、`tools/run_tests.ps1` は未実施。
