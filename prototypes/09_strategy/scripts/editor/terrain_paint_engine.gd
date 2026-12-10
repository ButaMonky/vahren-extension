# 地形だけを塗る各道具で、まばら・塗る先・選択をそろえる。
# 書き込みは地図エディターに渡し、レイヤー、守り、履歴の扱いを共通にする。
extends RefCounted

const Maps := preload("gradient_maps.gd")
const Brush := preload("map_brush.gd")
const Paths := preload("path_model.gd")
var paint_target := preload("terrain_target.gd").new()
var _ground_fill := preload("ground_fill.gd").new()

var config: Dictionary = {"scatter": 100, "seed": 1, "accumulate": false, "target": "all",
	"ids": [], "fill": "selection", "gradient_shape": "linear", "gradient_map": 0,
	"dig_water": true, "dig_depth": 2}
var _pass := 0
var _seed := 1
var _last_seed := 1
var _elapsed := {}
var _stamp_source := Vector2i(-1,-1)
var _stamp_map: WeakRef
var _stamp_size := Vector2i.ZERO
var _stamp_ids: Array[String] = []
var _stamp_cover := {}
var _stamp_side := {}


# 同じ筆の中では種を固定し、重ね塗りを選んだときだけ次の筆の種を変える。
func begin() -> void:
	var base: int = config.get("seed", 1)
	if base != _last_seed or not config.get("accumulate", false): _pass = 0
	_seed = base + 104729 * _pass
	_last_seed = base
	if config.get("accumulate", false): _pass += 1
	_elapsed.clear()


# 整数座標と種から一定の値を作る。表示位置や走査順に依存しない。
static func _unit(cell: Vector2i, salt: int) -> float:
	return float(hash(Vector3i(cell.x, cell.y, salt)) & 0xffffffff) / 4294967296.0


# 地形のないレイヤーのマスも「未設定」として扱う。
func _terrain_at(ed, cell: Vector2i, merged: bool,channel := "") -> String:
	var terrain: String = paint_target.sample(ed,cell,merged,channel)
	return "unset" if terrain.is_empty() else terrain


# 上書きする地形は書き込み先レイヤーの値で判定する。
func _allowed(ed, cell: Vector2i,channel: String) -> bool:
	if not ed.map.in_bounds(cell): return false
	var target: String = config.get("target", "all")
	if target == "all": return true
	var before := _terrain_at(ed, cell, false,channel)
	match target:
		"unset": return before == "unset" or before.is_empty()
		"only": return before in config.get("ids", [])
		"except": return before not in config.get("ids", [])
	return true


# 両端の百分率は、乱数を計算せずに全部塗る／一つも塗らない。
func _write(ed, cell: Vector2i, terrain: String, coverage: float,erase := false,channel := "") -> void:
	if coverage <= 0.0: return
	if coverage < 1.0 and _unit(cell, _seed) >= coverage: return
	if channel.is_empty() and paint_target.top and paint_target.side and config.get("target","all")!="all":
		for key: String in [paint_target.top_channel(),"side"]:
			if _allowed(ed,cell,key): ed.paint_material(cell,terrain,erase,key)
	elif _allowed(ed,cell,channel):
		if ed.has_method("paint_material"): ed.paint_material(cell,terrain,erase,channel)
		else: ed.set_cell(cell,"unset" if erase else terrain,-1,-1)


# ブラシ・鉛筆・消しゴムは同じ座標には同じ散らばり方で描く。
func paint(ed, cells: Array[Vector2i], terrain: String,erase := false) -> void:
	var coverage := clampf(float(config.get("scatter", 100)) / 100.0, 0.0, 1.0)
	for cell in cells: _write(ed, cell, terrain, coverage,erase)


# 0.1秒を一噴射として、そのマスに滞在した時間から累積の被覆率を求める。
func airbrush(ed, cells: Array[Vector2i], terrain: String, delta: float) -> void:
	var coverage := clampf(float(config.get("scatter", 100)) / 100.0, 0.0, 1.0)
	if coverage <= 0 or delta <= 0: return
	for cell in cells:
		var seconds: float = _elapsed.get(cell, 0.0) + delta
		_elapsed[cell] = seconds
		_write(ed, cell, terrain, 1.0 - pow(1.0 - coverage, seconds * 10.0))


# 全面塗りつぶしのときだけ、確定時にまとめて表示・履歴を更新する。
func finish_fill(ed, label: String) -> bool:
	return _ground_fill.finish(ed, label)


# 選択内の全マス、またはTASK-101と同じ条件で開始位置につながる所を塗る。
func fill(ed, start: Vector2i, terrain: String) -> void:
	if not ed.map.in_bounds(start): return
	if config.get("fill", "selection") == "selection" and config.get("target", "all") == "all" and config.get("scatter", 100) >= 100:
		if paint_target.top and not paint_target.cover and not paint_target.side and _ground_fill.begin(ed, terrain): return
	var similar: EditorSelectionMask
	if config.get("fill", "selection") == "similar":
		similar = ed.selection_ui.range_result(ed, start, true)
	var region := _paint_bounds(ed)
	if similar != null: region = region.intersection(similar.bounds())
	var coverage := clampf(float(config.get("scatter", 100)) / 100.0, 0.0, 1.0)
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var cell := Vector2i(x,y)
			if similar == null or similar.value(cell) >= 0.5: _write(ed, cell, terrain, coverage)


