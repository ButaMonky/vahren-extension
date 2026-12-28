# 「物を作る」の仕上げ：足元の点・置き位置・景観物・瓦礫の色・状態の下見・検査・元に戻す を確かめる。
extends "res://tests/editor_split_overlays.gd"

const Check := preload("res://scripts/editor/object_maker_check.gd")


func _initialize() -> void:
	_pure_checks()
	await launch()
	var lib := temp_dir.path_join("objlib2")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("snowman")
	await settle()
	check("雪だるまを開くと検査に問題が出ない", maker.current_problems().is_empty())
	check("足元の点の欄が出る", maker.find_child("ObjectMakerFootX", true, false) != null)
	var foot0: Array = maker.draft.foot.duplicate()
	maker.move_foot(Vector2(3, -2))
	maker.foot_drag_done()
	check("足元の点を動かせる", int(maker.draft.foot[0]) == int(foot0[0]) + 3 and int(maker.draft.foot[1]) == int(foot0[1]) - 2)
	check("欄の値もついてくる", int(maker.find_child("ObjectMakerFootX", true, false).value) == int(foot0[0]) + 3)
	# 下見の上でのドラッグと矢印キー
	var pv = maker._preview
	pv.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_LEFT
	key.pressed = true
	pv._gui_input(key)
	check("矢印キーで1px動く", int(maker.draft.foot[0]) == int(foot0[0]) + 4)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	pv._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(-6, 0)
	pv._gui_input(drag)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	pv._gui_input(up)
	check("絵を左へ6画面px ドラッグすると足元の点が2px 右へ", int(maker.draft.foot[0]) == int(foot0[0]) + 6)
	check("元に戻すで矢印キーの前に戻る", maker.undo() and maker.undo() and int(maker.draft.foot[0]) == int(foot0[0]) + 3)
	check("さらに戻すと最初の足元", maker.undo() and maker.draft.foot == foot0)
	check("やり直しで進む", maker.redo() and int(maker.draft.foot[0]) == int(foot0[0]) + 3)
	# 置き位置
	var ax = maker.find_child("ObjectMakerAnchorX", true, false)
	ax.value = 1.0
	check("置き位置を変えると anchor が入る", maker.draft.get("anchor") == [1.0, 0.5])
	ax.value = 0.5
	check("真ん中に戻すと anchor の欄を消す", not maker.draft.has("anchor"))
	# 景観物と検査
	var scenery: CheckBox = maker.find_child("ObjectMakerScenery", true, false)
	scenery.button_pressed = true
	check("景観物の欄", maker.draft.get("scenery") == true)
	var broken_view: Dictionary = maker.state_view("broken")
	check("景観物は壊れると見えない", broken_view.hidden and broken_view.texture == null)
	scenery.button_pressed = false
	check("景観物を外すと欄を消す", not maker.draft.has("scenery"))
	maker.show_state("broken")
	await settle()
	broken_view = maker.state_view("broken")
	check("壊れた姿は瓦礫の絵で、壊れた後の性質（通れる）", broken_view.texture != null and broken_view.passable and broken_view.state == "broken")
	check("壊れた姿の下見では足元の点を動かさない", not maker.foot_editable())
	maker.show_state("normal")
	maker.draft.rubble_color = "#ff0000"
	maker._changed("rubble_color")
	var red: Image = (maker.state_view("broken").texture as Texture2D).get_image()
	var has_red := false
	for y in red.get_height():
		for x in red.get_width():
			var c := red.get_pixel(x, y)
			if c.a > 0.5 and c.r > 0.5 and c.g < 0.3: has_red = true
	check("瓦礫の色が壊れた姿の下見に出る", has_red)
	# 差し替え先の下見と自己参照
	maker.draft.transitions = {"broken": "house"}
	maker._changed("transitions")
	var swap: Dictionary = maker.state_view("broken")
	check("壊れたときの差し替え先が下見に出る", swap.id == "house" and swap.texture != null)
	maker.draft.transitions = {"broken": "snowman"}
	maker._changed("transitions")
	check("自分自身への差し替えは保存しない", not maker.save_current() and maker._message.text.contains("自分自身"))
	check("検査の欄に直す所が出る", maker._checks.get_child_count() >= 1 and (maker._checks.get_child(0) as Label).text.contains("直す"))
	maker.draft.erase("transitions")
	maker._changed("transitions")
	check("直すと保存できる", maker.save_current())
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	var rec: Dictionary = saved.objects.snowman
	check("保存した中身（足元・瓦礫の色）", int(rec.foot[0]) == int(foot0[0]) + 3 and rec.get("rubble_color") == "#ff0000" and not rec.has("scenery"))
	# 壊れ方の設定
	var dmg = maker.find_child("ObjectMakerDamagedAt", true, false)
	dmg.value = 80
	check("壊れかけになる割合を変えられる", int(maker.draft.get("damaged_at", 0)) == 80)
	dmg.value = 60
	check("決まった値（60）に戻すと欄を消す", not maker.draft.has("damaged_at"))
	var sig: LineEdit = maker.find_child("ObjectMakerBreakSignal", true, false)
	sig.text = "雪だるまが溶けた"
	sig.text_changed.emit(sig.text)
	var holy = maker.find_child("ObjectMakerConsti_holy", true, false)
	check("属性への耐性の欄がある", holy != null)
	if holy != null: holy.value = 9
	check("耐性を変えると表に入る", (maker.draft.get("consti", {}) as Dictionary).get("holy") == 9)
	check("壊れ方を保存できる", maker.save_current())
	saved = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	rec = saved.objects.snowman
	check("保存した壊れ方", rec.get("break_signal") == "雪だるまが溶けた" and int(rec.consti.holy) == 9 and not rec.has("damaged_at"))
	# Ctrl+Z は物を作るの下書きに効く（地図には効かない）
	var hp = maker.find_child("ObjectMakerHp", true, false)
	hp.value = 77
	await settle()
	var ctrl_z := InputEventKey.new()
	ctrl_z.keycode = KEY_Z
	ctrl_z.ctrl_pressed = true
	ctrl_z.pressed = true
	root.get_viewport().gui_release_focus()
	ed._unhandled_input(ctrl_z)
	check("Ctrl+Z で体力の変更が戻る", int(maker.draft.get("hp", 0)) == 60)
	# 触れない物・手前に描く・マスごとの足場
	var ghost: CheckBox = maker.find_child("ObjectMakerGhost", true, false)
	ghost.button_pressed = true
	(maker.find_child("ObjectMakerAbove", true, false) as CheckBox).button_pressed = true
	check("触れない・手前に描くの欄", maker.draft.get("ghost") == true and maker.draft.get("above") == true)
	check("触れない物に体力があると注意", maker.current_problems().any(func(p): return String(p.text).contains("触れない物なので")))
	ghost.button_pressed = false
	(maker.find_child("ObjectMakerAbove", true, false) as CheckBox).button_pressed = false
	check("外すと欄を消す", not maker.draft.has("ghost") and not maker.draft.has("above"))
	var tool: OptionButton = maker.find_child("ObjectMakerCellTool", true, false)
	tool.select(1)
	tool.item_selected.emit(1)
	maker.find_child("ObjectMakerCellHeight", true, false).value = 9
	var c10: Button = maker.find_child("Cell_1_0", true, false)
	c10.button_pressed = true
	check("足場にするとマスが占めるマスに入り、高さが入る", maker.draft.footing.get("1,0") == 9 and Check.has_cell(maker.draft.cells, 1, 0))
	check("マスに高さの数字が出る", c10.text == "9")
	var kinds: Dictionary = Check.cell_kinds(maker.draft, maker.state_view("normal"))
	check("下見のマスごとの通り方", kinds[Vector2i(1, 0)] == ["walk", 9] and kinds[Vector2i(0, 0)][0] == "block")
	tool.select(2)
	tool.item_selected.emit(2)
	var c00: Button = maker.find_child("Cell_0_0", true, false)
	c00.button_pressed = false   # 押すと切り替わるが、外さずに「通れない」を入れる
	check("通れなくするでは占めるマスを外さない", c00.button_pressed and maker.draft.footing.get("0,0") == "block" and c00.text == "×")
	tool.select(0)
	tool.item_selected.emit(0)
	c10.button_pressed = false
	check("占める・外すでマスを外すと、そのマスの足場も消える", not maker.draft.footing.has("1,0") and not Check.has_cell(maker.draft.cells, 1, 0))
	check("足場を保存できる", maker.save_current())
	saved = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("保存した足場", saved.objects.snowman.footing == {"0,0": "block"})
	# 明かり
	var lamp: CheckBox = maker.find_child("ObjectMakerLight", true, false)
	lamp.button_pressed = true
	await settle()
	var radius = maker.find_child("ObjectMakerLightRadius", true, false)
	check("明かりを付けると欄が出る", radius != null and maker.draft.light.radius == 3)
	if radius != null: radius.value = 5.5
	check("照らす半径を変えられる", is_equal_approx(float(maker.draft.light.radius), 5.5))
	check("明かりを保存できる", maker.save_current())
	saved = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("保存した明かり", is_equal_approx(float(saved.objects.snowman.light.radius), 5.5))
	(maker.find_child("ObjectMakerLight", true, false) as CheckBox).button_pressed = false
	await settle()
	check("明かりを外すと欄を消す", not maker.draft.has("light") and maker.find_child("ObjectMakerLightRadius", true, false) == null)
	await finish("物を作るの仕上げ")


