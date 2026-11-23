# 確認用：戦略画面を画像に書き出す。引数: -- show=title|map|roster|domestic|battle|help months=0 out=/tmp/s.png
extends SceneTree


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var bridge = root.get_node("Bridge")
	bridge.settings["skip_effects"] = true
	bridge.settings["auto_battle_default"] = true
	var ui = load("res://scenes/strategy.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	var show := String(args.get("show", "map"))
	if show != "title":
		ui._start_new("blue")
		ui.core.new_game(42)
		ui._on_player_turn_start()
		# 何か月か、プレイヤーも CPU に任せて進める
		var CpuQuick = load("res://scripts/strategy/cpu_quick.gd")
		var start: int = ui.core.round_no
		while ui.core.round_no - start < int(args.get("months", "0")) and ui.core.game_over == "":
			CpuQuick.run_turn(ui.core)
		# プレイヤーの番まで画面の流れで進める
		for i in 600:
			await process_frame
			if ui.core.is_player_turn() and ui.dialog == null:
				break
		ui._on_player_turn_start()
		ui._refresh()
		match show:
			"roster": ui._open_roster("all")
			"domestic":
				ui.person_list.select(0)
				ui._open_domestic("person", ui._my_selected()[0])
			"hire":
				ui.person_list.select(0)
				ui._open_hire(ui._my_selected()[0])
			"battle":
				var ids: Array = ui.core.persons_in("b01", "blue").map(func(p): return p["id"])
				bridge.settings["auto_battle_default"] = false
				ui._open_battle_dialog(ui.core.make_attack(ids, "b15"), "attack")
			"help": ui._open_help(1)
			"settings": ui._open_settings()
			"attackmode":
				ui.person_list.select(0)
				ui.person_list.select(1, false)
				ui._on_button("attack")
	for k in int(args.get("frames", "20")):
		await process_frame
	root.get_viewport().get_texture().get_image().save_png(args.get("out", "/tmp/s.png"))
	quit()