# 選択が小さいときは、その外接矩形だけを走査する。
func _paint_bounds(ed) -> Rect2i:
	if ed.selection_mask.active: return ed.selection_mask.bounds()
	return Rect2i(0, 0, ed.map.width, ed.map.height)


# 勾配は前景と背景の混合比。どちらを描くかの種は、まばらの選別とは独立させる。
func gradient(ed, start: Vector2, end: Vector2, foreground: String, background: String,
		options: Dictionary = {}) -> void:
	if start.is_equal_approx(end): return
	var settings := config if options.is_empty() else options
	var table: PackedInt32Array = settings.get("gradient_heights", Maps.table(settings.get("gradient_map", 0)))
	var coverage := clampf(float(config.get("scatter", 100)) / 100.0, 0.0, 1.0)
	var region := _paint_bounds(ed)
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var cell := Vector2i(x,y)
			var t := Maps.fraction(Vector2(cell) + Vector2(0.5,0.5), start, end, settings)
			if not table.is_empty(): t = table[clampi(roundi(t * 256.0), 0, 256)] / 256.0
			var terrain := background if _unit(cell, _seed ^ 0x5b8d9f) < t else foreground
			_write(ed, cell, terrain, coverage)


# 複写元を決めた時点の地形を保存する。複写元と塗る先が重なっても変形しない。
func set_stamp_source(ed, cell: Vector2i) -> void:
	if not ed.map.in_bounds(cell): return
	_stamp_source = cell
	_stamp_map = weakref(ed.map)
	_stamp_size = Vector2i(ed.map.width, ed.map.height)
	if ed.layer_stack.sample_merged or ed.layer_stack.layers.size() < 2:
		_stamp_ids = ed.map.terrain.duplicate()
		_stamp_cover=ed.map.cover.duplicate()
		_stamp_side=ed.map.side.duplicate()
	else:
		_stamp_ids.resize(_stamp_size.x * _stamp_size.y)
		_stamp_cover={}
		_stamp_side={}
		var stack = ed.layer_stack
		var layer: Dictionary = stack.layers[stack.selected]
		var bounds := Rect2i(Vector2i.ZERO,_stamp_size)
		stack.Surfaces.overlay(_stamp_cover,bounds,layer.cover,stack.area(layer),bounds)
		stack.Surfaces.overlay(_stamp_side,bounds,layer.side,stack.area(layer),bounds)
		for y in _stamp_size.y:
			for x in _stamp_size.x: _stamp_ids[y * _stamp_size.x + x] = _terrain_at(ed, Vector2i(x,y), false,"terrain")


# 筆の開始位置からの差を複写元に足し、地図内に収まる地形だけを書く。
func stamp(ed, cells: Array[Vector2i], anchor: Vector2i) -> void:
	if _stamp_map == null or _stamp_map.get_ref() != ed.map: return
	var coverage := clampf(float(config.get("scatter", 100)) / 100.0, 0.0, 1.0)
	var bounds := Rect2i(Vector2i.ZERO, _stamp_size)
	for cell in cells:
		var source := _stamp_source + cell - anchor
		if not bounds.has_point(source): continue
		var i := source.y * _stamp_size.x + source.x
		if paint_target.top:
			var id: String = _stamp_cover.get(i,"") if paint_target.cover else _stamp_ids[i]
			_write(ed,cell,id,coverage,id.is_empty(),paint_target.top_channel())
		if paint_target.side:
			var id: String = _stamp_side.get(i,"")
			_write(ed,cell,id,coverage,id.is_empty(),"side")


# 曲線に沿ったマスを筆の直径で太らせる。重ねた曲線や太い筆で同じマスを二度塗らない。
func path_cells(ed, lines: Array, diameter: int) -> Array[Vector2i]:
	var centers := {}
	var covered := {}
	for line: Dictionary in lines:
		if line.get("nodes", []).is_empty(): continue
		var points := Paths.curve(line).get_baked_points()
		if points.is_empty(): points.append(Paths.point(line.nodes[0]))
		for p: Vector2 in points:
			var center := Vector2i(p.floor())
			if centers.has(center): continue
			centers[center] = true
			for c in Brush.cells(center, maxi(1, diameter), ed.map): covered[c] = true
	var cells: Array[Vector2i] = []
	cells.assign(covered.keys())
	return ed.symmetry_cells(cells)

# パスをなぞる筆とその下見が同じマスを使う。
func stroke_path(ed, lines: Array, terrain: String, diameter: int,erase := false) -> void:
	paint(ed,path_cells(ed,lines,diameter),terrain,erase)
