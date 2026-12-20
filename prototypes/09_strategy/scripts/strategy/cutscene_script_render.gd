# スクリプト制御の「描き手」（#2673 段階2b）。
# Lua の文は絵を作らず、「描く命令の並び（描画リスト）」を返すだけ。この部品は、その並びを実際に描く形へ直す。
# 部品ごとに分けてあるので、後の小段（drawpoly・仮想バッファなど）は該当の部品を足す・差し替えるだけで済む。
#   1. make_stage     … 描画リストから、物のフィルタ効果の並びに入れる1つの段を作る（画面なし・計算だけ）。
#   2. places_of      … draw 1回ごとの「位置・拡大・傾き・不透明度」を、呼んだ時の値の差まで含めて1つにまとめる。
#   3. tilt_matrix    … X軸・Y軸の回転を、今の物（Cuts.standard_matrix）と同じ式の行列にする。
#   4. pieces         … 段の中身を、描画面の上の四角（絵の貼り先）の並びにする。描くのは cutscene_scene_pieces.gd。
#   5. blend_key      … スクリプトの合成モードの名前を、物の出力が持つ5種の名前に直す。
#   6. poly_batches   … drawpoly（段階2c）の頂点を、遠近・格子の分割・裏面の判定をして三角形の束（まとまり）にする。
#   7. Drawer         … 4 と 6 の結果を実際に描く部品（Control）。サンプラーごとに別の描き先を持つ。
# 今は子画面（SubViewport）をこの部品では作らない（段そのものがフィルタ効果の描画面を1枚使う）。
# 描き手の部品（Drawer とその子）は、段の子画面の中の普通のノードなので、段が作り直されたとき一緒に捨てられる。
# 仮想バッファなど自前の子画面が要るようになったら、ここに release() を足して、段が作り直されたときに捨てる。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")

# フィルタ効果の並びに入る段の名前（以前の「スクリプト制御(写し)」の置き換え）。
const TITLE := "スクリプト制御(描画)"
# 奥行きで小さく見せる強さ。今の物の Z と同じ（Cuts.STANDARD_DEPTH_FOCUS）。
const FOCUS := 1024.0
# 面の幅がほぼ 0 になった（真横から見た）ときは描かない。
const FLAT_LIMIT := 1e-6
# 物の出力が持つ合成モード（Cuts.LAYER_BLENDS の鍵）。ここに無いスクリプトの合成モードは「通常」で代用する（おおよそ）。
const OUTPUT_BLENDS := {"add": "add", "sub": "subtract", "mul": "multiply", "screen": "screen"}
# drawpoly の上限（仕様書 3.3）。分割後の三角形の合計。
const TRIANGLE_LIMIT := 131072
# 四角形を格子に分ける数（奥行きが違うとき）と、三角形を段に分ける数。
const QUAD_GRID := 8
const TRIANGLE_STEPS := 4
# サンプラー名 → シェーダーの番号。知らない名前は clamp（drawpoly の既定）。
const SAMPLER_MODES := {"clip": 0, "clamp": 1, "loop": 2, "mirror": 3, "dot": 4}
const DrawShader := preload("res://shaders/cutscene_script_draw.gdshader")
const NUMBER_KEYS := ["ox", "oy", "oz", "zoom", "alpha", "rx", "ry", "rz"]


# ---- 1. 段を作る ----
# result は ScriptControl.run の結果（_finish_list を通った後）。scale は最後に決まった物の拡大率。
# frm に描いていない文（draw_state が偽）は、元の物をそのまま出すので段を作らず、空の辞書を返す。
# depth は物の Z（drawpoly の遠近の元になる）。
static func make_stage(result: Dictionary, scale: float, depth := 0.0) -> Dictionary:
	if not bool(result.get("draw_state", false)):
		return {}
	return {"kind": Filters.EFFECT, "enabled": true, "filter_name": TITLE, "filter_options": {}, "properties": {},
		"script_draw": {"places": places_of(result.get("list", [])), "polys": polys_of(result.get("list", [])),
			"depth": depth, "scale": maxf(scale, 1e-3),
			"effect_all": bool(result.get("effect_all", false)), "blend": str(result.get("blend", "none"))}}


