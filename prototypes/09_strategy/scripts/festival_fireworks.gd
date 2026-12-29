# 双葉川大橋の打上げ。発射時の位置を保持し、発射済みの玉は筒が壊れても開く。
# 玉ごとに一つのメッシュを使い、粒ごとの毎フレームの更新を避ける。
extends Node2D

const Shapes = preload("res://scripts/fireworks_data.gd")
const Glow = preload("res://shaders/festival_fireworks.gdshader")
const PERIOD := 25.0
const COLORS := [
	["ff2057","ffd871","69ffff"], ["39eaff","b864ff","fff1ab"],
	["ffbd41","ff8142","fff4c0"], ["ff57bf","8f72ff","ffdf82"],
	["58ffbf","09acff","fff1be"], ["ffc648","ff3070","9b82ff"]
]
# 発射時刻・筒・花形・色・半径・打ち上げの横ずれ・高さ
const SCORE := [
	[0.0, 0, 0, 0, 155, -5, 260],
	[1.85, 1, 1, 1, 129, 40, 239],
	[3.55, 2, 3, 4, 103, -32, 231], [3.92, 3, 3, 3, 108, 24, 260],
	[5.62, 0, 2, 2, 185, 0, 306],
	[8.45, 1, 4, 3, 171, 38, 278],
	[10.12, 3, 0, 1, 130, 0, 225], [10.39, 2, 5, 5, 136, 35, 268],
	[12.32, 0, 5, 4, 172, 26, 255],
	[14.1, 2, 1, 0, 116, 0, 193], [14.26, 3, 1, 4, 119, -14, 225],
	[15.55, 1, 2, 2, 163, 20, 305],
	[18.0, 2, 3, 1, 104, -21, 169], [18.18, 1, 3, 0, 104, 4, 190],
	[18.36, 0, 3, 3, 104, 0, 204], [18.54, 3, 3, 4, 104, 0, 226],
	[19.58, 3, 0, 0, 146, 8, 290], [19.72, 2, 0, 1, 149, -16, 293],
	[20.04, 1, 5, 3, 116, 34, 176],
	[20.9, 0, 2, 2, 203, -28, 327], [21.28, 3, 2, 2, 122, 12, 250],
	[21.4, 2, 2, 2, 131, -18, 245]
]
const LOCATIONS := [Vector2i(150,128),Vector2i(155,145),Vector2i(151,151),Vector2i(156,119)]
var area := Rect2(-1e7,-1e7,2e7,2e7)
var _airborne := {}
var sites := {}
var _pool := {}
var _forms := {}
var _time := 0.0
var _wind := 0.0


static func is_site(ob: Dictionary) -> bool:
	return launcher(str(ob.id)) and Vector2i(ob.x,ob.y) in LOCATIONS


static func launcher(id: String) -> bool:
	return id == "fest_tubes_0" or id == "fest_launchrack_0"


static func placeholder(id: String) -> bool:
	return id in ["summer_bloom_0", "summer_bloom_1", "summer_bloom_2"]


func register_site(ob: Dictionary, point: Vector2) -> void:
	var slot := LOCATIONS.find(Vector2i(ob.x, ob.y))
	if slot >= 0 and launcher(str(ob.id)) and ob.get("state","") not in ["broken","burning"]:
		sites[slot] = [ob,point,ob.id]


# 頂点は星の方向を持つ。UVで軌跡の位置と幅、または光点の四隅を表す。
class ShapeBuilder:
	var pos := PackedVector2Array()
	var uv := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func strip(d: Vector2, color: Color, steps: int) -> void:
		var n := steps if steps > 0 else 1
		for j in n + 1:
			var i := pos.size()
			var f := float(j) / n if steps > 0 else 2.0 + 2.0*j
			pos.append(d)
			pos.append(d)
			uv.append(Vector2(f,-1))
			uv.append(Vector2(f,1))
			colors.append(color)
			colors.append(color)
			if j > 0:
				indices.append_array(PackedInt32Array([i-2,i-1,i,i,i-1,i+1]))

	func build(pattern: int) -> ArrayMesh:
		strip(Vector2.ZERO, Color(0,0,2.0/3.0), 0)
		strip(Vector2.ZERO, Color(0,0,1.0/3.0), 16)
		strip(Vector2.ZERO, Color(0,0,1.0/3.0), 0)
		for v: Vector4 in Shapes.PATTERNS[pattern]:
			var d := Vector2(v.x, v.y)
			var color := Color(v.w,v.z/3.0,0)
			strip(d,color,12 if pattern == 2 else 5)
			strip(d,color,0)
			if pattern == 2 or v.w < 0.62:
				strip(d,Color(v.w,v.z/3.0,1.0),0)
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = pos
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = uv
		data[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		result.custom_aabb = AABB(Vector3(-400,-380,-1), Vector3(800,970,2))
		return result


func _launch(i: int, cue: Array) -> void:
	var site: Array = sites.get(cue[1], [])
	if site.is_empty(): return
	var ob: Dictionary = site[0]
	if ob.get("stopped",false) or ob.id != site[2] or ob.get("state","") in ["broken","burning"]: return
	_airborne[i] = site[1]


func _show_shell(i: int, cue: Array, center: Vector2, rise: Vector2) -> MeshInstance2D:
	var pattern: int = cue[2]
	if not _forms.has(pattern):
		_forms[pattern] = ShapeBuilder.new().build(pattern)
	var shell: MeshInstance2D = _pool.get(i)
	if shell == null:
		shell = MeshInstance2D.new()
		shell.mesh = _forms[pattern]
		var mat := ShaderMaterial.new()
		mat.shader = Glow
		mat.set_shader_parameter("shape",float(pattern))
		mat.set_shader_parameter("radius",float(cue[4]))
		var colors: Array = COLORS[cue[3]]
		for j in 3:
			mat.set_shader_parameter(["outer","inner","core"][j],Color(colors[j]))
		shell.material = mat
		_pool[i] = shell
		add_child(shell)
	shell.position = center
	shell.material.set_shader_parameter("ascent",-rise)
	shell.visible = true
	return shell


func advance(delta: float, wind: float) -> void:
	if (delta <= 0.0 and _time == 0.0) or (sites.is_empty() and _airborne.is_empty()): return
	var previous := _time
	_time += delta
	_wind = lerpf(_wind,clampf(wind,-1.0,1.0),1.0-exp(-delta/0.7))
	for i in SCORE.size():
		var cue: Array = SCORE[i]
		var elapsed := fposmod(_time - float(cue[0]) + 0.000001,PERIOD)
		var life := 3.95 if cue[2] == 2 else 2.95
		var cycle := floori((_time + 0.000001 - float(cue[0])) / PERIOD)
		var last := -1 if previous == 0.0 else floori((previous + 0.000001 - float(cue[0])) / PERIOD)
		if elapsed >= life or cycle > last:
			_airborne.erase(i)
			if _pool.has(i): _pool[i].visible = false
			if elapsed < life: _launch(i,cue)
		if not _airborne.has(i): continue
		var rise := Vector2(cue[5], -cue[6])
		var center: Vector2 = _airborne[i] + rise
		var r := float(cue[4])
		var bounds := Rect2(center - Vector2(r+100,r+50),Vector2(2*r+200,r+100+maxf(-rise.y,r*2.5)))
		if not area.intersects(bounds):
			if _pool.has(i): _pool[i].visible = false
			continue
		var shell := _show_shell(i,cue,center,rise)
		shell.material.set_shader_parameter("age",elapsed-1.0)
		shell.material.set_shader_parameter("drift",Vector2(_wind*12.0,0))
