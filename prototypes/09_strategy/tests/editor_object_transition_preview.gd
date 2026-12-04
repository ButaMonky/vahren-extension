# 「物を作る」で差し替え先を見て、そのまま保存し、開き直して確認する。
extends "res://tests/editor_split_overlays.gd"


func _initialize() -> void:
	await launch()
	var library := temp_dir.path_join("共通")
	var source := "res://library/共通/"
	DirAccess.make_dir_recursive_absolute(library.path_join("objects"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path(source + "library.json"), library.path_join("library.json"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path(source + "objects/workshop_rubble.png"), library.path_join("objects/workshop_rubble.png"))
	ed.object_library_root = temp_dir
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("workshop_house")
	var thresholds: Label = maker.find_child("ObjectMakerTransitionConditions", true, false)
	check("既定の体力と燃える条件を表示する", thresholds != null and "60%" in thresholds.text and "35%" in thresholds.text and "0" in thresholds.text)
	var damaged: TextureRect = maker.find_child("ObjectMakerTransitionArt_damaged", true, false)
	var broken: TextureRect = maker.find_child("ObjectMakerTransitionArt_broken", true, false)
	check("元の家とは別の建物と瓦礫の絵が出る", damaged != null and damaged.texture != null and broken != null and broken.texture != null)
	var capture := OS.get_environment("VAHREN_478_CAPTURE")
	if not capture.is_empty():
		await _capture_preview(thresholds, broken, capture)
	var choice: OptionButton = maker.find_child("ObjectMakerTransition_broken", true, false)
	check("瓦礫の名前と素材IDが分かる", "広場の家の瓦礫" in choice.text and "workshop_house_rubble" in choice.text)
	_choose(choice, "")
	check("指定なしでは絵を消し、従来の状態変化と表示する", broken != null and broken.texture == null and "従来の状態変化" in choice.text)
	_choose(choice, "workshop_house_damaged")
	check("選び直すと絵と名前がすぐ切り替わる", broken != null and broken.texture != null and "広場の家（壊れかけ）" in choice.text)
	check("切り替え先を保存できる", maker.save_current())
	maker.open()
	check("保存した定義を読み直して同じ選択と絵が出る",
		maker.find_child("ObjectMakerTransition_broken", true, false).text == choice.text
		and _has_art(maker, "broken"))
	for path in ["objects/workshop_rubble.png", "objects", "library.json"]:
		DirAccess.remove_absolute(library.path_join(path))
	DirAccess.remove_absolute(library)
	await finish("物の切り替え先の下見")


func _has_art(maker: Control, state: String) -> bool:
	var art: TextureRect = maker.find_child("ObjectMakerTransitionArt_" + state, true, false)
	return art != null and art.texture != null


func _choose(choice: OptionButton, id: String) -> void:
	for i in choice.item_count:
		if choice.get_item_metadata(i) == id:
			choice.select(i)
			choice.item_selected.emit(i)
			return


# 実画面の確認を頼まれた時だけ、狭い画面で欄を表示して保存する。
func _capture_preview(conditions: Label, last_art: TextureRect, path: String) -> void:
	root.size = Vector2i(1366, 768)
	await settle()
	var scroll: ScrollContainer = conditions.get_parent().get_parent()
	scroll.scroll_vertical += roundi(conditions.global_position.y - scroll.global_position.y) - 36
	await settle()
	await RenderingServer.frame_post_draw
	var rect := scroll.get_global_rect()
	check("1366×768でも条件と3行が同時に画面に入る",
		rect.encloses(conditions.get_global_rect()) and rect.encloses(last_art.get_global_rect()))
	check("条件と絵の並ぶ実画面を保存できる", root.get_texture().get_image().save_png(path) == OK)
