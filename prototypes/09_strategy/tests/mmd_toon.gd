# MMD の段6：MMD の描き方（トゥーン・スフィア・輪郭・照り）。試験のモデルは自作の箱人形。
# 画面ありで動かす：xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --script res://tests/mmd_toon.gd
extends SceneTree

const Reader := preload("res://scripts/strategy/mmd/mmd_reader.gd")
const Model := preload("res://scripts/strategy/mmd/mmd_model.gd")
const PMX := "res://tests/data/mmd/box_doll.pmx"
const OUT := "user://mmd"
const BG := Color("#20242c")

var _passed := 0
var _failed := 0
var _vp: SubViewport
var _sun: DirectionalLight3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_vp = SubViewport.new()
	_vp.size = Vector2i(480, 640)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = BG
	_vp.add_child(env)
	_sun = DirectionalLight3D.new()
	_vp.add_child(_sun)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.75, 2.6)
	cam.fov = 40
	_vp.add_child(cam)
	cam.look_at(Vector3(0, 0.75, 0))

	var doll := _doll(Reader.load_file(PMX))
	var mat: ShaderMaterial = doll.mesh_instance.mesh.surface_get_material(0)
	_check(mat != null and mat.shader != null and mat.next_pass is ShaderMaterial, "MMD の描き方：トゥーンの材質と輪郭（次の描き方）")
	_check(mat.shader.code.contains("cull_disabled") and not mat.shader.code.contains("#define MMD_ALPHA"), "両面の材質は裏を消さない、不透明のまま")

	# トゥーン：光が正面からなら明るい。後ろからなら陰の色（真っ黒ではなく、階調の陰）。
	_sun.rotation = Vector3.ZERO  # -Z へ照らす＝カメラの側から人形へ
	_sun.rotation_degrees = Vector3(0, 0, 0)
	_sun.look_at_from_position(Vector3(0, 0, 5), Vector3.ZERO)
	var lit := await _shot()
	_sun.look_at_from_position(Vector3(0, 0, -5), Vector3.ZERO)
	var dark := await _shot()
	var p_lit := lit.get_pixel(240, 250)
	var p_dark := dark.get_pixel(240, 250)
	var ratio := p_dark.get_luminance() / maxf(p_lit.get_luminance(), 0.001)
	_check(ratio > 0.65 and ratio < 0.92, "トゥーン：陰は階調の色で、光の当たる所の 8 割ほど（%.2f）" % ratio)
	_sun.look_at_from_position(Vector3(0, 0, 5), Vector3.ZERO)

	# 輪郭：体のふちの外側に輪郭の色（暗い紫）の線。輪郭を切ると無い。
	var row := 250
	var edge_px := _edge_count(lit, row)
	var no_edge_doll := _doll(Reader.load_file(PMX), false)
	doll.visible = false
	var plain := await _shot()
	_check(edge_px >= 2 and _edge_count(plain, row) == 0, "輪郭：ふちの外に線が出る（%d 画素）、切ると出ない" % edge_px)
	no_edge_doll.queue_free()
	doll.visible = true

	# スフィア（加算）：白いスフィアを足すと明るくなる。
	var data := Reader.load_file(PMX)
	data.textures.append("box_sphere.png")
	data.materials[0].sphere = data.textures.size() - 1
	data.materials[0].sphere_mode = 2
	doll.visible = false
	var shiny := _doll(data)
	var bright := await _shot()
	_check(bright.get_pixel(240, 250).get_luminance() > p_lit.get_luminance() + 0.05, "スフィア（加算）：真ん中が明るくなる（%.2f → %.2f）" % [p_lit.get_luminance(), bright.get_pixel(240, 250).get_luminance()])
	bright.save_png(OUT.path_join("box_doll_sphere.png"))
	shiny.queue_free()
	doll.visible = true

	# 照り（スペキュラ）：材質の照りの色と強さを渡す。
	_check((mat.get_shader_parameter("specular_color") as Color).is_equal_approx(Color(0.2, 0.2, 0.2)) and is_equal_approx(mat.get_shader_parameter("specular_power"), 10.0), "照り：材質の照りの色と強さ")
	# 材質の表情もトゥーンの材質に効く。
	doll.set_morph("目の色", 1.0)
	var eye: ShaderMaterial = doll._materials[2]
	_check((eye.get_shader_parameter("diffuse") as Color).g < 0.01, "材質の表情：トゥーンの材質の色に掛かる")
	doll.set_morph("目の色", 0.0)
	# 半透明の材質：混ぜて描く形（MMD_ALPHA）に変わり、材質の順で描く。
	var clear := Reader.load_file(PMX)
	clear.materials[1].diffuse.a = 0.5
	var ghost := _doll(clear)
	var face_mat: ShaderMaterial = ghost.mesh_instance.mesh.surface_get_material(1)
	_check(face_mat.shader.code.contains("#define MMD_ALPHA") and face_mat.render_priority == 1 - 128, "半透明の材質は混ぜて描き、材質の番号の順に重ねる")
	ghost.queue_free()
	var white: Image = Model.shared_toon(-1).get_image()
	var toon0: Image = Model.shared_toon(0).get_image()
	_check(white.get_pixel(0, 63).is_equal_approx(Color.WHITE) and toon0.get_pixel(0, 0).is_equal_approx(Color.WHITE) and toon0.get_pixel(0, 63).r < 0.85, "共有トゥーン：上は白、下は陰の色（トゥーンなしは全部白）")
	lit.save_png(OUT.path_join("box_doll_toon.png"))
	dark.save_png(OUT.path_join("box_doll_toon_dark.png"))
	print("MMD の描き方　成功 %d、失敗 %d" % [_passed, _failed])
	await process_frame
	quit(0 if _failed == 0 else 1)


func _doll(data: Dictionary, with_edges := true) -> Node3D:
	data.path = ProjectSettings.globalize_path(PMX)
	var doll: Node3D = Model.new()
	doll.edges = with_edges
	doll.build(data)
	_vp.add_child(doll)
	return doll


func _shot() -> Image:
	for i in 4:
		await process_frame
	return _vp.get_texture().get_image()


# 行 row で、背景から体へ入る境目の手前に、輪郭の暗い色の画素がいくつあるか。
func _edge_count(image: Image, row: int) -> int:
	var n := 0
	for x in range(1, image.get_width()):
		var c := image.get_pixel(x, row)
		if c.get_luminance() < BG.get_luminance() - 0.03 and c.b > c.g:
			n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		print("  NG  ", label)
	return ok