# ---- 2. draw 1回ごとの値をまとめる ----
# 返す形：1回につき {ox, oy, oz, zoom, alpha, rx, ry, rz, billboard}（位置は画面の画素、角度は度）。
# 呼んだ時の obj の値と最後の値の差 d を、引数 v に足す（zoom・alpha は掛ける）。frm に描く draw だけを入れる。
static func places_of(list: Array) -> Array:
	var places := []
	for op: Variant in list:
		if not op is Dictionary or str(op.get("op")) != "draw" or str(op.get("to", "frm")) != "frm":
			continue
		var v: Array = op.get("v", [])
		var d: Dictionary = op.get("d", {})
		if v.size() < 8:
			continue
		var place := {"billboard": int(op.get("billboard", 0))}
		for i in NUMBER_KEYS.size():
			var key: String = NUMBER_KEYS[i]
			var given := float(v[i])
			var shift := float(d.get(key, 1.0 if key == "zoom" or key == "alpha" else 0.0))
			place[key] = given * shift if key == "zoom" or key == "alpha" else given + shift
		places.append(place)
	return places


# frm に描く drawpoly の命令だけを、段に入れる形にする（頂点の数は上限で制限済み）。
static func polys_of(list: Array) -> Array:
	var polys := []
	for op: Variant in list:
		if op is Dictionary and str(op.get("op")) == "poly" and str(op.get("to", "frm")) == "frm":
			polys.append(op)
	return polys


# ---- 3. X軸・Y軸の回転 ----
# 遠近なしで正面から見た写し方（Cuts.standard_matrix の tilt と同じ式、中心の奥行きは使わない）。
static func tilt_matrix(rx_degrees: float, ry_degrees: float) -> Transform2D:
	var a := deg_to_rad(rx_degrees)
	var b := deg_to_rad(ry_degrees)
	return Transform2D(Vector2(cos(b), 0.0), Vector2(sin(a) * sin(b), cos(a)), Vector2.ZERO)


# カメラの方向を向く（billboard）：今のカメラは正面で固定なので、1 は Y軸、2 は X・Y軸、3 は X・Y・Z軸の回転を消す。
static func facing(place: Dictionary) -> Dictionary:
	var angles := {"rx": float(place.rx), "ry": float(place.ry), "rz": float(place.rz)}
	var mode := int(place.get("billboard", 0))
	if mode >= 1:
		angles.ry = 0.0
	if mode >= 2:
		angles.rx = 0.0
	if mode >= 3:
		angles.rz = 0.0
	return angles


# ---- 4. 描画面の四角にする ----
# basis は物の画素（中心が原点）→描画面の画素。surface は描画面の大きさ。rect は物の画像の範囲（物の画素、drawpoly 用）。
# 写しは物の中心の回りで拡大・回転して置くので、描画面の四隅を物の画素に戻してから動かし、また basis で写す。
static func pieces(item: Dictionary, basis: Transform2D, surface: Vector2, rect := Rect2()) -> Array:
	var data: Variant = item.get("script_draw")
	if not data is Dictionary:
		return []
	var zoom := maxf(float(data.get("scale", 1.0)), 1e-3)
	var back := basis.affine_inverse()
	var corners := [Vector2.ZERO, Vector2(surface.x, 0.0), surface, Vector2(0.0, surface.y)]
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var result := []
	var places: Array = data.get("places", [])
	# 奥にある（Z の大きい）写しから描く。
	var order := range(places.size())
	order.sort_custom(func(a: int, b: int) -> bool: return float(places[a].oz) > float(places[b].oz))
	for index: int in order:
		var place: Dictionary = places[index]
		var depth := FOCUS + float(place.oz) / zoom
		if depth <= 1.0:
			continue
		var near := FOCUS / depth
		var angles := facing(place)
		var tilt := tilt_matrix(angles.rx, angles.ry)
		if absf(tilt.determinant()) < FLAT_LIMIT:
			continue
		var at := Vector2(float(place.ox), float(place.oy)) / zoom * near
		var move := Transform2D(deg_to_rad(angles.rz), Vector2.ZERO) * tilt \
			* Transform2D(0.0, Vector2.ONE * near * maxf(float(place.zoom), 0.0), 0.0, Vector2.ZERO)
		move.origin = at
		var whole := basis * move * back
		var points := PackedVector2Array()
		for corner: Vector2 in corners:
			points.append(whole * corner)
		result.append({"source": "after", "points": points, "uvs": uvs,
			"color": Color(1.0, 1.0, 1.0, clampf(float(place.alpha), 0.0, 1.0))})
	# drawpoly は draw の後に、呼んだ順で重ねる（おおよそ。draw と混ぜたときの前後は、draw が先）。
	result.append_array(poly_batches(data.get("polys", []), basis, surface, rect, float(data.get("depth", 0.0))))
	return result


