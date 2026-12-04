# 戦略地図上の拠点比較と、通常の地図操作が並行して使えることを確かめる。
extends SceneTree

const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const PINNED := ["b01", "b02", "b04", "b05"]

var _passed := 0
var _failed := 0


# オートロードがそろってから戦略シーンを開く。
func _initialize() -> void:
	call_deferred("_run")


# 固定と削除、地図操作、編成の更新、表示の受け渡しを順に確認する。
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var dims := args[0].split("x")
		root.size = Vector2i(int(dims[0]), int(dims[1]))
	var bridge := root.get_node("Bridge")
	bridge.settings["auto_battle_default"] = false
	var core = StrategyData.make_core()
	core.new_game(42)
	core.turn_index = core.turn_order.find(core.player_faction())
	bridge.core = core
	var ui: Control = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var pin := ui.find_child("CompareBaseToggle", true, false) as Button
	var dock := ui.find_child("CompareBasesDock", true, false) as PanelContainer
	if _check(pin != null and dock != null and not dock.visible, "比較が必要なときだけ使える") == false:
		_finish(ui)
		return
	var before: String = core.state_hash()
	var grid := dock.find_child("CompareBasesGrid", true, false) as GridContainer
	for bid: String in PINNED:
		_click_map(ui, bid)
		_check(ui.selected_base == bid and not pin.disabled, "%s は地図から選んで比較に追加できる" % bid)
		pin.pressed.emit()
		await process_frame
		if bid == PINNED[1]:
			_check(grid.get_child_count() == 2 and dock.visible, "2拠点の比較を表示できる")
	_check(grid.get_child_count() == 4 and dock.visible and core.state_hash() == before, "異なる4拠点を固定し、戦略データはそのまま")
	dock.add_base("b01")
	_check(grid.get_child_count() == 4, "同じ拠点を重複登録しない")
	_click_map(ui, "b15")
	_check(pin.disabled and grid.get_child_count() == 4, "5拠点目は比較に追加できない")
	var first := grid.get_node("CompareBase_b01") as PanelContainer
	var second := grid.get_node("CompareBase_b02") as PanelContainer
	var first_scroll := first.find_child("CompareBaseUnits", true, false) as ScrollContainer
	var second_scroll := second.find_child("CompareBaseUnits", true, false) as ScrollContainer
	_check(first.find_children("FormationStrip*", "Control", true, false).size() == 2, "最初の拠点の部隊を一人ずつ描く")
	await process_frame
	_mouse_button_at(first_scroll.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN, true)
	await process_frame
	_check(first_scroll.scroll_vertical > 0 and second_scroll.scroll_vertical == 0, "拠点ごとにスクロールできる")
	first_scroll.scroll_vertical = 0
	await _capture(dock, grid, ui)
	core.persons["p01"].troops = 6
	core.persons["p04"].base = "b02"
	core.bases["b04"]["owner"] = "green"
	ui._refresh()
	await process_frame
	var updated := first.find_children("FormationStrip*", "Control", true, false)
	var new_owner := grid.get_node("CompareBase_b04").find_child("CompareBaseSummary", true, false) as Label
	_check(updated.size() == 1 and updated[0].slot_count() == 7
		and second.find_children("FormationStrip*", "Control", true, false).size() == 3
		and core.faction_name("green") in new_owner.text, "兵数と人材の移動、拠点の勢力が比較に反映される")
	var fold := dock.find_child("CompareBasesFold", true, false) as Button
	fold.pressed.emit()
	_check(not grid.visible and dock.visible, "たたんでも選んだ拠点を覚えている")
	fold.pressed.emit()
	_check(grid.visible and grid.get_child_count() == 4, "同じ4拠点の比較を再表示する")
	_click_map(ui, "b01")
	for i: int in ui.person_list.item_count:
		if ui.person_list.get_item_metadata(i) == "p01":
			ui.person_list.select(i)
			ui.person_list.multi_selected.emit(i, true)
			break
	_check(not ui.buttons.attack.disabled, "比較の表示中も拠点の人材を選んで出撃できる")
	ui.buttons.attack.pressed.emit()
	_check(ui.mode == "attack" and not dock.visible, "出撃先を選ぶ間は比較欄が地図の操作をふさがない")
	_click_map(ui, "b15")
	await process_frame
	_check(ui.dialog != null and ui.dialog.find_child("SortieSquads", true, false) != null, "地図から出撃確認を開ける")
	ui._close_dialog()
	var remove := first.find_child("CompareBaseRemove", true, false) as Button
	remove.pressed.emit()
	_check(grid.get_child_count() == 3 and not grid.has_node("CompareBase_b01"), "比較のカードから拠点を外せる")
	core.bases.erase("b02")
	core.base_order.erase("b02")
	ui._refresh()
	_check(grid.get_child_count() == 2 and not grid.has_node("CompareBase_b02"), "消えた拠点は比較から外れる")
	bridge.core = StrategyData.make_core()
	bridge.core.new_game(42)
	ui._after_load()
	_check(not dock.visible and grid.get_child_count() == 0, "拠点IDが同じ別の作品を読み込んでも比較を持ち越さない")
	_finish(ui)


# 発生させるのは画面座標を使った地図への左クリック。
func _click_map(ui: Control, base_id: String) -> void:
	var at: Vector2 = ui.global_position + ui.base_pos(base_id)
	for down in [true, false]:
		_mouse_button_at(at, MOUSE_BUTTON_LEFT, down)


# 地図と比較欄の入力が、それぞれの部品に届く経路を使う。
func _mouse_button_at(at: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	event.position = at
	event.global_position = at
	root.push_input(event, true)


# 画面内の配置を確認し、出力先が指定されたときだけ画像を書き出す。
func _capture(dock: Control, grid: GridContainer, ui: Control) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		return
	var wide := root.size.x >= 1920
	_check(grid.columns == (4 if wide else 2) and ui.get_global_rect().encloses(dock.get_global_rect()),
		"窓の幅に合う列数で比較欄を表示する")
	_check(ui.get_global_rect().encloses(ui.buttons.end.get_global_rect()), "右欄の最下段のボタンも画面に収まる")
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	_check(shot.get_size() == root.size and shot.save_png(args[1].path_join("base-compare_" + args[0] + ".png")) == OK,
		"指定した大きさで画面を保存する")
	var original_size := root.size
	root.size = Vector2i(1366, 768) if wide else Vector2i(1920, 1080)
	for i in 3:
		await process_frame
	_check(grid.columns == (2 if wide else 4) and ui.get_global_rect().encloses(dock.get_global_rect()),
		"比較を開いたまま窓を伸縮しても4拠点が収まる")
	root.size = original_size
	for i in 3:
		await process_frame


# 失敗した項目だけを出し、成功と失敗を数える。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok


# 後始末をして試験結果を返す。
func _finish(ui: Control) -> void:
	ui.queue_free()
	await process_frame
	print("拠点の編成比較　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
