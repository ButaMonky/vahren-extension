# 報告書：#854 イベントに足した場面を流れに差し込む

- 担当：Claude
- 起点：62cef2ec1cc3e07d390f4b6cefd6eb66e8e22c5d（prototypes-02-09）
- 枝：claude/event-insert-scene

## したこと（scripts/strategy/scenario_event_editor.gd）
- 「場面を足す」で、選んでいる場面が行き先を1つだけ持つ種類（会話・演出・Lua変更）なら、**その次に差し込む**。前の場面の行き先を新しい場面へ、新しい場面の行き先を元の行き先へつなぐ（選択肢なら最初の選択肢、Lua条件なら両方、戦闘なら勝ち負けの行き先が元の行き先になる）。一覧でも前の場面のすぐ下に入る。
- 選んでいる場面が選択肢・Lua条件・戦闘・結末のときや、何も選んでいないときは、今まで通り末尾に足す。
- 場面の一覧で、最初の場面からたどれない場面に「⚠」と橙の文字、説明（遊んでも出てこない／前の場面の行き先にする）を付ける。行き先や場面名を変えるとその場で付け直す。
- 一覧の作り直しを `_fill_node_list()` に分けた。たどれる場面を数える `links_of()`・`reachable_ids()` を足した。

## 試験
- `tests/editor_event_insert_scene.gd`（新規）：成功 17、失敗 0。
- 関連：editor_chapter_objective 16/0、editor_event_preview_entry 22/0、editor_battle_scene_map_handoff 11/0、editor_scenario_lua_condition 13/0、check_chapter_end_links 14/0、editor_scenario_asset_repair 44/0。

## 残り
- 選択肢から「＋ 新しい場面をつなぐ」（#856）、流れ図での表示（#797 の追記）は別の Issue。