# ---- 5. 合成モード ----
# スクリプトの合成モード（"none"・"add"・数字など）を、物の出力の合成（Cuts.LAYER_BLENDS の鍵）にする。
static func blend_key(name: String) -> String:
	return OUTPUT_BLENDS.get(name, "normal")


# ---- 6. drawpoly を三角形の束にする ----
# polys は polys_of の結果。basis・surface・rect は pieces と同じ。depth は物の Z。
# 返す束：{"mesh": true, "solid": 色だけか, "sampler": 名前, "points", "uvs"（物の画像の 0〜1 の位置）, "colors",
#          "map_origin"・"map_x"・"map_y"（0〜1 の位置→描画面の UV）, "edge"}。同じ絵・サンプラーの続きは1つの束にまとめる。
static func poly_batches(polys: Array, basis: Transform2D, surface: Vector2, rect: Rect2, depth: float) -> Array:
	var batches := []
	var base_depth := FOCUS + depth
	if polys.is_empty() or surface.x <= 0.0 or surface.y <= 0.0 or base_depth <= 1.0:
		return batches
	if not rect.has_area():
		# 物の範囲が分からないときは、描画面いっぱいを物の画素に戻した範囲で代用する。
		var scale := maxf(sqrt(absf(basis.determinant())), 1e-6)
		rect = Rect2(basis.affine_inverse() * (surface * 0.5) - surface / scale * 0.5, surface / scale)
	var budget := TRIANGLE_LIMIT
	var current := {}
	for poly: Variant in polys:
		if budget <= 0:
			break
		if not poly is Dictionary:
			continue
		var solid := bool(poly.get("color", false))
		var sampler := str(poly.get("sampler", "clamp"))
		if current.is_empty() or current.solid != solid or current.sampler != sampler:
			current = _new_batch(solid, sampler, basis, surface, rect)
			batches.append(current)
		budget -= _add_poly(current, poly, basis, surface * 0.5, base_depth, rect, budget)
	return batches.filter(func(batch: Dictionary) -> bool: return batch.points.size() > 0)


# 空の束。物の画像の 0〜1 の位置 → 描画面の UV の写し方も、ここで決める。
static func _new_batch(solid: bool, sampler: String, basis: Transform2D, surface: Vector2, rect: Rect2) -> Dictionary:
	var origin := basis * rect.position / surface
	var across := basis.basis_xform(Vector2(rect.size.x, 0.0)) / surface
	var down := basis.basis_xform(Vector2(0.0, rect.size.y)) / surface
	var edge := Vector2(0.5 / maxf((across * surface).length(), 1.0), 0.5 / maxf((down * surface).length(), 1.0))
	return {"mesh": true, "solid": solid, "sampler": sampler, "points": PackedVector2Array(), "uvs": PackedVector2Array(),
		"colors": PackedColorArray(), "map_origin": origin, "map_x": across, "map_y": down, "edge": edge}


# 1つの drawpoly の命令（四角形や三角形の並び）を束に足す。足した三角形の数を返す。
# budget は残りの三角形の数。使い切ったら残りの四角形・三角形は描かない（分割後の合計を上限内に保つ）。
static func _add_poly(batch: Dictionary, poly: Dictionary, basis: Transform2D, centre: Vector2, base_depth: float,
		rect: Rect2, budget: int = TRIANGLE_LIMIT) -> int:
	var corners := int(poly.get("n", 4))
	var stride := int(poly.get("stride", 5))
	var count := int(poly.get("count", 0))
	var data: PackedFloat64Array = poly.get("data", PackedFloat64Array())
	var solid := bool(poly.get("color", false))
	if corners < 3 or corners > 4 or stride < 5 or count * corners * stride > data.size():
		return 0
	var alpha := clampf(float(poly.get("alpha", 1.0)), 0.0, 1.0)
	var culling := bool(poly.get("culling", false))
	var pixel_uv := str(poly.get("uv_unit", "unit")) == "pixel"
	# UV（画素）を 0〜1 の位置に直す割り算の元。Lua が知っている画像の大きさ（無ければ物の範囲）。
	var size_u := float(poly.get("w", 0.0)) if float(poly.get("w", 0.0)) > 0.0 else rect.size.x
	var size_v := float(poly.get("h", 0.0)) if float(poly.get("h", 0.0)) > 0.0 else rect.size.y
	var whole_image := bool(poly.get("uv_default", false))
	var added := 0
	for index in count:
		# 1つ分けると最大 QUAD_GRID*QUAD_GRID*2 個の三角形になる。残りが足りなければここで打ち切る。
		if added + QUAD_GRID * QUAD_GRID * 2 > budget:
			break
		var positions := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var ok := true
		for corner in corners:
			var at := (index * corners + corner) * stride
			var position := Vector3(data[at], data[at + 1], data[at + 2])
			if not (is_finite(position.x) and is_finite(position.y) and is_finite(position.z)) or base_depth + position.z <= 1.0:
				ok = false
				break
			positions.append(position)
			if solid:
				uvs.append(Vector2.ZERO)
				colors.append(_straight_color(data[at + 3], data[at + 4], data[at + 5], data[at + 6], alpha))
			else:
				var uv := Vector2(data[at + 3], data[at + 4])
				if whole_image:
					uv = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)][corner]
				elif pixel_uv:
					uv = Vector2(uv.x / size_u, uv.y / size_v)
				uvs.append(uv)
				colors.append(Color(1.0, 1.0, 1.0, alpha))
		if not ok:
			continue
		if culling and not _faces_front(positions, basis, centre, base_depth):
			continue
		added += _emit(batch, positions, uvs, colors, basis, centre, base_depth)
	return added


