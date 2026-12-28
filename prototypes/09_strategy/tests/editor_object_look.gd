# 物の見た目の場面（object_look.gd・object_maker_look.gd）：カットエディターで開く・図形を加算で重ねる・保存して物の絵と光の絵にする・
# 足元の点・素材の読み込み・戦闘で光の絵を足し算の層に描く・場面を外す。
extends "res://tests/editor_split_overlays.gd"

const Look := preload("res://scripts/object_look.gd")
const Library := preload("res://scripts/library.gd")
const ObjectStates := preload("res://scripts/object_states.gd")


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
	# 場面より前から動きのある物：止まった絵に焼くと前の動きを外し、場面を外すと戻す
	maker.draft["anim"] = "old_loop"
	maker.look_section.frames_box.value = 0
	await maker.look_section.bake()
	check("前の動きがあっても、止まった絵に焼くと動きを外す", not maker.draft.has("anim") and maker.draft.look.get("base_anim") == "old_loop")
	maker.look_section.close()
	maker.look_section.set_glow_when("dark")
	check("光をいつ出すかを変えられる", maker.draft.look.glow_when == "dark")
	maker.look_section.remove()
	check("場面を外すと元の絵と足元に戻る", not maker.draft.has("look") and maker.draft.foot == [int(foot_before[0]), int(foot_before[1])] and String(maker.draft.image).ends_with("street_lamp.png"))
	check("場面を外すと前の動きに戻る", maker.draft.get("anim") == "old_loop")
	maker.draft.erase("anim")
	# 向き・状態ごとの場面：壊れた姿の場面を作ると、状態の絵（states.broken）に焼く
	maker.draft["hp"] = 10
	maker.draft["directional"] = true
	maker._changed("hp")
	maker.look_section.variant = "state:broken"
	maker._show_record()
	await settle()
	var pick: OptionButton = maker.find_child("ObjectMakerLookVariant", true, false)
	check("どの姿の場面かを選べる（ふだん・向き 3・状態 2）", pick != null and pick.item_count == 6)
	check("壊れた姿の場面を開ける", maker.look_section.open())
	await settle()
	var vb = maker.look_section.board
	vb._add_at_layer("figure", 2, 0.0)
	await settle()
	var vc: Dictionary = vb.shot.tracks.filter(func(t): return t.id != Look.BASE_ID)[0]
	vc["blend"] = "add"
	vc.properties["figure_size"] = 10.0
	var okv: bool = await maker.look_section.bake()
	var st_img := String(maker.draft.get("states", {}).get("broken", {}).get("image", ""))
	check("壊れた姿の絵に焼く", okv and st_img.ends_with("street_lamp_state_broken_look.png") and maker.draft.get("look_variants", {}).has("state:broken"))
	check("ふだんの絵はそのまま", String(maker.draft.image).ends_with("street_lamp.png"))
	maker.look_section.close()
	# 向きの場面
	maker.look_section.variant = "dir:2"
	maker._show_record()
	await settle()
	check("向き 2 の場面を開ける", maker.look_section.open())
	await settle()
	var okd: bool = await maker.look_section.bake()
	check("向き 2 の絵に焼く", okd and String(maker.draft.get("dirs", {}).get("2", {}).get("image", "")).ends_with("street_lamp_dir_2_look.png"))
	# 向き 2 の場面を 3 コマの動きにする：その向きの動き（dirs.2.anim）と光の絵のコマ
	maker.look_section.open()
	await settle()
	var db = maker.look_section.board
	db._add_at_layer("figure", 2, 0.0)
	await settle()
	var dc: Dictionary = db.shot.tracks.filter(func(t): return t.id != Look.BASE_ID)[0]
	dc["blend"] = "add"
	dc.properties["figure_size"] = 8.0
	maker.look_section.frames_box.value = 3
	var okm: bool = await maker.look_section.bake()
	var lib_m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	var dseq: Array = lib_m.get("anims", {}).get("street_lamp_dir_2_look", {}).get("sequence", [])
	check("向き 2 の動きを台帳に書き、向きの動きにする", okm and dseq.size() == 3 and maker.draft.dirs["2"].get("anim") == "street_lamp_dir_2_look")
	check("向き 2 の光の絵のコマ", (maker.draft.look_variants["dir:2"].get("glow_frames", []) as Array).size() == 3)
	check("ふだんの動きはそのまま", not maker.draft.has("anim"))
	check("向き 2 の動きを選ぶ", ObjectStates.anim_for(maker.draft, "normal", 2) == "street_lamp_dir_2_look" and ObjectStates.anim_for(maker.draft, "normal", 1) == "" and ObjectStates.anim_for(maker.draft, "broken", 2) == "")
	maker.look_section.close()
	check("保存できる（向き・状態）", maker.save_current())
	var saved3: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	var def3: Dictionary = (saved3.objects.street_lamp as Dictionary).duplicate(true)
	Library.prepare_def(def3, "street_lamp", "共通", null, lib)
	check("読み込むと壊れた姿の光の絵がある", def3.get("_glow_variants", {}).get("state:broken") is Image)
	check("壊れた物は壊れた姿の光、燃え尽きても同じ", Look.glow_key(def3, "broken", 0, false) == "state:broken" and Look.glow_key(def3, "burnt", 0, false) == "state:broken")
	check("向き 2 の物は向き 2 の光（コマあり）", Look.glow_key(def3, "normal", 2, true) == "dir:2" and (def3.get("_glow_variant_frames", {}).get("dir:2", []) as Array).size() == 3)
	# 止まった絵に戻すと、向きの動きを外す
	maker.look_section.variant = "dir:2"
	maker.look_section.open()
	await settle()
	maker.look_section.frames_box.value = 0
	await maker.look_section.bake()
	maker.look_section.close()
	check("0 コマに戻すと向きの動きを外す", not maker.draft.dirs["2"].has("anim") and not maker.draft.look_variants["dir:2"].has("glow_frames"))
	check("向き 1（向きの絵なし）はふだんの光", Look.glow_key(def3, "normal", 1, false) == ("normal" if def3.get("_glow_img") is Image else ""))
	maker.look_section.variant = "state:broken"
	maker.look_section.remove()
	check("壊れた姿の場面を外すと、状態の絵も消える", not maker.draft.get("states", {}).get("broken", {}).has("image") and not maker.draft.get("look_variants", {}).has("state:broken"))
	await finish("物の見た目の場面")
