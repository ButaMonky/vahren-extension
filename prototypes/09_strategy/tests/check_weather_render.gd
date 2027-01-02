# 天候の復元と粒子の地表判定。画面を開かず実行できる。
extends SceneTree

const Catalog := preload("res://scripts/weather_catalog.gd")
const Picker := preload("res://scripts/field_environment_picker.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var failed := 0
var checks := 0

# テストの失敗をプロセスの終了コードへ渡す。
func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failed += 1


# 全天候について選択、地図設定優先、台本の互換性を確認する。
func _initialize() -> void:
	var menu := Picker.new()
	var rules = JSON.parse_string(FileAccess.get_file_as_string("res://data/strategy/rules.json"))
	var sim := Sim.new()
	_check(Catalog.IDS.size()==29 and Catalog.CLOUD.size()==Catalog.IDS.size(),"天候数と雲量")
	for id in Catalog.IDS:
		menu.restore({"weather":id,"initial_light":"morning","fog_density":1.35})
		var stage := {}
		var saved := {}
		menu.apply_to(stage,saved)
		_check(stage.weather==id and stage.initial_light=="morning" and is_equal_approx(stage.fog_density,1.35),id)
		_check(rules.weathers.has(id) and Catalog.NAMES.has(id),id+" 定義")
		sim.weather.setup(id)
		sim.weather.change("clear",30)
		sim.weather.step(30)
		_check(sim.weather.kind=="clear",id+" 移行")
	menu.restore({})
	var blank := {}
	menu.apply_to(blank,{})
	_check(not blank.has("weather"),"地図の設定")
	menu.restore({"weather":""})
	var disabled := {"weather":"rain"}
	var remembered := {}
	menu.apply_to(disabled,remembered)
	_check(disabled.weather=="" and remembered.environment.weather=="","天気なしで地図の雨を解除")
	menu.restore(remembered.environment)
	_check(menu.weather.get_item_metadata(menu.weather.selected)=="none","天気なしの再選択")
	menu.free()
	if ClassDB.class_exists("WeatherField"):
		var field = ClassDB.instantiate("WeatherField")
		_check_materials(field)
		field.prepare(2,PackedInt32Array([1,0]),PackedInt32Array([19,0]),PackedByteArray(),PackedInt32Array([1,44]))
		_check(field.top_at(0)==20 and field.top_at(1)==44,"橋と屋根")
		for id in ["rain","snow","storm"]:
			var old = JSON.parse_string(FileAccess.get_file_as_string("res://data/gimmicks/weather_%s.json"%id))
			sim.weather.setup(id)
			var script = preload("res://scripts/gimmick_view.gd")
			_check(script.native_precipitation(old,id),id+" 標準降水")
			_check(not script.native_precipitation(old,"clear"),id+" 天気の指定なし")
			old.name = "独自演出"
			_check(not script.native_precipitation(old,id),id+" 独自演出")
	if DisplayServer.get_name()!="headless" and ClassDB.class_exists("WeatherField"):
		await _sky_test()
	print("WEATHER ",checks," FAILED ",failed)
	quit(int(failed!=0))

# 表示領域を移動しても空の帯だけは同じ位置に残り、時刻とともに動く。
func _sky_test() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(320,180)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var rect := ColorRect.new()
	rect.size = Vector2(vp.size)
	var mat := ShaderMaterial.new()
	rect.material = mat
	mat.shader = preload("res://shaders/ex_sky.gdshader")
	var field = ClassDB.instantiate("WeatherField")
	# 限定ビルドでも粒子を転送でき、無効な範囲では前フレームを残さない。
	var view = preload("res://scripts/battle_view.gd").new()
	var mm: MultiMesh = view._make_multimesh(8192)
	view.free()
	var cells := PackedInt32Array()
	cells.resize(128*128)
	field.prepare(128,cells,cells,PackedByteArray(),PackedInt32Array())
	var tile := Vector4(16,8,2,16)
	var rain := Vector4(Catalog.IDS.find("rain"),1,0.5,1)
	var count: int = field.emit_field(mm,Rect2(-480,256,960,540),tile,rain,3.)
	_check(count>0 and count<=8192 and mm.get_buffer().size()==8192*16,"粒子バッファ")
	_check(RenderingServer.multimesh_get_visible_instances(mm.get_rid())==count,"雨粒を一括送信")
	field.emit_field(mm,Rect2(),tile,rain,3.)
	_check(RenderingServer.multimesh_get_visible_instances(mm.get_rid())==0,"領域外で消える")
	var clouds := Image.create_from_data(256,256,false,Image.FORMAT_R8,field.clouds())
	mat.set_shader_parameter("clouds",ImageTexture.create_from_image(clouds))
	vp.add_child(rect)
	var first := PackedByteArray()
	var id := Catalog.IDS.find("aurora")
	for area in [Vector4(0,0,960,540),Vector4(287,192,960,540),Vector4(-305,138,600,338)]:
		mat.set_shader_parameter("params",Vector4(5,id,1,3))
		mat.set_shader_parameter("reduced_area",area)
		await RenderingServer.frame_post_draw
		var pixels := vp.get_texture().get_image().get_data()
		if first.is_empty(): first = pixels
		else: _check(first==pixels,"空の帯の移動・拡大")
	mat.set_shader_parameter("params",Vector4(6,id,1,3))
	await RenderingServer.frame_post_draw
	_check(first!=vp.get_texture().get_image().get_data(),"オーロラの時間変化")
	vp.queue_free()


class TestLayers:
	var layer_liquid := [false,true]
	func layer_of(key: String) -> int:
		return 1 if key == "river" else 0


func _check_materials(field) -> void:
	var ids := PackedInt32Array([1,1,-1,4,2,1])
	_check(field.used_materials(ids,4)==PackedByteArray([0,1,1,0]),"地形番号の重複・範囲外")
	_check(field.used_materials(ids,0).is_empty(),"空の素材一覧")
	var scene = preload("res://scripts/weather_scene.gd").new()
	scene.field = field
	scene.view = {"ts":TestLayers.new(),"sim":{"_terrain_ids":["road","river","stone","unused"],"_selected":ids}}
	var m := {"terrain_defs":{"road":{},"river":{},"stone":{"reflection":"ice"},"unused":{}},
		"heights":PackedInt32Array([0,1,2,3,4,5]),"obj_walk":PackedByteArray([0,0,0,0,0,1]),
		"obj_add":PackedInt32Array([0,0,0,0,0,0]),"void_cells":PackedByteArray(),
		"terrain":["river","river","road","road","stone","river"],"cover":{}}
	_check(scene._impact_cells(m)==PackedByteArray([1,0,1,1,0,2,0,3,4,4,5,5]),"水面だけに波紋、氷と橋を区別")
	m.terrain_defs.river.reflection = "mirror"
	scene.view.sim._selected[0] = 0
	m.terrain_defs.road.tags = ["水"]
	var expected := PackedByteArray([1,0,0,1,0,2,0,3,4,4,5,5])
	_check(scene._impact_cells(m)==expected,"地形の切替・同じ素材の設定変更")
	scene.view.sim._selected = PackedInt32Array([0])
	m.terrain = ["road","river","river","river","stone","river"]
	_check(scene._impact_cells(m)==expected,"地形番号不足時の従来処理")
	scene.drops.free()
	scene.free()
