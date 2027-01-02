# 地図端・段差・足場の追加と撤去。従来の各頂点と実際に転送する配列を照合する。
# -- --bench で同一起動内の新旧時間も出す。旧DLLでは -- --legacy を指定。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const View := preload("res://scripts/battle_view.gd")
const Renderer := preload("res://scripts/slope_renderer.gd")


func reference(native, m, r: Rect2i) -> PackedFloat32Array:
	var data: PackedFloat32Array = native.corners_rect(r)
	var k := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i: int = y * m.width + x
			if m.obj_add[i] > 0:
				var top := float(m.surface_at(i))
				for j in 4:
					data[k + j] = top
			k += 4
	return data


func _initialize() -> void:
	var view := View.new()
	var m := Map.new()
	m.width = 128
	m.height = 96
	var count: int = m.width * m.height
	var layers := PackedInt32Array()
	var edges := PackedByteArray()
	layers.resize(count)
	edges.resize(count)
	for i in count:
		m.heights.append((i * 17) % 31)
		m.obj_add.append(6 if i % 7 == 0 else 0)
	var tiles := []
	for bits in 16:
		var tile := PackedByteArray()
		tile.resize(32 * 16 * 4)
		tiles.append(tile)
	var native = ClassDB.instantiate("TerrainNative")
	native.setup(m.width, m.height, 32, 16, 2.0, 6, 6, m.heights, layers, edges, PackedByteArray([0]), tiles)
	view.sim = {"map": m}
	view.renderer = Renderer.new()
	view.renderer.native = native
	view._terrain_windowed = true
	var full := Rect2i(0, 0, m.width, m.height)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3280
	var batch = ClassDB.instantiate("SpriteBatcher")
	var expected := reference(native, m, full)
	batch.set_ground(m.width, m.height, expected)
	var fast: bool = native.has_method(&"walk_corners_rect")
	var errors := int(fast == OS.get_cmdline_user_args().has("--legacy"))
	for trial in 512:
		var x := rng.randi_range(0, m.width - 1)
		var y := rng.randi_range(0, m.height - 1)
		var r := Rect2i(x, y, rng.randi_range(1, m.width - x), rng.randi_range(1, m.height - y))
		if trial % 4 == 0: r = Rect2i(m.width - 1, m.height - 1, 1, 1)
		if trial % 8 == 1: r = full
		var i: int = r.position.y * m.width + r.position.x
		m.obj_add[i] = [0, 48, -1, 1][(trial / 4) % 4]
		if trial % 16 == 2:
			m.heights[i] += 1
			native.update_cells(PackedInt32Array([i]), PackedInt32Array([m.heights[i]]), PackedInt32Array([0]), PackedByteArray([0]))
		var data := view.ground_corners(r)
		if data.to_byte_array() != reference(native, m, r).to_byte_array(): errors += 1
		batch.set_ground_rect(r.position.x, r.position.y, r.size.x, r.size.y, data)
	if fast:
		for bad in [Rect2i(), Rect2i(-1,0,1,1), Rect2i(0,0,129,1), Rect2i(1,0,2147483647,2)]:
			if not native.walk_corners_rect(bad, full.size, m.heights, m.obj_add).is_empty(): errors += 1
		if not native.walk_corners_rect(full, Vector2i(96,128), m.heights, m.obj_add).is_empty(): errors += 1
		if not native.walk_corners_rect(full, full.size, m.heights, PackedInt32Array()).is_empty(): errors += 1
	if OS.get_cmdline_user_args().has("--bench"):
		for side in [5, 20, 64, 96]:
			var rect := Rect2i(0, 0, side, side)
			for j in 32:
				var old := j % 4 in [0, 3]
				var t := Time.get_ticks_usec()
				var data := reference(native, m, rect) if old else view.ground_corners(rect)
				batch.set_ground_rect(0, 0, side, side, data)
				print("TRANSFER ", side, " ", old, " ", Time.get_ticks_usec() - t)
	m.obj_add.fill(0)
	if view.ground_corners(full) != reference(native, m, full): errors += 1
	m.obj_add.resize(count - 1)
	if not view.ground_corners(full).is_empty(): errors += 1
	view.free()
	print("GROUND3280 native=", fast, " failures=", errors)
	quit(int(errors != 0))
