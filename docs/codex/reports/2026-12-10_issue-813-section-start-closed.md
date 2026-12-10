# #813 断面の窓がいつも出ていて地図が狭い → 閉じて始める

## 決めたこと（おすすめで進めた）
- 高さモードの断面の窓（下の約300px）は **閉じた状態で始める**。ウィンドウ→断面の窓で開く。
- 一度開いたら、道具を替えても開いたまま（もう一度選ぶと閉じる）。
- **初めて開いたときは、筆で触っていた行（横の列）を見せる**。二回目からは作者が決めた位置のまま。

選ばなかった案：窓を開いたまま筆の行を常に追いかける案は、断面で作業している最中に位置が勝手に動いてしまうので、「初めて開いたときだけ合わせる」にした。

## 変えたファイル
- `scripts/editor/editor_main.gd`：`section_open`（開いているかの記憶）
- `scripts/editor/height_commands.gd`：開け閉めと、初回の位置合わせ
- `scripts/editor/section_view.gd`：`opened_once`
- 試験：新しい `tests/editor_section_start_closed.gd`。断面の窓を使う既存の試験 12 本は、最初に `section_open = true` で開いてから試すように1行足した（editor_modes は「閉じて始まる→開くと出る」に書き換え）。

## 試験
editor_section_start_closed 6/0、editor_section 78/0、editor_section_line 187/0、editor_section_link 53/0、editor_section_prop 81/0、editor_section_scale 107/0、editor_section_cursors 16/0、editor_map_tabs 86/0、editor_modes 172/0、editor_shape_tool 79/0、editor_height_ui 904/0 ほか。
editor_selection_core・editor_zoom_out・editor_path_height_tool に残る失敗は #809（筆の一筆の量）で起きたもので、別の PR で直す。