# 画面なしの検査
func _pure_checks() -> void:
	var defs := {"a": {"name": "A", "transitions": {"damaged": "b"}, "hp": 10, "cells": [[0, 0]]},
		"b": {"name": "B", "transitions": {"damaged": "a"}, "hp": 10, "cells": [[0, 0]]}}
	var list: Array = Check.problems(defs.a, "a", defs, {})
	check("差し替えの輪を見つける", _has(list, "warn", "輪"))
	check("絵が無いと注意", _has(list, "warn", "絵がありません"))
	list = Check.problems({"name": "門", "cells": [[0, 0]], "gate": "closed", "siege_target": true, "image": "x.png"}, "g", {}, {})
	check("体力0の門は効かないと注意", _has(list, "warn", "体力が0"))
	check("体力0でも保存はできる", not Check.has_error(list))
	list = Check.problems({"name": "", "cells": []}, "e", {}, {})
	check("名前と足元が空なら直す所が二つ", list.filter(func(p): return p.level == "error").size() == 2)
	list = Check.problems({"name": "台", "cells": [[1, 1]], "walkable": true, "height": 0, "image": "x.png"}, "s", {}, {})
	check("高さ0の足場は橋の案内（間違いではない）、置いた位置を含まない足元は注意", _has(list, "info", "高さ0の足場") and _has(list, "warn", "左上のマス"))
	list = Check.problems({"name": "木", "cells": [[0, 0]], "image": "x.png", "foot": [90, 10]}, "t", {}, {}, Vector2i(40, 60))
	check("足元の点が絵の外なら注意", _has(list, "warn", "絵の外"))
	list = Check.problems({"name": "木", "cells": [[0, 0]], "image": "x.png", "anim": "nothing"}, "t", {}, {"tree_sway": {}})
	check("無いコマ送り素材を注意", _has(list, "warn", "nothing"))
	var house := {"name": "家", "hp": 100, "burnable": false, "passable": false, "height": 8, "broken": {"passable": true, "height": 2},
		"transitions": {"damaged": "ruin"}, "cells": [[0, 0]]}
	var all := {"ruin": {"name": "廃屋", "passable": false, "walkable": true, "height": 5}}
	var st: Dictionary = Check.state_props(house, "house", "damaged", all)
	check("壊れかけは差し替え先の性質", st.id == "ruin" and st.walkable and st.height == 5)
	st = Check.state_props(house, "house", "burning", all)
	check("燃えない物の燃えるは壊れかけと同じ", st.id == "ruin")
	st = Check.state_props(house, "house", "broken", all)
	check("壊れたは broken の性質", st.id == "house" and st.passable and st.height == 2 and st.state == "broken")
	house.erase("hp")
	st = Check.state_props(house, "house", "broken", all)
	check("体力0なら状態は変わらない", st.state == "normal" and not st.passable)


func _has(list: Array, level: String, text: String) -> bool:
	for p in list:
		if p.level == level and String(p.text).contains(text): return true
	return false