# 色の形の頂点の色。0〜1 の「透明度を掛け済み」の値を、掛けていない色に直し、全体の透明度を掛ける。
static func _straight_color(r: float, g: float, b: float, a: float, alpha: float) -> Color:
	if a <= 0.0:
		return Color(0.0, 0.0, 0.0, 0.0)
	return Color(clampf(r / a, 0.0, 1.0), clampf(g / a, 0.0, 1.0), clampf(b / a, 0.0, 1.0), clampf(a, 0.0, 1.0) * alpha)


# 遠近をつけて描画面の点にする。物の画素 → 描画面の画素にしてから、舞台の中心へ向けて k 倍に縮める。
# k = (F + 物のZ) / (F + 物のZ + z)。base_depth は F + 物のZ。
static func project(point: Vector3, basis: Transform2D, centre: Vector2, base_depth: float) -> Vector2:
	var flat := basis * Vector2(point.x, point.y)
	return centre + (flat - centre) * (base_depth / (base_depth + point.z))


# 裏面の判定。写した後の最初の3点が時計回り（画面は下向きが y の正）なら表。
static func _faces_front(positions: PackedVector3Array, basis: Transform2D, centre: Vector2, base_depth: float) -> bool:
	var a := project(positions[0], basis, centre, base_depth)
	var b := project(positions[1], basis, centre, base_depth)
	var c := project(positions[2], basis, centre, base_depth)
	return (b - a).cross(c - a) > 0.0


# 四角形・三角形を三角形に分けて束に足す。奥行きが全部同じなら分けない（四角は2枚、三角は1枚）。
# 違うときは、位置・UV・色を内側の点ごとに計算して、四角は 8×8、三角は 4 段に分ける（UV を画面上でまっすぐ補間する
# 描き方でも、斜めにずれて見えないように）。足した三角形の数を返す。
static func _emit(batch: Dictionary, positions: PackedVector3Array, uvs: PackedVector2Array, colors: PackedColorArray,
		basis: Transform2D, centre: Vector2, base_depth: float) -> int:
	var quad := positions.size() == 4
	var flat := true
	for i in range(1, positions.size()):
		flat = flat and absf(positions[i].z - positions[0].z) < 1e-6
	var steps := 1 if flat else (QUAD_GRID if quad else TRIANGLE_STEPS)
	# 格子の点（i, j）。四角は 0..steps の両方、三角は i + j <= steps。
	var grid := {}
	for j in steps + 1:
		for i in steps + 1:
			if not quad and i + j > steps:
				continue
			var s := float(i) / steps
			var t := float(j) / steps
			var weights := _weights(quad, s, t)
			var position := Vector3.ZERO
			var uv := Vector2.ZERO
			var color := Color(0, 0, 0, 0)
			for k in positions.size():
				position += positions[k] * weights[k]
				uv += uvs[k] * weights[k]
				color += colors[k] * weights[k]
			grid[Vector2i(i, j)] = [project(position, basis, centre, base_depth), uv, color]
	var cells := []
	for j in steps:
		for i in steps:
			if quad:
				cells.append([Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1)])
				cells.append([Vector2i(i, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)])
			elif i + j < steps:
				cells.append([Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1)])
				if i + j < steps - 1:
					cells.append([Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)])
	for cell: Array in cells:
		for key: Vector2i in cell:
			var entry: Array = grid[key]
			batch.points.append(entry[0])
			batch.uvs.append(entry[1])
			batch.colors.append(entry[2])
	return cells.size()


