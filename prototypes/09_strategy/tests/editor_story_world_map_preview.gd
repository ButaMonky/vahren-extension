# 章のLuaを地図から書き、変更前後と元の作品を確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/scenario_event_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")
const SAMPLE := "res://data/strategy/returning_tide_campaign.json"
const ROUTES := {
	"開通": "open_road('west_reed', 'west_slip')",
	"改名": "redevelop_town('west_quay', '返し潮の船渠', 'city')",
	"移管": "transfer_base('signal_post', 'shore_watch', 'sill_order')",
	"公開": "reveal_fortress('tide_keep', 'west_slip')",
}
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	var saved := FileAccess.get_file_as_bytes(bridge.save_path(0))
	for label: String in ROUTES:
		await _compare(label, ROUTES[label])
	await _pick_ids()
	await _invalid()
	_check(FileAccess.get_file_as_bytes(bridge.save_path(0)) == saved, "通常のセーブに書き込まない")
	print("戦略の地図の前後比較　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _compare(label: String, lua: String) -> void:
	var editor: Control = await _open_editor(lua)
	var original: Dictionary = editor.scenario.duplicate(true)
	var pick := editor.find_child("ScenarioWorldPick", true, false) as Button
	_check(pick != null, label + "：Lua入力のそばから地図を開ける")
	var play := editor.find_child("ScenarioWorldTry", true, false) as Button
	if not _check(play != null, label + "：変更の下見を開始できる"):
		editor.free()
		return
	play.pressed.emit()
	await process_frame
	var view: Control = editor._preview
	if not _check(view != null and view.flow.problem.is_empty() and view.flow.current_id == "note",
			label + "：実際のLuaの処理で次の場面へ進む"):
		editor.free()
		return
	var compare := view.find_child("ScenarioWorldMapCompare", true, false) as Button
	if not _check(compare != null, label + "：地図で前後を開ける"):
		editor.free()
		return
	compare.pressed.emit()
	await process_frame
	var window := view.find_child("ScenarioWorldCompareWindow", true, false) as Window
	var map := window.find_child("ScenarioWorldCompareMap", true, false) if window != null else null
	_check(map != null and map.find_child("WorldMapBefore", true, false) != null
		and map.find_child("WorldMapAfter", true, false) != null and window.size.y < 730 and map.size.y <= window.size.y,
		label + "：同じ画面に地図が二つ出る（窓 %s）" % (window.size if window != null else Vector2i.ZERO))
	var change: Dictionary = compare.get_meta("change")
	var before: Dictionary = change.before
	var after: Dictionary = change.after
	match label:
		"開通":
			_check(not _road(before, "west_reed", "west_slip") and _road(after, "west_reed", "west_slip"),
				"開通：前は通れず、後には道がある")
		"改名":
			_check(_base(before, "west_quay").name != "返し潮の船渠"
				and _base(after, "west_quay").name == "返し潮の船渠"
				and _base(after, "west_quay").kind == "city", "改名：名前と外観が変わる")
		"移管":
			_check(_base(before, "signal_post").owner == "shore_watch" and _base(after, "signal_post").owner == "sill_order",
				"移管：新しい勢力の色の対象になる")
		"公開":
			_check(not _base(before, "tide_keep").visible and _base(after, "tide_keep").visible
				and _road(after, "tide_keep", "west_slip")
				and after.directed_roads.has(["west_slip", "tide_keep"]), "公開：城と片方向の進軍路が出る")
			var png := OS.get_environment("VAHREN_WORLD_PREVIEW_SCREENSHOT")
			if not png.is_empty() and window != null and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				window.get_texture().get_image().save_png(png)
			if map != null:
				var reference := _base(after, "west_slip")
				_check_shared_zoom(map, Vector2(reference.x, reference.y))
	if window != null:
		window.close_requested.emit()
		await process_frame
		_check(view.flow.current_id == "note", label + "：地図を閉じると同じ場面へ戻る")
		view._advance()
		_check(view.flow.current_id == "end", label + "：下見を続けて結末に着く")
	_check(editor.scenario == original, label + "：元の作品を変えない")
	editor.free()


# 左だけをズームしても、同じ地図座標が右でも対応する。
func _check_shared_zoom(map: Control, fortress: Vector2) -> void:
	var left: Control = map.find_child("WorldMapBefore", true, false)
	var right: Control = map.find_child("WorldMapAfter", true, false)
	var old: Vector2 = left.map_to_local(fortress)
	var zoom := InputEventMouseButton.new()
	zoom.position = left.size * 0.5
	zoom.button_index = MOUSE_BUTTON_WHEEL_UP
	zoom.pressed = true
	left._gui_input(zoom)
	var at: Vector2 = left.map_to_local(fortress)
	var peer: Vector2 = right.map_to_local(fortress)
	_check(at.distance_to(old) > 2.0 and at.distance_to(peer) <= 2.0, "拡大と位置は左右で同期する %s => %s / %s（%s）" % [old, at, peer, map._zoom])


# Luaに貼る文字列は、地図上のクリック位置から決まる。
func _pick_ids() -> void:
	var editor: Control = await _open_editor(ROUTES["公開"])
	var button := editor.find_child("ScenarioWorldPick", true, false) as Button
	var code := editor.find_child("ScenarioEffectLua", true, false) as CodeEdit
	code.text = ""
	var before: Dictionary = editor._world_map_snapshot(null, true)
	button.pressed.emit()
	await process_frame
	var window := editor.find_child("ScenarioWorldPickerWindow", true, false) as Window
	var map := window.find_child("WorldMapPicker", true, false) as Control
	var field := window.find_child("ScenarioWorldReference", true, false) as LineEdit
	var fortress := _base(before, "tide_keep")
	var screenshot := OS.get_environment("VAHREN_WORLD_PICKER_SCREENSHOT")
	_click_map(map, Vector2(fortress.x, fortress.y))
	_check(field.text == '"tide_keep"', "未公開の城をクリックしてIDを取得する")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		window.get_texture().get_image().save_png(screenshot)
	window.find_child("ScenarioWorldInsert", true, false).pressed.emit()
	await process_frame
	_check(code.text == '"tide_keep"', "選んだIDをLuaのカーソルに差し込む")
	button.pressed.emit()
	await process_frame
	window = editor.find_child("ScenarioWorldPickerWindow", true, false) as Window
	map = window.find_child("WorldMapPicker", true, false) as Control
	field = window.find_child("ScenarioWorldReference", true, false) as LineEdit
	var a := _base(before, "west_reed")
	var b := _base(before, "west_slip")
	_click_map(map, Vector2(a.x, a.y).lerp(Vector2(b.x, b.y), 0.5))
	_check(field.text in ['"west_reed", "west_slip"', '"west_slip", "west_reed"'],
		"開通前の道路をクリックして両端のIDを取得する")
	editor.free()


func _click_map(map: Control, world: Vector2) -> void:
	var click := InputEventMouseButton.new()
	click.position = map.map_to_local(world)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	map._gui_input(click)


func _invalid() -> void:
	var editor: Control = await _open_editor("open_road('misplaced-id', 'west_slip')")
	var play := editor.find_child("ScenarioWorldTry", true, false) as Button
	if play != null:
		play.pressed.emit()
		var view: Control = editor._preview
		_check(view != null and view.flow.problem.contains("misplaced-id")
			and view.find_child("ScenarioWorldMapCompare", true, false) == null, "不正なIDと理由を表示する")
	editor.free()


func _open_editor(lua: String) -> Control:
	var editor := Editor.new()
	editor.scenario = Loader.load_json(SAMPLE)
	var chapter: Dictionary = editor.scenario.events[0]
	chapter.start = "effect"
	chapter.nodes = [
		{"id": "effect", "kind": "lua_effect", "lua": lua, "next": "note"},
		{"id": "note", "kind": "dialogue", "speaker": "", "text": "地図を確認する", "next": "end"},
		{"id": "end", "kind": "end", "text": "終わり"},
	]
	root.add_child(editor)
	await process_frame
	return editor


func _base(snapshot: Dictionary, id: String) -> Dictionary:
	for item: Dictionary in snapshot.bases:
		if item.id == id:
			return item
	return {}


func _road(snapshot: Dictionary, a: String, b: String) -> bool:
	return snapshot.roads.has([a, b]) or snapshot.roads.has([b, a])


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
