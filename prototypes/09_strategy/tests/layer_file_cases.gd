# 作業ファイルの往復と、従来のゲーム用地図への書き出しを確かめる。
# 配布地図の一時コピーだけに書き込み、試験の後で片付ける。
extends RefCounted


# 描画済みのエディターを使い、メニューと同じキー処理を通す。
static func run(ed, check: Callable) -> void:
	var game := "user://layers_roundtrip_%s.json" % Time.get_ticks_usec()
	var work: String = ed.files.work_path_for(game)
	var source := FileAccess.get_file_as_string("res://data/maps/valley.json")
	ed.files.write_text(game, source)
	ed.open_tab(game)
	var key := InputEventKey.new()
	key.ctrl_pressed = true
	key.keycode = KEY_E
	var commands := preload("res://scripts/editor/height_commands.gd")
	commands.shortcut(ed, key)
	check.call("既存地図は背景一枚で開き、Ctrl+E で内容がそのまま残る",
		ed.layer_stack.layers.size() == 1 and FileAccess.get_file_as_string(game) == source)

	var tile := Vector2i.ZERO
	var layer: Dictionary = ed.layer_stack.sheet("はみ出す地形", Vector2i(2, 1))
	layer.offset = Vector2i(-1, 0)
	layer.influence = PackedFloat32Array([0.375, 0.75])
	layer.heights = PackedFloat32Array([130.75, 184.5])
	layer.terrain = ["water", "rock"] as Array[String]
	layer.has_terrain = true
	ed.layer_stack.insert(ed, layer, 1, "試験のレイヤー")
	var expected: Dictionary = ed.layer_stack.export_layers()
	var merged: int = ed.map.h_at(tile)
	var first_stack = ed.layer_stack
	var doc_index: int = ed.doc_i
	ed.new_tab(8, 8)
	var separate: bool = ed.layer_stack != first_stack and ed.layer_stack.layers.size() == 1
	ed.switch_tab(doc_index)
	check.call("タブごとに同じレイヤーと履歴を保つ", separate and ed.layer_stack == first_stack and ed.history.undo_count() > 0)

	commands.shortcut(ed, key)
	var exported = ed.DataLoader.load_json(game)
	var battle = ed.BattleMap.new()
	battle.setup(exported, ed.data.terrains, ed.data.rules, ed.data.objects)
	check.call("書き出した版1の地図で合成した高さと地形を再現し、作業の未保存を保つ",
		exported.format == "vahren-map" and int(exported.version) == 1 and not exported.has("editor_layers")
		and battle.h_at(tile) == merged and battle.terrain[0] == "rock" and ed.dirty)
	key.keycode = KEY_S
	commands.shortcut(ed, key)
	check.call("Ctrl+S は隣の作業ファイルを保存する", FileAccess.file_exists(work) and ed.current_path == work and not ed.dirty)
	ed.close_tab(ed.doc_i)
	ed._open_path(game)
	var picker = ed._ui.get_child(-1)
	var offered: bool = picker is ConfirmationDialog and picker.title == "開くファイルを選ぶ"
	if offered:
		picker.hide()
		picker.confirmed.emit()
	check.call("二つのファイルから作業用を開き直すと、範囲外のマスも選択も戻る",
		offered and ed.current_path == work and ed.layer_stack.export_layers() == expected and ed.map.h_at(tile) == merged)
	ed.close_tab(ed.doc_i, true)
	DirAccess.remove_absolute(work)
	DirAccess.remove_absolute(game)
