extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var data: Dictionary = ed.BattleMap.blank_dict(40, 30)
	data.deploy = [
		{"team": -1, "role": "attack", "dir": "west", "name": "攻め側", "rect": [[2, 10], [5, 16]]},
		{"team": -1, "role": "defend", "dir": "any", "name": "守り側", "rect": [[15, 10], [19, 16]]},
	]
	ed.replace_map(data, false)
	var source: int = ed.doc_i
	var work_path := temp_dir.path_join("warnings.work.json")
	var map = ed.map
	map.void_cells.resize(map.width * map.height)
	for y in range(18, 26):
		for x in range(26, 36):
			if x == 26 or x == 35 or y == 18 or y == 25:
				map.void_cells[y * map.width + x] = 1
	var other: int = ed.new_tab(20, 16)
	ed.switch_tab(source)
	check("座標がある注意を出す作業地図を保存できる", ed._save(work_path))
	var panel = ed._ui.get_node_or_null("MapCheckProblems")
	var has_warning: bool = panel != null and panel.visible and not panel.results.is_empty() 		and not panel.results[0].cells.is_empty()
	check("保存した地図の問題が一覧に出る", has_warning)
	if not has_warning:
		await finish("保存時の問題一覧と地図タブ")
		return
	var stale: Dictionary = panel.results[0]
	ed.switch_tab(other)
	check("別の地図へ切り替えると前の注意を隠して消す", not panel.visible and panel.results.is_empty())
	ed.look_at_cell(Vector2(2, 2))
	var before: Vector2 = ed.camera.position
	panel.focus(stale)
	check("前の地図の注意では別の地図を動かさない", ed.camera.position == before)
	ed.switch_tab(source)
	check("元のタブへ戻るだけでは前の注意を表示しない", not panel.visible)
	check("元の地図を保存し直すと注意が開く", ed._save(work_path) and panel.visible)
	check("別のタブを閉じても表示中の地図の注意は残る", ed.close_tab(other, true) and panel.visible)
	while ed.docs.size() > 1:
		ed.close_tab(1 if ed.doc_i == 0 else 0, true)
	check("最後の地図を閉じると問題一覧も消す", ed.close_tab(ed.doc_i, true) 		and ed.docs.is_empty() and not panel.visible and panel.results.is_empty())
	check("同じ作業ファイルを開き直しても古い注意を表示しない", ed.open_tab(work_path) >= 0 and not panel.visible)
	await finish("保存時の問題一覧と地図タブ")
