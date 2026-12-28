# 物の見た目の場面（object_look.gd・object_maker_look.gd）：カットエディターで開く・図形を加算で重ねる・保存して物の絵と光の絵にする・
# 足元の点・素材の読み込み・戦闘で光の絵を足し算の層に描く・場面を外す。
extends "res://tests/editor_split_overlays.gd"

const Look := preload("res://scripts/object_look.gd")
const Library := preload("res://scripts/library.gd")


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_look")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通/objects"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/atlas.png"), lib.path_join("共通/atlas.png"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/objects/street_lamp.png"), lib.path_join("共通/objects/street_lamp.png"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("street_lamp")
	await settle()
	var open_button: Button = maker.find_child("ObjectMakerLookOpen", true, false)
	check("「カットエディターで見た目を作る」がある", open_button != null and open_button.text.contains("作る"))
	var foot_before: Array = (maker.draft.foot as Array).duplicate()
	var size_before: Vector2i = maker.preview_texture().get_size()
	check("開ける", maker.look_section.open())
	await settle()
	var board = maker.look_section.board
	check("カットエディターの編集画面が開き、物の絵のレイヤーがある", board != null and board.shot.tracks.size() == 1 and board.shot.tracks[0].id == Look.BASE_ID)
	check("場面の枠は元の絵＋余白", Look.scene_size(board.shot) == size_before + Vector2i(Look.MARGIN * 2, Look.MARGIN * 2))
	# 街灯の頭に円を置き、加算にする（カットエディターの図形をそのまま使う）
	board._add_at_layer("figure", 2, 0.0)
	await settle()
	var circle: Dictionary = board.shot.tracks.filter(func(t): return t.id != Look.BASE_ID)[0]
	circle["blend"] = "add"
	circle.properties["figure_size"] = 12.0
	circle.properties["y"] = 540.0 - 16.0
	check("加算のレイヤーを数える", Look.glow_tracks(board.shot) == [circle.id])
	var ok: bool = await maker.look_section.bake()
	check("保存して絵にできる", ok)
	var look: Dictionary = maker.draft.get("look", {})
	check("物の絵・場面・光の絵を書く", look.has("scene") and look.has("glow") and FileAccess.file_exists(Look.resolve(lib.path_join("共通"), look.glow)) and String(maker.draft.image).ends_with("_look.png"))
	check("足元の点は余白の分だけずれる", int(maker.draft.foot[0]) == int(foot_before[0]) + Look.MARGIN and int(maker.draft.foot[1]) == int(foot_before[1]) + Look.MARGIN)
	var body := Image.load_from_file(String(maker.draft.image))
	var glow := Image.load_from_file(Look.resolve(lib.path_join("共通"), look.glow))
	check("物の絵に円は入らず、光の絵は円だけ", body.get_used_rect().size.y >= 30 and glow.get_used_rect().size.x <= 14 and glow.get_used_rect().size.x >= 10)
	check("光の絵は街灯の頭の高さ（根元ではない）", glow.get_used_rect().get_center().y < body.get_used_rect().get_center().y)
	check("下見に光の絵を出す", maker.glow_texture() != null)
	check("保存できる", maker.save_current())
	maker.look_section.close()
	# 素材の読み込み：光の絵を読み、戦闘の明かりの層で描く
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	var def: Dictionary = (saved.objects.street_lamp as Dictionary).duplicate(true)
	Library.prepare_def(def, "street_lamp", "共通", null, lib)
	check("読み込むと光の絵がある", def.get("_glow_img") is Image)
	# 開き直すと、元の絵の場面がそのまま開く
	maker.select_object("street_lamp")
	await settle()
	check("開き直すと「直す」になる", (maker.find_child("ObjectMakerLookOpen", true, false) as Button).text.contains("直す"))
	check("開き直すと、保存した場面（2レイヤー）", maker.look_section.open() and maker.look_section.board.shot.tracks.size() == 2)
	await settle()
	# 動きのコマ：4 コマにすると、物の動き（台帳の anims）と光の絵のコマができる
	maker.look_section.frames_box.value = 4
	var ok4: bool = await maker.look_section.bake()
	var lib_after: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	var anim: Dictionary = lib_after.get("anims", {}).get("street_lamp_look", {})
	check("4 コマの動きを台帳に書く", ok4 and (anim.get("sequence", []) as Array).size() == 4 and maker.draft.get("anim") == "street_lamp_look")
	check("光の絵のコマも 4 枚", (maker.draft.look.get("glow_frames", []) as Array).size() == 4 and int(maker.draft.look.frames) == 4)
	check("保存できる（動き）", maker.save_current())
	var saved2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	var def2: Dictionary = (saved2.objects.street_lamp as Dictionary).duplicate(true)
	Library.prepare_def(def2, "street_lamp", "共通", null, lib)
	check("読み込むと光の絵のコマがある", (def2.get("_glow_frames", []) as Array).size() == 4)
	maker.look_section.frames_box.value = 0
	await maker.look_section.bake()
	check("0 コマに戻すと止まった絵（動きを外す）", not maker.draft.has("anim") and not maker.draft.look.has("glow_frames"))
	maker.look_section.close()
	maker.look_section.set_glow_when("dark")
	check("光をいつ出すかを変えられる", maker.draft.look.glow_when == "dark")
	maker.look_section.remove()
	check("場面を外すと元の絵と足元に戻る", not maker.draft.has("look") and maker.draft.foot == [int(foot_before[0]), int(foot_before[1])] and String(maker.draft.image).ends_with("street_lamp.png"))
	await finish("物の見た目の場面")
