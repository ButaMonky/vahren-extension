# 「物を作る」の子の物とエフェクトの欄：足す・種類を変える・ずれ・出る時・向き・残す・消す・下見・検査・保存。
extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_children")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("town_house_red")
	await settle()
	var add: Button = maker.find_child("ObjectMakerChildAdd", true, false)
	check("子を足すボタン", add != null)
	add.pressed.emit()
	await settle()
	check("足すと煙の子が入る", (maker.draft.children as Array).size() == 1 and maker.draft.children[0].effect == "smoke")
	var row: Control = maker.find_child("ObjectMakerChild_0", true, false)
	var kind: OptionButton = row.find_child("Kind", true, false)
	kind.select(0)
	kind.item_selected.emit(0)
	await settle()
	row = maker.find_child("ObjectMakerChild_0", true, false)
	check("別の物にすると ID が入り、煙は消える", maker.draft.children[0].has("id") and not maker.draft.children[0].has("effect"))
	var pick: OptionButton = row.find_child("Object", true, false)
	for k in pick.item_count:
		if pick.get_item_metadata(k) == "tent_red":
			pick.select(k)
			pick.item_selected.emit(k)
	check("物を選べる", maker.draft.children[0].id == "tent_red")
	(row.find_child("Dx", true, false) as SpinBox).value = 1.5
	(row.find_child("Lift", true, false) as SpinBox).value = 20
	check("ずれと持ち上げ", float(maker.draft.children[0].dx) == 1.5 and int(maker.draft.children[0].lift) == 20)
	var when: OptionButton = row.find_child("When", true, false)
	when.select(1)
	when.item_selected.emit(1)
	check("暗いときだけ", maker.draft.children[0].when == "night")
	(row.find_child("Follow", true, false) as CheckBox).button_pressed = false
	(row.find_child("Keep", true, false) as CheckBox).button_pressed = true
	check("向きに合わせない・壊れても残す", maker.draft.children[0].follow_dir == false and maker.draft.children[0].keep_on_break == true)
	var items: Array = maker.children_section.preview_items("normal", Vector2(32, 16))
	check("下見に子の絵が出る", items.size() == 1 and items[0].texture != null and (items[0].offset as Vector2).is_equal_approx(Vector2(24, 12 - 40)))
	check("壊れた姿でも残す子は出る", maker.children_section.preview_items("broken", Vector2(32, 16)).size() == 1)
	# 煙の子をもう一つ（燃えている間）
	maker.children_section.add_child_row({"effect": "fire", "when": "burning"})
	check("燃えている間の火は通常の下見に出ない", maker.children_section.preview_items("normal", Vector2(32, 16)).size() == 1)
	check("燃えるの下見には出る", maker.children_section.preview_items("burning", Vector2(32, 16)).size() == 2)
	# 検査
	maker.children_section.set_field(0, "id", "town_house_red")
	check("自分自身はエラー", maker.current_problems().any(func(p): return p.level == "error" and String(p.text).contains("自分自身")))
	maker.children_section.set_field(0, "id", "no_such_thing")
	check("無い物は注意", maker.current_problems().any(func(p): return String(p.text).contains("no_such_thing")))
	check("元に戻せる（続けて同じ欄を変えたのは一つにまとまる）", maker.undo() and maker.draft.children[0].id == "tent_red")
	# 消す・保存
	var remove: Button = (maker.find_child("ObjectMakerChild_1", true, false) as Control).find_child("Remove", true, false)
	remove.pressed.emit()
	await settle()
	check("消せる", (maker.draft.children as Array).size() == 1)
	check("保存できる", maker.save_current())
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("children が台帳に残る", saved.objects.town_house_red.children[0].id == "tent_red")
	maker.children_section.remove_row(0)
	check("全部消すと children の欄も消える", not maker.draft.has("children"))
	# 粒の子の見た目：プリセット・欄・下見の粒
	maker.children_section.add_child_row({"effect": "smoke", "dx": 0.0, "dy": 0.0, "lift": 30})
	await settle()
	var fx_row: Control = maker.find_child("ObjectMakerChild_0", true, false)
	check("粒の子にはプリセットと見た目の欄がある", fx_row != null and fx_row.find_child("Preset", true, false) != null and fx_row.find_child("Size", true, false) != null)
	maker.children_section.apply_preset(0, "chimney_factory")
	check("プリセットを選ぶと preset が入る", String(maker.draft.children[0].get("preset", "")) == "chimney_factory")
	maker.children_section.set_field(0, "opacity", 0.3)
	check("欄で変えた値はプリセットより強い", is_equal_approx(float(maker.ObjectEffects.settings(maker.draft.children[0]).opacity), 0.3))
	maker.children_section.apply_preset(0, "steam")
	check("別のプリセットにすると自分で決めた値は外れる", not maker.draft.children[0].has("opacity") and maker.draft.children[0].effect == "steam")
	maker._preview.queue_redraw()
	await settle()
	await settle()
	check("下見に粒が出る", maker._preview._fx_nodes.size() == 1 and (maker._preview._fx_nodes[0] as Node).get_child_count() == 1)
	maker.children_section.remove_row(0)
	await finish("物の子とエフェクトの欄")
