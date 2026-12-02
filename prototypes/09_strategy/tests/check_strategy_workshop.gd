extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game := (load("res://scenes/strategy.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game._open_strategy_workshop()
	var editor: Control = game.get_child(game.get_child_count() - 1)
	_check(editor.doc.data.format == "vahren-strategy", "editor opens from the strategy title")
	editor.doc.data.name = "川沿いの街の試し"
	editor.doc.set_retreat("b01", "b02", true)
	editor._play()
	game._start_new("blue")
	_check(game.core.scenario.name == "川沿いの街の試し" and game.core.player_faction() == "blue",
		"authored scenario reaches the playable faction selection")
	var saved: Dictionary = game.core.to_dict()
	_check(saved.scenario.retreat_routes == [["b01", "b02"]], "custom save includes authoring data")
	var bridge := root.get_node("Bridge")
	var slot := 10000 + Time.get_ticks_usec() % 1000000
	while FileAccess.file_exists(bridge.save_path(slot)):
		slot += 1
	var wrote: bool = bridge.save_game(slot)
	bridge.core = null
	var restored: bool = wrote and bridge.load_game(slot)
	_check(restored and bridge.core.custom_scenario and bridge.core.scenario.name == "川沿いの街の試し"
		and bridge.core.scenario.retreat_routes == [["b01", "b02"]], "reopening game save restores the custom scenario")
	DirAccess.remove_absolute(bridge.save_path(slot))
	var rows: Array = game._roster_rows("mine", 5, false)
	var previous := 999999
	var sorted := true
	for row: Dictionary in rows:
		var soldiers := int(row.person.troops)
		sorted = sorted and soldiers <= previous
		previous = soldiers
	_check(sorted and rows.size() > 1, "roster sorts by numeric troop count")
	game._open_roster("mine", 5, false)
	var table: Tree = game.dialog.find_child("RosterTable", true, false)
	var first := table.get_root().get_first_child()
	first.select(0)
	table.item_activated.emit()
	_check(game._selected_ids() == [first.get_metadata(0)], "roster opens and selects its person in the command panel")
	root.get_node("Bridge").core = null
	game.free()
	await process_frame
	print("戦略制作の入口　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, failure: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + failure)
