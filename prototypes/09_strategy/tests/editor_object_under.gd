# 「物を作る」の「下をくぐれる」（橋の上と下の足場、#49）の欄と、足場が低いときの知らせ。
extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_under")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("town_house_red")
	await settle()
	check("はじめは下をくぐれない（すき間の欄も無い）", not maker.draft.has("under") and maker.find_child("ObjectMakerUnderClearance", true, false) == null)
	(maker.find_child("ObjectMakerWalkable", true, false) as CheckBox).button_pressed = true
	(maker.find_child("ObjectMakerHeight", true, false) as Range).value = 20
	(maker.find_child("ObjectMakerUnder", true, false) as CheckBox).button_pressed = true
	await settle()
	check("下をくぐれるにすると既定のすき間 16", maker.draft.under is Dictionary and int(maker.draft.under.clearance) == 16)
	var gap: Range = maker.find_child("ObjectMakerUnderClearance", true, false)
	check("すき間の欄が出る", gap != null)
	gap.value = 24
	check("すき間を変える", int(maker.draft.under.clearance) == 24)
	check("足場（20）がすき間（24）より低いと知らせる", maker.current_problems().any(func(p): return String(p.text).contains("下のすき間")))
	gap.value = 12
	check("足場が十分高ければ知らせない", not maker.current_problems().any(func(p): return String(p.text).contains("下のすき間")))
	(maker.find_child("ObjectMakerUnder", true, false) as CheckBox).button_pressed = false
	await settle()
	check("外すと under も消える", not maker.draft.has("under"))
	await finish("物を作るの下をくぐれる")
