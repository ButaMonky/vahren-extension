# 戦略地図の作者画面だけで、空の作品に「返し潮の灯台」の地理を作る。
extends "res://tests/editor_blank_project_campaign.gd"

const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const REFERENCE := "res://data/strategy/returning_tide_campaign.json"
const PLACES := {"town": "町", "village": "村", "fort": "砦", "castle": "城"}
const CONNECTIONS := {"roads": "道を引く", "closed_roads": "開通待ち", "retreat_routes": "退却路を引く"}

var _reference: Dictionary
var _made_bases := {}
var _made_factions := {}


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_reference = Loader.load_json(REFERENCE)
	_folder = ProjectSettings.globalize_path("user://tide-geography-%d" % Time.get_ticks_usec())
	var source := _folder.path_join("source")
	var out := _folder.path_join("out")
	DirAccess.make_dir_recursive_absolute(source)
	DirAccess.make_dir_recursive_absolute(out)
	var image_source := ProjectSettings.globalize_path("res://data/".path_join(_reference.map_image))
	var image_copy := source.path_join("chart.png")
	_check(DirAccess.copy_absolute(image_source, image_copy) == OK, "見本の背景を外部素材として用意する")
	var game := await _title()
	if _check(_press(game.dialog, "戦略地図を作る"), "タイトルから制作用の地図を開く"):
		var editor = game.get_child(game.get_child_count() - 1)
		if _check(_start_strategy_test_work(editor) and editor.doc.data.bases.is_empty()
				and editor.doc.data.factions.is_empty(), "拠点も勢力も空の作品から始める"):
			await _author(editor, image_copy, out)
	_remove_tree(_folder)
	print("返し潮の灯台の地図を制作　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 参照作品は見本として読む。データへの書き込みは制作画面に任せる。
func _author(editor, image_copy: String, out: String) -> void:
	_menu_item(editor, "ファイル", "作品の設定…")
	var settings := _last_dialog(editor)
	_set_text(settings.find_child("StrategyProjectName", true, false), _reference.name)
	_close_window(settings)
	await process_frame
	if not _check(_menu_item(editor, "ツール", "背景画像…"), "ツールのメニューから背景を選ぶ"):
		return
	_last_file(editor).file_selected.emit(image_copy)
	await process_frame
	var correct_image: bool = editor.map_canvas.background != null \
		and editor.map_canvas.background.get_size() == Vector2(1920, 1080)
	if not _check(correct_image and _create_factions(editor), "見本と同じ幅の背景と四勢力を設定する"):
		return
	await process_frame
	for entry: Dictionary in _reference.bases:
		await _place(editor, entry)
	if not _check(_made_bases.size() == _reference.bases.size(), "X=1600の東の拠点を含む10拠点を作る"):
		return
	_check_east_drag(editor)
	for category: String in CONNECTIONS:
		for pair: Array in _reference[category]:
			_press(editor, "選ぶ・動かす")
			_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(25, 35)))
			_press(editor, CONNECTIONS[category])
			for original_id: String in pair:
				var entry: Dictionary = editor.doc.get_base(_made_bases[original_id])
				_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(entry.x, entry.y)))
	_set_capitals(editor)
	await process_frame
	_assert_geography(editor.doc.data, "作成後")
	if not await _author_additional_content(editor):
		return
	_assert_additional_content(editor.doc.data, "作成後")
	var capture := OS.get_environment("VAHREN_TIDE_GEOGRAPHY_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		_check(shot.get_size() == Vector2i(1920, 1080) and shot.save_png(capture) == OK, "1920×1080で地図を記録する")
	var work := _folder.path_join("source/author.json")
	if not _check(_press(editor, "名前を付けて保存…"), "作者用の保存窓を開く"):
		return
	_last_file(editor).file_selected.emit(work)
	await process_frame
	if not _check(_start_strategy_test_work(editor) and _press(editor, "開く…"), "空に戻し、先ほどの作品を開き直す"):
		return
	_last_file(editor).file_selected.emit(work)
	await process_frame
	_assert_geography(editor.doc.data, "開き直し後")
	_assert_additional_content(editor.doc.data, "開き直し後")
	if not _check(_press(editor, "作品を書き出す…"), "同梱の作品を書き出す"):
		return
	_last_file(editor).dir_selected.emit(out)
	await process_frame
	var packages := DirAccess.get_directories_at(out)
	if not _check(packages.size() == 1, "作品のフォルダーを生成する"):
		return
	var received := _folder.path_join("受取")
	if not _check(DirAccess.rename_absolute(out.path_join(packages[0]), received) == OK
			and DirAccess.rename_absolute(image_copy, image_copy + ".退避") == OK, "作品を移し、元の背景画像を元の場所から読めなくする"):
		return
	var exported_path := received.path_join(SCENARIO_FILE)
	var exported: Dictionary = Loader.load_json(exported_path)
	_assert_geography(exported, "別フォルダーの作品")
	_assert_additional_content(exported, "別フォルダーの作品")
	var core = Strategy.make_core(exported)
	core.new_game(760)
	for faction_id: String in _made_factions:
		var expected := 0
		for entry: Dictionary in _reference.bases:
			if entry.owner == faction_id:
				expected += int(entry.income)
		_check(core.income_of(_made_factions[faction_id]) == expected, faction_id + " の月収を通常プレイの計算で確認する")
	var background: String = exported.map_image
	_check(background.begins_with("./assets/") and FileAccess.get_sha256(received.path_join(background.trim_prefix("./")))
		== FileAccess.get_sha256(image_copy + ".退避"), "移した作品に同一の背景PNGを同梱する")
	for entry: Dictionary in _reference.bases:
		var base := _entry(exported.bases, _made_bases[entry.id])
		var path: String = base.maps.default
		var resolved := received.path_join(path.trim_prefix("./")) if path.begins_with("./assets/") else Loader.battle_map_path(path)
		_check(FileAccess.file_exists(resolved) and FileAccess.get_sha256(resolved)
			== FileAccess.get_sha256(Loader.battle_map_path(entry.maps.default)), entry.name + " の戦場参照を移動後も読める")
	await _verify_exported_play(exported_path)


# 地図だけの点検と、同じ地図から人材や章を制作する点検で操作を共有する。
func _author_additional_content(_editor: Node) -> bool:
	return true


func _assert_additional_content(_data: Dictionary, _stage: String) -> void:
	pass


func _verify_exported_play(_path: String) -> void:
	pass


func _create_factions(editor: Node) -> bool:
	if not _press(editor, "勢力…"):
		return false
	var window := _last_dialog(editor)
	for entry: Dictionary in _reference.factions:
		_press(window, "勢力を足す")
		_set_text(window.find_child("StrategyFactionName", true, false), entry.name)
		window.find_child("StrategyFactionMoney", true, false).value = entry.money
		window.find_child("StrategyFactionInitiative", true, false).value = entry.initiative
		window.find_child("StrategyFactionNeutral", true, false).button_pressed = entry.get("neutral", false)
		var color: ColorPickerButton = window.find_children("*", "ColorPickerButton", true, false)[0]
		color.color = Color(entry.color)
		color.color_changed.emit(color.color)
		_made_factions[entry.id] = editor.doc.data.factions.back().id
	_close_window(window)
	return _made_factions.size() == _reference.factions.size()


func _place(editor, entry: Dictionary) -> void:
	_press(editor, "拠点を足す")
	var size_before: int = editor.doc.data.bases.size()
	_click(editor.map_canvas, editor.map_canvas.map_to_local(Vector2(entry.x, entry.y)))
	if not _check(editor.doc.data.bases.size() == size_before + 1, entry.name + " を背景の上で配置する"):
		return
	_made_bases[entry.id] = editor.selected
	_edit_line(editor._inspector, "名前", entry.name)
	_pick_text(editor.find_child("StrategyBaseOwner", true, false), _entry(_reference.factions, entry.owner).name)
	_pick_text(_field(editor._inspector, "形"), PLACES[entry.kind])
	var income := editor.find_child("StrategyBaseIncome", true, false) as SpinBox
	if _check(income != null, entry.name + " の収入入力欄を開く"):
		income.value = entry.income
	var time := editor.find_child("StrategyBattleTimeLimit", true, false) as SpinBox
	time.value = entry.get("battle_time_limit_sec", 0)
	if entry.get("hidden_until_revealed", false):
		var hidden := editor.find_child("StrategyHiddenFortress", true, false) as CheckBox
		hidden.button_pressed = true
	if not _press(editor, "ゲーム用の地図を選ぶ…"):
		_check(false, entry.name + " の戦場を選ぶ窓")
		return
	_last_file(editor).file_selected.emit(ProjectSettings.globalize_path(Loader.battle_map_path(entry.maps.default)))
	await process_frame


# 背景の東側で実際にドラッグし、見本の座標へ戻す。
func _check_east_drag(editor) -> void:
	_press(editor, "選ぶ・動かす")
	var entry: Dictionary = editor.doc.get_base(_made_bases.east_lodge)
	var point := Vector2(entry.x, entry.y)
	var east := point + Vector2(80, 0)
	_drag_base(editor.map_canvas, point, east)
	_check(absf(float(entry.x) - east.x) < 1.0, "幅1500を超える位置まで拠点をドラッグできる")
	_drag_base(editor.map_canvas, Vector2(entry.x, entry.y), point)


func _drag_base(canvas: Control, start: Vector2, end: Vector2) -> void:
	var transform := canvas.get_global_transform_with_canvas()
	var from: Vector2 = transform * canvas.map_to_local(start)
	var to: Vector2 = transform * canvas.map_to_local(end)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = from
	press.global_position = from
	root.push_input(press, true)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = to
	move.global_position = to
	move.relative = to - from
	root.push_input(move, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = to
	release.global_position = to
	root.push_input(release, true)


func _set_capitals(editor: Node) -> void:
	_press(editor, "勢力…")
	var window := _last_dialog(editor)
	for entry: Dictionary in _reference.factions:
		_pick_listed(window.find_child("StrategyFactionList", true, false), entry.name)
		_pick_id(window.find_child("StrategyFactionCapital", true, false), _made_bases[entry.capital])
	_close_window(window)


# 作者画面が作るIDへ置き換え、拠点・勢力と道路の意味が一致することを確かめる。
func _assert_geography(data: Dictionary, stage: String) -> void:
	var same_income: bool = data.bases.size() == _reference.bases.size()
	var same_locations := same_income
	var same_time := same_income
	for entry: Dictionary in _reference.bases:
		var actual := _entry(data.bases, _made_bases[entry.id])
		same_income = same_income and int(actual.get("income", -1)) == int(entry.income)
		same_time = same_time and int(actual.get("battle_time_limit_sec", 300)) == int(entry.get("battle_time_limit_sec", 300))
		same_locations = same_locations and actual.name == entry.name and actual.kind == entry.kind \
			and actual.region == entry.region and actual.owner == _made_factions[entry.owner] \
			and Vector2(actual.x, actual.y).distance_to(Vector2(entry.x, entry.y)) < 1.0 \
			and actual.get("hidden_until_revealed", false) == entry.get("hidden_until_revealed", false)
	_check(same_income, stage + "：10拠点の月収が一致する")
	_check(same_time, stage + "：野戦の制限180秒を含めた戦闘時間が一致する")
	_check(same_locations, stage + "：拠点名・座標・種類・持ち主と城の初期非公開が一致する")
	for category: String in CONNECTIONS:
		var paths: Array = data.get(category, [])
		var same: bool = paths.size() == _reference[category].size()
		for pair: Array in _reference[category]:
			var a: String = _made_bases[pair[0]]
			var b: String = _made_bases[pair[1]]
			same = same and ([a, b] in paths or (category != "retreat_routes" and [b, a] in paths))
		_check(same, stage + "：" + String(CONNECTIONS[category]) + " の接続と本数が一致する")
	var same_factions: bool = data.factions.size() == _reference.factions.size()
	for entry: Dictionary in _reference.factions:
		var actual := _entry(data.factions, _made_factions[entry.id])
		same_factions = same_factions and actual.name == entry.name and actual.color.to_lower() == entry.color.to_lower() \
			and int(actual.money) == int(entry.money) and int(actual.initiative) == int(entry.initiative) \
			and actual.capital == _made_bases[entry.capital] \
			and actual.get("neutral", false) == entry.get("neutral", false)
	_check(same_factions, stage + "：四勢力の資金・行動順・色・本拠地が一致する")


func _entry(rows: Array, id: String) -> Dictionary:
	for row: Dictionary in rows:
		if row.id == id:
			return row
	return {}
