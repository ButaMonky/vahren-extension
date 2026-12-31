# 「物を作る」の状態ごとの姿と移り変わりの図：箱を押して選ぶ・状態の絵・高さと通り方・占めるマス・検査・元に戻す。
extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_states")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("town_house_red")
	await settle()
	var graph: Control = maker.find_child("ObjectMakerStateGraph", true, false)
	check("移り変わりの図が出る", graph != null)
	check("燃える物は 5 つの箱", graph.shown().size() == 5)
	check("下見の状態に燃え尽きたがある", maker.find_child("ObjectMakerState_burnt", true, false) != null)
	# 箱を押す
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = graph.box_of("damaged").get_center()
	graph._gui_input(click)
	check("箱を押すとその状態を直す", maker.states_section.editing == "damaged" and maker._preview.state == "damaged")
	check("下見のボタンも合う", (maker.find_child("ObjectMakerState_damaged", true, false) as Button).button_pressed)
	# 状態の絵
	var png := ProjectSettings.globalize_path("res://library/共通/objects/bridge_debris.png")
	check("壊れかけの絵を取り込める", maker.states_section.import_image("damaged", png))
	var e: Dictionary = maker.draft.states.damaged
	check("絵と足元が states に入る", String(e.image) == "objects/town_house_red_damaged.png" and e.foot is Array)
	check("世界のフォルダに写す", FileAccess.file_exists(lib.path_join("共通/objects/town_house_red_damaged.png")))
	var view: Dictionary = maker.state_view("damaged")
	check("下見はその絵を使う", view.texture != null and view.texture.get_width() == Image.load_from_file(png).get_width())
	check("図の箱に「絵あり」", maker.states_section.caption("damaged").contains("絵あり"))
	# 高さと通り方
	var shape: CheckBox = maker.find_child("ObjectMakerStateShape", true, false)
	shape.button_pressed = true
	await settle()
	check("性質を変えると通常の値が写る", maker.draft.states.damaged.has("height") and maker.draft.states.damaged.passable == maker.draft.get("passable", true))
	var h: SpinBox = maker.find_child("ObjectMakerStateHeight", true, false)
	h.value = 3
	check("壊れかけの高さ", int(maker.draft.states.damaged.height) == 3 and int(maker.state_view("damaged").height) == 3)
	# 占めるマス
	var cells: CheckBox = maker.find_child("ObjectMakerStateCells", true, false)
	cells.button_pressed = true
	await settle()
	check("占めるマスを変えると今のマスが写る", (maker.draft.states.damaged.cells as Array).size() == (maker.draft.cells as Array).size())
	var c11: Button = maker.find_child("StateCell_1_1", true, false)
	c11.button_pressed = false
	check("マスを外せる", (maker.draft.states.damaged.cells as Array).size() == (maker.draft.cells as Array).size() - 1)
	check("下見の占めるマスも変わる", (maker.state_view("damaged").def.cells as Array).size() == (maker.draft.cells as Array).size() - 1)
	# 外す
	var clear: Button = maker.find_child("ObjectMakerStateImageClear", true, false)
	clear.pressed.emit()
	check("絵を外すと自動の絵", not maker.draft.states.damaged.has("image"))
	# 燃え尽きた
	maker.states_section.choose("burnt")
	await settle()
	check("燃え尽きたを選べる", maker._preview.state == "burnt" and maker.find_child("ObjectMakerStateShape", true, false) != null)
	# 検査
	maker.draft.burnable = false
	maker.states_section.set_value("burnt", "height", 2)
	check("燃えない物の燃え尽きたを注意", maker.current_problems().any(func(p): return String(p.text).contains("燃えない物なので、燃え尽きた")))
	maker.states_section.set_value("damaged", "cells", [])
	check("空の占めるマスはエラー", maker.current_problems().any(func(p): return p.level == "error" and String(p.text).contains("壊れかけの占めるマスが空")))
	check("元に戻せる", maker.undo() and not (maker.draft.states.damaged.cells as Array).is_empty())
	# 保存して読み直す
	maker.draft.burnable = true
	maker.states_section.set_value("burnt", "height", null)
	check("保存できる", maker.save_current())
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("states が台帳に残る", saved.objects.town_house_red.states.damaged.height == 3)
	# 試しの戦場（起動はしない。地図と選びだけ）
	check("試しの戦場のボタン", maker.find_child("ObjectMakerTrial", true, false) != null)
	var ground: OptionButton = maker.find_child("ObjectMakerTrial_ground", true, false)
	ground.select(1)
	ground.item_selected.emit(1)
	check("選びを覚える", maker.trial_options.ground == "steps")
	maker.draft.height = 11
	var tm: Dictionary = maker.trial_map(maker.trial_options)
	check("試しの地図に保存前の定義が入る", int(tm._preview_objects.town_house_red.height) == 11 and tm._object_trial)
	maker.draft.cells = []
	check("検査のエラーがあれば開かない", not maker.start_trial(maker.trial_options))
	maker.undo()
	# 試しの戦場の兵と火：弓兵の撃ち合い・火をつける。燃えない物では火を選べず、案内を出す
	var troops: OptionButton = maker.find_child("ObjectMakerTrial_troops", true, false)
	troops.select(1)
	troops.item_selected.emit(1)
	check("兵の選びを覚える", maker.trial_options.troops == "shoot_across")
	maker.draft.burnable = true
	maker.refresh_trial_dialog()
	var fire: OptionButton = maker.find_child("ObjectMakerTrial_fire", true, false)
	var hint: Label = maker.find_child("ObjectMakerTrialHint", true, false)
	check("燃える・体力のある物なら火を選べる", fire != null and not fire.disabled and not hint.visible)
	fire.select(1)
	fire.item_selected.emit(1)
	tm = maker.trial_map(maker.trial_options)
	check("試しの地図に弓兵と火をつける名前が入る", tm.has("_trial_stage") and (tm._trial_stage.squads as Array).size() == 2
		and tm.objects[0].get("event_name") == "試しの物")
	maker.draft.burnable = false
	maker.refresh_trial_dialog()
	check("燃えない物では火を選べず、案内を出す", fire.disabled and hint.visible and hint.text.contains("火をつけられません"))
	maker.draft.burnable = true
	for pick: OptionButton in [troops, fire]:
		pick.select(0)
		pick.item_selected.emit(0)
	# 体力の無い物は図に通常だけ
	maker.select_object("street_lamp")
	await settle()
	check("体力の無い物は通常だけ", (maker.find_child("ObjectMakerStateGraph", true, false) as Control).shown() == ["normal"])
	# 足せる状態（#3121）：体力の無い街灯に「雪で凍る」を足し、姿を直す
	var add: Button = maker.find_child("ObjectMakerAddState", true, false)
	check("「状態を足す」がある", add != null)
	var sid: String = maker.states_section.add_custom("weather")
	await settle()
	check("足せる状態が下書きに入る", (maker.draft.custom_states as Array).size() == 1 and maker.draft.custom_states[0].weather == "snow")
	check("一覧に行が出る", maker.find_child("CustomState_" + sid, true, false) != null)
	maker.states_section.set_custom(0, "name", "凍る")
	maker.states_section.choose(sid)
	await settle()
	check("姿を直す欄になり、下見もその状態", maker.states_section.editing == sid and maker._preview.state == sid and maker.state_view(sid).state == sid)
	(maker.find_child("ObjectMakerStateShape", true, false) as CheckBox).button_pressed = true
	await settle()
	maker.states_section.set_value(sid, "height", 3)
	check("足せる状態の高さを変えられる", int(maker.draft.states[sid].height) == 3 and maker.state_view(sid).height == 3)
	check("足せる状態の姿は検査で「起きません」と言わない", not maker.current_problems().any(func(p): return String(p.text).contains("戦闘では起きません")))
	maker.states_section.set_custom(0, "when", "hp")
	check("合図を体力の割合にすると 30% 未満", int(maker.draft.custom_states[0].below) == 30 and not maker.draft.custom_states[0].has("weather"))
	check("体力の無い物の体力の状態は検査で知らせる", maker.current_problems().any(func(p): return String(p.text).contains("体力が0")))
	maker.states_section.remove_custom(0)
	check("消すとその状態の姿も消える", not maker.draft.has("custom_states") and not (maker.draft.get("states", {}) as Dictionary).has(sid))
	maker.undo()
	check("元に戻すで戻る", maker.draft.has("custom_states"))
	# 明かりを「止めている」で消す
	var stop_light: CheckBox = maker.find_child("ObjectMakerLightStoppable", true, false)
	check("明かりの「止めている物では消す」がある", stop_light != null)
	if stop_light != null:
		stop_light.button_pressed = true
		check("明かりに off_when_stopped が入る", bool(maker.draft.light.get("off_when_stopped", false)))
		stop_light.button_pressed = false
		check("外すと欄が消える", not (maker.draft.light as Dictionary).has("off_when_stopped"))
	await finish("物の状態ごとの姿")