# 頂点 0〜3（三角は 0〜2）の重み。四角は頂点 0=(0,0)・1=(1,0)・2=(1,1)・3=(0,1) の双一次、
# 三角は s が頂点1、t が頂点2 の重み。
static func _weights(quad: bool, s: float, t: float) -> Array:
	if quad:
		return [(1.0 - s) * (1.0 - t), s * (1.0 - t), s * t, (1.0 - s) * t]
	return [1.0 - s - t, s, t]


# ---- 7. 実際に描く部品 ----
# 段の描画面の子画面の中に置く。pieces の並びを「まとまり」に分け、まとまりごとに1つの子（Group）で描く。
# 子は使い回し、数が減ったら外して捨てる。Pieces（cutscene_scene_pieces.gd）と同じ show_pieces の形。
class Drawer extends Control:
	var _groups: Array[Control] = []

	func show_pieces(list: Array, before_image: Texture2D, after_image: Texture2D, figure_image: Texture2D) -> void:
		var runs := []
		for piece: Dictionary in list:
			if piece.has("mesh") or runs.is_empty() or runs[runs.size() - 1].has("mesh"):
				runs.append(piece if piece.has("mesh") else {"pieces": [piece]})
			else:
				runs[runs.size() - 1].pieces.append(piece)
		while _groups.size() > runs.size():
			var extra: Control = _groups.pop_back()
			remove_child(extra)
			extra.queue_free()
		while _groups.size() < runs.size():
			var group: Control = Group.new()
			group.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(group)
			_groups.append(group)
		for i in runs.size():
			_groups[i].size = size
			_groups[i].show_run(runs[i], before_image, after_image, figure_image)

	# 子を全部捨てる（段が作り直されるとき）。
	func release() -> void:
		for group: Control in _groups:
			remove_child(group)
			group.queue_free()
		_groups.clear()


# 1つのまとまり。draw の四角（polygons）か、drawpoly の三角形の束（mesh）を描く。
class Group extends Control:
	var _run: Dictionary = {}
	var _image: Texture2D
	var _before: Texture2D
	var _figure: Texture2D
	var _mesh: ArrayMesh
	var _material: ShaderMaterial

	func show_run(run: Dictionary, before_image: Texture2D, after_image: Texture2D, figure_image: Texture2D) -> void:
		var same := _run == run and is_same(_image, after_image)
		_run = run
		_image = after_image
		_before = before_image
		_figure = figure_image
		if same:
			return
		_mesh = null
		if run.has("mesh"):
			_prepare_mesh(run)
		else:
			material = null
			texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
		queue_redraw()

	func _prepare_mesh(run: Dictionary) -> void:
		if bool(run.solid):
			material = null
			texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
		else:
			if _material == null:
				_material = ShaderMaterial.new()
				_material.shader = DrawShader
			var sampler := str(run.sampler)
			_material.set_shader_parameter("sampler_mode", int(SAMPLER_MODES.get(sampler, 1)))
			_material.set_shader_parameter("map_origin", run.map_origin)
			_material.set_shader_parameter("map_x", run.map_x)
			_material.set_shader_parameter("map_y", run.map_y)
			_material.set_shader_parameter("edge", run.edge)
			material = _material
			texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if sampler == "dot" else CanvasItem.TEXTURE_FILTER_PARENT_NODE
		if run.points.size() >= 3:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = run.points
			arrays[Mesh.ARRAY_TEX_UV] = run.uvs
			arrays[Mesh.ARRAY_COLOR] = run.colors
			_mesh = ArrayMesh.new()
			_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	func _draw() -> void:
		if _run.has("mesh"):
			if _mesh != null:
				draw_mesh(_mesh, null if bool(_run.solid) else _image)
			return
		for piece: Dictionary in _run.get("pieces", []):
			var image: Texture2D = _figure
			match String(piece.get("source", "figure")):
				"before":
					image = _before
				"after":
					image = _image
			if image == null:
				continue
			var points: PackedVector2Array = piece.points
			var color: Color = piece.get("color", Color.WHITE)
			var colors := PackedColorArray()
			colors.resize(points.size())
			colors.fill(color)
			draw_polygon(points, colors, piece.uvs, image)
