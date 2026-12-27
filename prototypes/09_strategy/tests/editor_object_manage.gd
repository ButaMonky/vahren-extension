# 「物を作る」の素材の管理：お気に入り・最近開いた物・タグと検索・出どころとライセンス・まとめて変える・台帳の控え・下書きの自動保存と戻し。
extends "res://tests/editor_split_overlays.gd"

const Manage := preload("res://scripts/editor/object_maker_library.gd")


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_manage")
	Manage.CFG = temp_dir.path_join("object_maker.cfg")
	Manage.BACKUPS = temp_dir.path_join("backups")
	Manage.RECOVERY = temp_dir.path_join("recovery.json")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("tent_red")
	maker.select_object("street_lamp")
	check("最近開いた物を覚える", Manage.recent("共通").slice(0, 2) == ["street_lamp", "tent_red"])
	check("お気に入りにする", maker.toggle_favorite() and Manage.is_favorite("共通", "street_lamp"))
	var tree: Tree = maker.find_child("ObjectMakerList", true, false)
	var heads: Array = tree.get_root().get_children().map(func(i: TreeItem) -> String: return i.get_text(0))
	check("一覧の上にお気に入りと最近開いた物", heads[0] == "★ お気に入り" and heads[1] == "最近開いた物")
	# 欄
	(maker.find_child("ObjectMakerTags", true, false) as LineEdit).text_submitted.emit("明かり、街, 夜")
	(maker.find_child("ObjectMakerTags", true, false) as LineEdit).text_changed.emit("明かり、街, 夜")
	check("タグを区切って入れる", maker.draft.get("tags") == ["明かり", "街", "夜"])
	(maker.find_child("ObjectMakerSource", true, false) as LineEdit).text_changed.emit("自作")
	(maker.find_child("ObjectMakerLicense", true, false) as LineEdit).text_changed.emit("CC0")
	check("出どころとライセンス", maker.draft.source == "自作" and maker.draft.license == "CC0")
	check("下書きを控える", Manage.load_recovery(lib).get("id") == "street_lamp")
	check("保存すると控えができ、下書きの控えは消える", maker.save_current() and Manage.backups(lib, "共通").size() == 1 and Manage.load_recovery(lib).is_empty())
	# 検索
	var search: LineEdit = maker.find_child("ObjectMakerSearch", true, false)
	search.text = "#街"
	search.text_changed.emit("#街")
	check("タグで探す", maker.visible_ids == ["street_lamp"])
	search.text = "★"
	search.text_changed.emit("★")
	check("お気に入りで探す", maker.visible_ids == ["street_lamp"])
	search.text = "tent"
	search.text_changed.emit("tent")
	var tents: Array = maker.visible_ids.duplicate()
	check("名前や ID で探す", tents.has("tent_red"))
	# まとめて変える
	var n: int = maker.apply_bulk_edit({"add_tag": "野営", "license": "自作のみ"})
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("見えている物をまとめて変える（%d 個）" % n, n == tents.size() and saved.objects.tent_red.tags.has("野営") and saved.objects.tent_red.license == "自作のみ")
	check("ほかの物は変えない", not saved.objects.street_lamp.get("tags", []).has("野営"))
	check("書く前に控えを取る", Manage.backups(lib, "共通").size() == 2)
	maker.apply_bulk_edit({"remove_tag": "野営"})
	saved = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("タグを外す", not saved.objects.tent_red.has("tags"))
	# 下書きを戻す
	search.text = ""
	search.text_changed.emit("")
	maker.select_object("street_lamp")
	maker._put("height", 33)
	maker._last_autosave = 0
	maker._put("name", "直しかけの街灯")
	check("直した下書きが控えにある", Manage.load_recovery(lib).draft.name == "直しかけの街灯")
	maker.draft = (maker.objects().street_lamp as Dictionary).duplicate(true)   # 落ちたことにする（保存しないまま）
	maker._original = maker.draft.duplicate(true)
	maker.select_object("tent_red")
	check("開き直すと戻すか聞く", maker.offer_recovery() and (maker.find_child("ObjectMakerRecovery", true, false) as ConfirmationDialog).visible)
	check("戻すと下書きが入り、保存していない状態", maker.restore_recovery() and maker.selected_id == "street_lamp" and maker.draft.name == "直しかけの街灯" and maker.dirty())
	(maker.find_child("ObjectMakerRecovery", true, false) as ConfirmationDialog).hide()
	check("ほかの場所の台帳の下書きは出さない", Manage.load_recovery("res://library").is_empty())
	# 控えの数
	for i in 12: Manage.backup(lib.path_join("共通/library.json"), "共通")
	check("控えは 10 個まで", Manage.backups(lib, "共通").size() == 10)
	for f in Manage.backups(lib, "共通"): DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(Manage._backup_dir(lib, "共通"))
	DirAccess.remove_absolute(Manage.BACKUPS)
	Manage.clear_recovery()
	await finish("物の素材の管理")
