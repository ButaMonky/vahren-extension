# 「物を作る」の戦いの欄（材質・音・爆発・遮蔽）と看板の文字の欄。
extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_combat")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("town_house_red")
	await settle()
	var mat: OptionButton = maker.find_child("ObjectMakerMaterial", true, false)
	mat.select(2)
	mat.item_selected.emit(2)
	check("材質を選ぶ", maker.draft.material == "stone")
	check("材質に合わせると燃えず固さ 6", maker.combat_section.apply_material() and maker.draft.burnable == false and int(maker.draft.armor) == 6)
	(maker.find_child("ObjectMakerHitSound", true, false) as LineEdit).text_changed.emit("hit_stone")
	(maker.find_child("ObjectMakerBreakSound", true, false) as LineEdit).text_changed.emit("crumble")
	check("当たった音と壊れる音", maker.draft.hit_sound == "hit_stone" and maker.draft.break_sound == "crumble")
	(maker.find_child("ObjectMakerBlastRadius", true, false) as Range).value = 2.5
	(maker.find_child("ObjectMakerBlastDamage", true, false) as Range).value = 300
	check("爆発の広さと力", float(maker.draft.break_blast.radius) == 2.5 and int(maker.draft.break_blast.damage) == 300)
	(maker.find_child("ObjectMakerBlastRadius", true, false) as Range).value = 0
	(maker.find_child("ObjectMakerBlastDamage", true, false) as Range).value = 0
	check("両方 0 で爆発を消す", not maker.draft.has("break_blast"))
	(maker.find_child("ObjectMakerCover", true, false) as Range).value = 40
	check("遮蔽は記録され、検査で知らせる", int(maker.draft.cover) == 40 and maker.current_problems().any(func(p): return String(p.text).contains("遮蔽")))
	# 看板
	(maker.find_child("ObjectMakerSignText", true, false) as LineEdit).text_changed.emit("宿屋\\n二階")
	check("看板の文字（\\n で改行）", maker.draft.sign.text == "宿屋\n二階")
	(maker.find_child("ObjectMakerSignSize", true, false) as Range).value = 16
	(maker.find_child("ObjectMakerSignY", true, false) as Range).value = -50
	check("文字の大きさとずれ", int(maker.draft.sign.size) == 16 and maker.draft.sign.offset == [0, -50])
	(maker.find_child("ObjectMakerSignOutline", true, false) as CheckBox).button_pressed = false
	check("ふち取りを外す", maker.draft.sign.outline == false)
	await settle()
	(maker.find_child("ObjectMakerSignText", true, false) as LineEdit).text_changed.emit("")
	check("文字を消すと看板の欄も消える", not maker.draft.has("sign"))
	check("保存できる", maker.save_current())
	await finish("物の戦いの欄と看板")
