# スクリプト制御の「描き手」（#2673 段階2b）。
# Lua の文は絵を作らず、「描く命令の並び（描画リスト）」を返すだけ。この部品は、その並びを実際に描く形へ直す。
# 部品ごとに分けてあるので、後の小段（drawpoly・仮想バッファなど）は該当の部品を足す・差し替えるだけで済む。
#   1. make_stage     … 描画リストから、物のフィルタ効果の並びに入れる1つの段を作る（画面なし・計算だけ）。
#   2. places_of      … draw 1回ごとの「位置・拡大・傾き・不透明度」を、呼んだ時の値の差まで含めて1つにまとめる。
#   3. tilt_matrix    … X軸・Y軸の回転を、今の物（Cuts.standard_matrix）と同じ式の行列にする。
#   4. pieces         … 段の中身を、描画面の上の四角（絵の貼り先）の並びにする。描くのは cutscene_scene_pieces.gd。
#   5. blend_key      … スクリプトの合成モードの名前を、物の出力が持つ13種の名前に直す。
#   6. poly_batches   … drawpoly（段階2c）の頂点を、遠近・格子の分割・裏面の判定をして三角形の束（まとまり）にする。
#   7. Drawer         … 4 と 6 の結果を実際に描く部品（Control）。サンプラーごとに別の描き先を持つ。
#   8. plan_of        … 仮想バッファ（tmp）・キャッシュ・copybuffer・clearbuffer（段階2d）。絵の「版」を追い、描く回（パス）の並びにする。
#   9. BufferPass     … 1つの描く回を描く子画面（SubViewport）。Drawer が持ち、release() で必ず捨てる。
# frm だけに描く文は、子画面を増やさず段の描画面の中で描く（段階2b・2c と同じ）。
# tmp・cache に描く、または物の画像を差し替える文だけが、BufferPass（自前の子画面）を作る。
# 子画面は Drawer の子なので段が作り直されたとき一緒に捨てられるが、Drawer.release() でも明示的に捨てる。
extends RefCounted

const Filters := preload("cutscene_filter_objects.gd")
const Assets := preload("cutscene_script_assets.gd")
const Pixels := preload("cutscene_script_pixels.gd")
const ScriptEffects := preload("cutscene_script_effects.gd")
const ScriptShader := preload("cutscene_script_shader.gd")
# 作品のシェーダー（段階6d）の道具：そのままの写しと、結果を前の絵に重ねる。
const CopyShader := preload("res://shaders/cutscene_script_user_copy.gdshader")
const UserBlendShader := preload("res://shaders/cutscene_script_user_blend.gdshader")
const USER_BLENDS := {"mask": 0, "draw": 1, "add": 2}

# フィルタ効果の並びに入る段の名前（以前の「スクリプト制御(写し)」の置き換え）。
const TITLE := "スクリプト制御(描画)"
# 奥行きで小さく見せる強さ。今の物の Z と同じ（Cuts.STANDARD_DEPTH_FOCUS）。
const FOCUS := 1024.0
# 面の幅がほぼ 0 になった（真横から見た）ときは描かない。
const FLAT_LIMIT := 1e-6
# 物の出力が持つ合成モード（Cuts.LAYER_BLENDS の鍵）。ここに無いスクリプトの合成モード（仮想バッファ専用の alpha_ など）は「通常」で代用する（おおよそ）。
const OUTPUT_BLENDS := {"add": "add", "sub": "subtract", "mul": "multiply", "screen": "screen", "overlay": "overlay",
	"light": "lighten", "dark": "darken", "brightness": "luminance", "chroma": "chroma", "shadow": "shadow",
	"light_dark": "light_dark", "diff": "difference"}
# drawpoly の上限（仕様書 3.3）。分割後の三角形の合計。
const TRIANGLE_LIMIT := 131072
# 四角形を格子に分ける数（奥行きが違うとき）と、三角形を段に分ける数。
const QUAD_GRID := 8
const TRIANGLE_STEPS := 4
# サンプラー名 → シェーダーの番号。知らない名前は clamp（drawpoly の既定）。
const SAMPLER_MODES := {"clip": 0, "clamp": 1, "loop": 2, "mirror": 3, "dot": 4}
const DrawShader := preload("res://shaders/cutscene_script_draw.gdshader")
const BlendShader := preload("res://shaders/cutscene_script_blend.gdshader")
const PixelsShader := preload("res://shaders/cutscene_script_pixels.gdshader")
# 仮想バッファ（段階2d）の上限（仕様書 3.3）。
const PASS_LIMIT := 32
const SIDE_LIMIT := 4096
const OBJECT_PIXEL_LIMIT := 16777216
const CANVAS_PIXEL_LIMIT := 33554432
# 合成モードの並び（au2_blend の番号と同じ順）。add・sub・mul だけは Godot の描き方で、残りは下の絵を読むシェーダーで混ぜる。
const BLEND_ORDER := ["none", "add", "sub", "mul", "screen", "overlay", "light", "dark", "brightness", "chroma", "shadow",
	"light_dark", "diff"]
# 仮想バッファ用の合成モード（近い形で代用する）。
const BUFFER_BLEND_ALIAS := {"alpha_add": "add", "alpha_add2": "add", "rgba_add": "add", "alpha_max": "none", "alpha_sub": "none"}
# 同じ内容のログを何度も出さない。
static var _warned := {}


# 今ある差分・印の ImageTexture の数（試験用。描き手が作ると増え、捨てると減る）。
static func pixel_texture_count() -> int:
	var total := 0
	for key: Variant in Drawer._pixel_count:
		total += int(Drawer._pixel_count[key])
	return total


# 今ある効果の回の鎖の数（試験用。全部の Drawer の合計）。
static func effect_chain_count() -> int:
	var total := 0
	for key: Variant in Drawer._chain_use:
		total += int(Drawer._chain_use[key])
	return total
# 舞台（下の絵）の大きさ。
# 下の絵を指す描く回の番号（本物の回は 0 から）。
const FRAME_PASS := -1
const FRAME_SIZE := Vector2(1920.0, 1080.0)
# ほかの段の物の絵を指す描く回の番号：-100 - 段 × 2 - (効果の後なら 1)（#2673 2i）。
const LAYER_PASS_BASE := -100
const NUMBER_KEYS := ["ox", "oy", "oz", "zoom", "alpha", "rx", "ry", "rz"]


# ---- 1. 段を作る ----
# result は ScriptControl.run の結果（_finish_list を通った後）。scale は最後に決まった物の拡大率。
# frm に描いていない文は、物の画像を差し替えていなければ元の物をそのまま出すので段を作らず、空の辞書を返す。
# 差し替えていれば（draw_state が偽でも）、最後の自動の描画として、差し替えた画像を1回描く。
# depth は物の Z（drawpoly の遠近の元になる）。
static func make_stage(result: Dictionary, scale: float, depth := 0.0) -> Dictionary:
	var drawn := bool(result.get("draw_state", false))
	var changed := bool(result.get("obj_changed", false))
	var list: Array = result.get("list", [])
	# 読み戻しだけの文（段階3c）：描かず画像も替えなくても、読み戻しのために元の物を1回描く（見た目は変えない）。
	var reads := false
	for entry: Variant in list:
		if entry is Dictionary and str(entry.get("op")) == "readback":
			reads = true
			break
	if not drawn and not changed and not reads:
		return {}
	var plan := plan_of(list, not drawn)
	var places := places_of(list, plan.frm_refs)
	if not drawn:
		# 最後の自動の描画。絵がまだ読めない種類（図形・画像・文字は後の小段）なら元の物のまま出す。
		if str(plan.final.get("kind", "none")) == "none":
			return {}
		places = [{"ox": 0.0, "oy": 0.0, "oz": 0.0, "zoom": 1.0, "alpha": 1.0, "rx": 0.0, "ry": 0.0, "rz": 0.0,
			"billboard": 0, "ref": plan.final}]
	for text: String in plan.warnings:
		_warn(text)
	plan.erase("warnings")
	return {"kind": Filters.EFFECT, "enabled": true, "filter_name": TITLE, "filter_options": {}, "properties": {},
		"script_draw": {"places": places, "polys": polys_of(list), "plan": plan,
			"depth": depth, "scale": maxf(scale, 1e-3),
			"effect_all": bool(result.get("effect_all", false)), "blend": str(result.get("blend", "none")),
			"reads_frame": bool(plan.get("reads_frame", false)), "reads_layers": plan.get("reads_layers", []),
			"pixels": result.get("pixels", {}), "store": Pixels.current_store()}}


# 描く段が読むほかの段の絵（{layer, after} の並び）。canvas がその段の物の子画面を作る。
static func layer_reads(items: Variant) -> Array:
	var found := []
	if not items is Array:
		return found
	for item: Variant in items:
		if item is Dictionary and str(item.get("filter_name")) == TITLE:
			var data: Variant = item.get("script_draw")
			if data is Dictionary:
				found.append_array(data.get("reads_layers", []))
	return found


# 子画面の表の鍵（「段|効果の後か」）。canvas が段の子画面を探すときの唯一の組み立て。
static func layer_key(ask: Dictionary) -> String:
	return "%d|%d" % [int(ask["layer"]), 1 if bool(ask["after"]) else 0]


static func layer_pass(layer: int, after: bool) -> int:
	return LAYER_PASS_BASE - layer * 2 - (1 if after else 0)


# 並びの中に、下の絵を読む描く段があるか（canvas が下の絵の子画面を作るかどうかの判断）。
static func reads_frame(items: Variant) -> bool:
	if not items is Array:
		return false
	for item: Variant in items:
		if item is Dictionary and str(item.get("filter_name")) == TITLE:
			var data: Variant = item.get("script_draw")
			if data is Dictionary and bool(data.get("reads_frame", false)):
				return true
	return false


# 同じ内容のログは1回だけ出す。
static func _warn(text: String) -> void:
	if not _warned.has(text):
		_warned[text] = true
		print("[スクリプト制御] ", text)


# ---- 2. draw 1回ごとの値をまとめる ----
# 返す形：1回につき {ox, oy, oz, zoom, alpha, rx, ry, rz, billboard, ref}（位置は画面の画素、角度は度）。
# 呼んだ時の obj の値と最後の値の差 d を、引数 v に足す（zoom・alpha は掛ける）。frm に描く draw だけを入れる。
# frm_refs は plan_of が出した「frm に描く draw ごとの、描く絵」の並び（省くと全部、物の元の絵）。
static func places_of(list: Array, frm_refs: Array = []) -> Array:
	var places := []
	var drawn := 0
	for op: Variant in list:
		if not op is Dictionary or str(op.get("op")) != "draw" or str(op.get("to", "frm")) != "frm":
			continue
		var ref: Dictionary = frm_refs[drawn] if drawn < frm_refs.size() else {"kind": "input"}
		drawn += 1
		var v: Array = op.get("v", [])
		var d: Dictionary = op.get("d", {})
		if v.size() < 8:
			continue
		var place := {"billboard": int(op.get("billboard", 0)), "ref": ref}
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
# draw 1回ぶんの「物の画像の画素 → 描画先」の動かし方。zoom は物に既に掛かっている拡大率（バッファに描くときは 1）。
# 面の幅が 0 に近い・カメラの後ろなら null（描かない）。
static func move_of(place: Dictionary, zoom: float) -> Variant:
	var depth := FOCUS + float(place.oz) / zoom
	if depth <= 1.0:
		return null
	var near := FOCUS / depth
	var angles := facing(place)
	var tilt := tilt_matrix(angles.rx, angles.ry)
	if absf(tilt.determinant()) < FLAT_LIMIT:
		return null
	var move := Transform2D(deg_to_rad(angles.rz), Vector2.ZERO) * tilt \
		* Transform2D(0.0, Vector2.ONE * near * maxf(float(place.zoom), 0.0), 0.0, Vector2.ZERO)
	move.origin = Vector2(float(place.ox), float(place.oy)) / zoom * near
	return move


# 物の画像の範囲（物の画素）。分からないときは描画面いっぱいを物の画素に戻した範囲で代用する。
static func object_rect(rect: Rect2, basis: Transform2D, surface: Vector2) -> Rect2:
	if rect.has_area():
		return rect
	var scale := maxf(sqrt(absf(basis.determinant())), 1e-6)
	return Rect2(basis.affine_inverse() * (surface * 0.5) - surface / scale * 0.5, surface / scale)


# 中心が原点の大きさ size の四隅（左上から時計回り）。
static func centered_corners(size: Vector2) -> Array[Vector2]:
	var half := size * 0.5
	return [-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]


# 絵の入れ物 ref（plan_of の「絵の参照」）の 0〜1 の UV。切り出し（region）があればその部分だけ。
static func ref_uvs(ref: Dictionary) -> PackedVector2Array:
	var region: Rect2 = ref.get("region", Rect2())
	var whole: Vector2 = ref.get("src", Vector2.ONE)
	if not region.has_area() or whole.x <= 0.0 or whole.y <= 0.0:
		return PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var a := region.position / whole
	var b := region.end / whole
	return PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])


# basis は物の画素（中心が原点）→描画面の画素。surface は描画面の大きさ。rect は物の画像の範囲（物の画素、drawpoly 用）。
# 写しは物の中心の回りで拡大・回転して置くので、描画面の四隅を物の画素に戻してから動かし、また basis で写す。
# 返す先頭に、仮想バッファの描く回（{"buffers": …}、あれば）が入る。Drawer が取り出して子画面で描く。
static func pieces(item: Dictionary, basis: Transform2D, surface: Vector2, rect := Rect2()) -> Array:
	var data: Variant = item.get("script_draw")
	if not data is Dictionary:
		return []
	var zoom := maxf(float(data.get("scale", 1.0)), 1e-3)
	var back := basis.affine_inverse()
	var corners := [Vector2.ZERO, Vector2(surface.x, 0.0), surface, Vector2(0.0, surface.y)]
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var result := []
	var plan: Dictionary = data.get("plan", {})
	var buffers := buffer_spec(plan, basis, surface, object_rect(rect, basis, surface))
	buffers["layers"] = data.get("layers", {})
	if not buffers.passes.is_empty() or not (buffers.reads as Array).is_empty():
		# 差分の絵（Image）は比べる値に入れない。Drawer が取り出す（show_pieces）。
		result.append({"buffers": buffers, "tables": data.get("pixels", {}), "store": data.get("store")})
	# frm への書き込み（段階2h）：色で画面を覆う→画面に合わせた絵を重ねる、の順（draw・drawpoly より下）。
	var to_surface := Transform2D(Vector2(surface.x / FRAME_SIZE.x, 0.0), Vector2(0.0, surface.y / FRAME_SIZE.y), Vector2.ZERO)
	var screen_corners := [Vector2.ZERO, Vector2(FRAME_SIZE.x, 0.0), FRAME_SIZE, Vector2(0.0, FRAME_SIZE.y)]
	for overlay: Variant in plan.get("overlays", []):
		var covers := PackedVector2Array()
		for corner: Vector2 in screen_corners:
			covers.append(to_surface * corner)
		if str(overlay.kind) == "fill":
			result.append({"source": "solid", "uvs": uvs, "color": overlay.color, "points": covers})
			continue
		var shown: Dictionary = overlay.ref
		var laid := {"source": "after", "uvs": ref_uvs(shown), "color": Color.WHITE, "points": covers}
		match str(shown.get("kind")):
			"pass":
				laid.source = "buffer"
				laid.pass = int(shown.pass)
			"texture":
				laid.source = "texture"
				laid.texture = shown.texture
			"solid":
				laid.source = "solid"
				laid.color = shown.color
			_:
				continue
		result.append(laid)
	var places: Array = data.get("places", [])
	# 奥にある（Z の大きい）写しから描く。
	var order := range(places.size())
	order.sort_custom(func(a: int, b: int) -> bool: return float(places[a].oz) > float(places[b].oz))
	for index: int in order:
		var place: Dictionary = places[index]
		var ref: Dictionary = place.get("ref", {})
		var kind := str(ref.get("kind", "input"))
		if kind == "blank":
			continue
		var move: Variant = move_of(place, zoom)
		if move == null:
			continue
		var alpha := clampf(float(place.alpha), 0.0, 1.0)
		var points := PackedVector2Array()
		var piece := {"source": "after", "uvs": uvs, "color": Color(1.0, 1.0, 1.0, alpha)}
		if kind == "pass" or kind == "solid" or kind == "texture":
			# 読み込み・バッファの絵は、その絵の大きさで物の中心に置く。
			for corner: Vector2 in centered_corners(ref.size):
				points.append(basis * (move * corner))
			if kind == "pass":
				piece.source = "buffer"
				piece.pass = int(ref.pass)
				piece.uvs = ref_uvs(ref)
			elif kind == "texture":
				piece.source = "texture"
				piece.texture = ref.texture
				piece.uvs = ref_uvs(ref)
			else:
				piece.source = "solid"
				var fill: Color = ref.color
				piece.color = Color(fill.r, fill.g, fill.b, fill.a * alpha)
		else:
			var whole: Transform2D = basis * (move as Transform2D) * back
			for corner: Vector2 in corners:
				points.append(whole * corner)
		piece.points = points
		result.append(piece)
	# drawpoly は draw の後に、呼んだ順で重ねる（おおよそ。draw と混ぜたときの前後は、draw が先）。
	result.append_array(poly_batches(data.get("polys", []), basis, surface, rect, float(data.get("depth", 0.0))))
	return result


# ---- 4b. 仮想バッファの描く回を、描ける四角にする ----
# plan は plan_of の結果。返す形：{"passes": [{id, size（Vector2i）, color, pieces: [{source, points, uvs, color, blend, dot, pass}]}]}。
# バッファに描くときは物の位置などを使わず、バッファの中心を原点に、引数の位置・拡大・回転・不透明度だけで描く。
static func buffer_spec(plan: Dictionary, basis: Transform2D, surface: Vector2, rect: Rect2) -> Dictionary:
	var spec := {"passes": [], "reads": plan.get("readbacks", [])}
	for source_pass: Variant in plan.get("passes", []):
		var size: Vector2i = source_pass.size
		var centre := Vector2(size) * 0.5
		var built := []
		if source_pass.has("shader"):
			# 作品のシェーダーの回（段階6d）：描く回いっぱいの四角1枚。
			spec.passes.append({"id": int(source_pass.id), "size": size, "color": source_pass.color, "text": [],
				"pieces": [{"source": "shader", "run": source_pass.shader}]})
			continue
		for entry: Variant in source_pass.items:
			var ref: Dictionary = entry.ref
			var kind := str(ref.get("kind", "none"))
			var move: Variant = move_of(entry.place, 1.0)
			if move == null or kind == "none" or kind == "blank":
				continue
			var alpha := clampf(float(entry.place.alpha), 0.0, 1.0)
			var piece := {"source": "after", "color": Color(1.0, 1.0, 1.0, alpha), "blend": str(entry.blend),
				"dot": str(entry.sampler) == "dot"}
			var points := PackedVector2Array()
			if kind == "pixels":
				# 画素の差分（段階3b）：描く回の左上に、画素のまま（拡大せず）置く。
				piece.source = "pixels"
				piece.hash = int(ref.hash)
				piece.dot = true
				piece.blend = "none"
				piece.color = Color.WHITE
				points = PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), Vector2(size), Vector2(0.0, size.y)])
				piece.uvs = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
				piece.points = points
				built.append(piece)
				continue
			if kind == "input":
				var uvs := PackedVector2Array()
				for corner: Vector2 in centered_corners(rect.size):
					var at := corner + rect.get_center()
					points.append(centre + (move as Transform2D) * at)
					uvs.append(basis * at / surface)
				piece.uvs = uvs
			else:
				for corner: Vector2 in centered_corners(ref.size):
					points.append(centre + (move as Transform2D) * corner)
				piece.uvs = ref_uvs(ref)
				if kind == "pass":
					piece.source = "buffer"
					piece.pass = int(ref.pass)
				elif kind == "frame":
					# 下の絵。Drawer が番号 -1 の絵として渡す。ほかの段の絵は専用の番号（layer_pass）。
					piece.source = "buffer"
					piece.pass = int(ref.get("frame_pass", FRAME_PASS))
				elif kind == "texture":
					piece.source = "texture"
					piece.texture = ref.texture
					piece.tex_id = ref.texture.get_instance_id()
				else:
					piece.source = "solid"
					var fill: Color = ref.color
					piece.color = Color(fill.r, fill.g, fill.b, fill.a * alpha)
			piece.points = points
			built.append(piece)
		var made := {"id": int(source_pass.id), "size": size, "color": source_pass.color, "pieces": built,
			"text": source_pass.get("text", [])}
		if source_pass.has("effect"):
			made["effect"] = source_pass.effect
		spec.passes.append(made)
	return spec


# ---- 5. 合成モード ----
# スクリプトの合成モード（"none"・"add"・数字など）を、物の出力の合成（Cuts.LAYER_BLENDS の鍵）にする。
static func blend_key(name: String) -> String:
	return OUTPUT_BLENDS.get(name, "normal")


# ---- 5b. 絵の「版」を追って、描く回（パス）の並びにする（段階2d） ----
# Lua は絵を作らず命令を並べただけなので、ここで命令を順に読み、バッファ（obj・tmp・cache）が今どの絵を指すかを追う。
# 「絵の参照（ref）」＝ {kind, size, region, src, pass, color}：
#   input＝物の元の絵（前の段までの結果）、pass＝描く回の出来上がり、solid＝1色で塗った絵、blank＝透明、none＝まだ読めない絵。
# copybuffer は描かずに参照を渡すだけ。バッファに描くときだけ、描く回を足す（まだ誰にも読まれていない回なら続けて描く）。
# 返す形：{"passes"（frm に届く回だけ）, "frm_refs"（frm に描く draw ごとの参照）, "final"（最後の物の画像の参照）, "warnings"}。
static func plan_of(list: Array, auto_final := false) -> Dictionary:
	var state := {"refs": {0: {"kind": "input"}}, "object_image": 0, "buffers": {}, "passes": [], "frm_refs": [],
		"warnings": [], "pixels": 0, "overlays": [], "reads": []}
	for entry: Variant in list:
		if not entry is Dictionary:
			continue
		match str(entry.get("op")):
			"load":
				_plan_load(state, entry)
			"copy":
				_plan_copy(state, entry)
			"clear":
				_plan_clear(state, entry)
			"draw":
				_plan_draw(state, entry)
			"pixels":
				_plan_pixels(state, entry)
			"readback":
				_plan_readback(state, entry)
			"effect":
				_plan_effect(state, entry)
			"shader":
				_plan_shader(state, entry)
	var final: Dictionary = state.refs.get(state.object_image, {"kind": "none"})
	var roots: Array = state.frm_refs.duplicate()
	if auto_final:
		roots.append(final)
	for overlay: Dictionary in state.overlays:
		if overlay.has("ref"):
			roots.append(overlay.ref)
	var frame_read := false
	for read: Dictionary in state.reads:
		if bool(read.get("frame", false)):
			frame_read = true
			continue
		roots.append({"kind": "pass", "pass": int(read.pass)})
	var reached := _reachable(state.passes, roots)
	# frm の読み戻し（3d）は、下の絵そのものを読むので、下の絵の子画面を作らせる。
	var needs_frame := frame_read
	var layers := []
	for built: Dictionary in reached:
		for item: Dictionary in built.items:
			if str(item.ref.kind) != "frame":
				continue
			if item.ref.has("layer"):
				var wanted: Dictionary = item.ref.layer
				if not layers.has(wanted):
					layers.append(wanted)
			else:
				needs_frame = true
	return {"passes": reached, "frm_refs": state.frm_refs, "final": final,
		"warnings": state.warnings, "overlays": state.overlays, "reads_frame": needs_frame, "reads_layers": layers,
		"readbacks": state.reads}


# 下の絵の一部を写した描く回の参照。keep が偽なら透明な所を黒の不透明にする（黒い下地に重ねる）。
# layer が空でなければ、下の絵ではなくほかの段の物の絵（{layer, after}）を写す。
static func _frame_ref(state: Dictionary, region: Rect2, keep: bool, layer := {}) -> Dictionary:
	var base := {"kind": "none"} if keep else {"kind": "solid", "color": Color(0, 0, 0, 1)}
	var made: Variant = _open_pass(state, region.size, base)
	if made == null:
		return {"kind": "none"}
	var source := {"kind": "frame", "size": region.size, "region": region, "src": FRAME_SIZE}
	if not layer.is_empty():
		source["layer"] = layer
		source["frame_pass"] = layer_pass(int(layer.layer), bool(layer.after))
	made.items.append({"ref": source,
		"place": _still_place(), "blend": "none", "sampler": "clip"})
	made.closed = true
	return {"kind": "pass", "pass": made.id, "size": region.size, "region": Rect2(), "src": region.size}


# ref の絵が読まれた印を付ける（その回にはもう描き足さない）。
static func _read_ref(state: Dictionary, ref: Dictionary) -> Dictionary:
	if str(ref.get("kind")) == "pass":
		state.passes[int(ref.pass)].closed = true
	return ref


static func _blank_ref(size: Vector2) -> Dictionary:
	return {"kind": "blank", "size": size, "region": Rect2(), "src": size}


# バッファ名（"tmp"・"cache:名前"）の今の絵と大きさ。無ければ null。
static func _buffer_of(state: Dictionary, name: String) -> Variant:
	return state.buffers.get(name)


static func _op_size(entry: Dictionary, fallback := Vector2.ZERO) -> Vector2:
	if entry.has("w") and entry.has("h") and int(entry.w) > 0 and int(entry.h) > 0:
		return Vector2(mini(int(entry.w), SIDE_LIMIT), mini(int(entry.h), SIDE_LIMIT))
	return fallback


static func _plan_load(state: Dictionary, entry: Dictionary) -> void:
	var ref := {"kind": "none"}
	var loaded := str(entry.get("kind"))
	if loaded == "figure" or loaded == "image":
		# 図形・画像は作品のフォルダの中だけ（cutscene_script_assets.gd の resolve を通る）。読めなければ元の物のまま。
		var args: Array = entry.get("args", [])
		var found: Dictionary = Assets.figure_ref(args) if loaded == "figure" else Assets.image_ref(str(args[0]) if not args.is_empty() else "")
		if not found.is_empty():
			ref = found
		state.refs[int(entry.get("img", 0))] = ref
		if not bool(entry.get("silent", false)):
			state.object_image = int(entry.get("img", 0))
		return
	if loaded == "movie":
		# コマ送り素材のコマ。args は [ファイル, 秒, 番号（負なら秒から決める）]。読めなければ元の物のまま。
		var args: Array = entry.get("args", [])
		if args.size() >= 3:
			var found := Assets.movie_ref(str(args[0]), float(args[1]), int(args[2]))
			if not found.is_empty():
				ref = found
		state.refs[int(entry.get("img", 0))] = ref
		state.object_image = int(entry.get("img", 0))
		return
	if loaded == "text":
		# 文字は専用の描く回に描く（絵を作る子画面の中で文字を描く）。大きさは Lua が測った値（args から同じ式で出せる）。
		var args: Array = entry.get("args", [])
		var laid := Assets.text_layout(args)
		var text_size := Vector2(int(laid.w), int(laid.h))
		if text_size.x >= 1.0 and text_size.y >= 1.0:
			var made: Variant = _open_pass(state, text_size, {"kind": "none"})
			if made != null:
				made.text = args
				made.closed = true
				ref = {"kind": "pass", "pass": made.id, "size": text_size, "region": Rect2(), "src": text_size}
		state.refs[int(entry.get("img", 0))] = ref
		state.object_image = int(entry.get("img", 0))
		return
	if loaded == "framebuffer":
		var area: Array = entry.get("args", [])
		if area.size() >= 4:
			ref = _frame_ref(state, Rect2(float(area[0]), float(area[1]), float(area[2]), float(area[3])),
				area.size() >= 5 and int(area[4]) != 0)
		state.refs[int(entry.get("img", 0))] = ref
		state.object_image = int(entry.get("img", 0))
		return
	if loaded == "layer":
		var wanted: Array = entry.get("args", [])
		if wanted.size() >= 2:
			ref = _frame_ref(state, Rect2(Vector2.ZERO, FRAME_SIZE), true, {"layer": int(wanted[0]), "after": int(wanted[1]) != 0})
		state.refs[int(entry.get("img", 0))] = ref
		state.object_image = int(entry.get("img", 0))
		return
	if str(entry.get("kind")) == "tempbuffer":
		var tmp: Variant = _buffer_of(state, "tmp")
		var args: Array = entry.get("args", [])
		if tmp != null and args.size() >= 4:
			ref = _read_ref(state, tmp.ref).duplicate()
			var base: Rect2 = ref.get("region", Rect2())
			var origin := base.position if base.has_area() else Vector2.ZERO
			ref.region = Rect2(origin + Vector2(float(args[0]), float(args[1])), Vector2(float(args[2]), float(args[3])))
			ref.size = ref.region.size
			if not base.has_area():
				ref.src = tmp.size
		elif tmp != null:
			ref = _read_ref(state, tmp.ref)
	state.refs[int(entry.get("img", 0))] = ref
	state.object_image = int(entry.get("img", 0))


static func _plan_copy(state: Dictionary, entry: Dictionary) -> void:
	var dst := str(entry.get("dst"))
	var src := str(entry.get("src"))
	var ref := {"kind": "none"}
	if src == "obj":
		ref = state.refs.get(state.object_image, ref)
	elif src.begins_with("image:"):
		ref = state.refs.get(int(entry.get("img", -1)), ref)
	elif src == "frm":
		# 下の絵の全体（透明度は保つ）。
		ref = _frame_ref(state, Rect2(Vector2.ZERO, FRAME_SIZE), true)
	elif state.buffers.has(src):
		ref = state.buffers[src].ref
	_read_ref(state, ref)
	if dst == "frm":
		# 物の出力へ、画面の左上に合わせて重ねる。
		if str(ref.kind) in ["pass", "texture", "solid"]:
			state.overlays.append({"kind": "copy", "ref": ref})
		return
	var size: Vector2 = _op_size(entry, ref.get("size", Vector2.ZERO))
	if dst == "obj":
		state.refs[int(entry.get("img", 0))] = ref
		state.object_image = int(entry.get("img", 0))
	elif dst != "frm":
		state.buffers[dst] = {"ref": ref, "size": size}


static func _plan_clear(state: Dictionary, entry: Dictionary) -> void:
	var buf := str(entry.get("buf"))
	if buf == "frm":
		if entry.has("color"):
			var frame_rgb := int(entry.color)
			state.overlays.append({"kind": "fill", "color": Color((frame_rgb >> 16 & 255) / 255.0,
				(frame_rgb >> 8 & 255) / 255.0, (frame_rgb & 255) / 255.0, 1.0)})
		else:
			state.warnings.append("clearbuffer(\"frm\") は色が無いと下の段を消せないので、何もしません")
		return
	var previous: Dictionary = state.buffers.get(buf, {})
	var size: Vector2 = _op_size(entry, previous.get("size", Vector2.ZERO))
	if size.x <= 0.0:
		size = Vector2.ONE
	var ref := _blank_ref(size)
	if entry.has("color"):
		var rgb := int(entry.color)
		ref = {"kind": "solid", "size": size, "region": Rect2(), "src": size,
			"color": Color((rgb >> 16 & 255) / 255.0, (rgb >> 8 & 255) / 255.0, (rgb & 255) / 255.0, 1.0)}
	if buf == "obj":
		state.refs[int(entry.get("img", 0))] = ref
		state.object_image = int(entry.get("img", 0))
	else:
		state.buffers[buf] = {"ref": ref, "size": size}


static func _plan_draw(state: Dictionary, entry: Dictionary) -> void:
	var target := str(entry.get("to", "frm"))
	var image: Dictionary = state.refs.get(int(entry.get("img", 0)), {"kind": "none"})
	if target == "frm":
		# まだ読めない絵（none）は、今までどおり物の元の絵で描く。
		var shown: Dictionary = image if str(image.kind) != "none" else {"kind": "input"}
		state.frm_refs.append(_read_ref(state, shown))
		return
	var v: Array = entry.get("v", [])
	if not state.buffers.has(target) or v.size() < 8 or str(image.kind) in ["none", "blank"]:
		return
	var buffer: Dictionary = state.buffers[target]
	var place := {"billboard": int(entry.get("billboard", 0))}
	for i in NUMBER_KEYS.size():
		place[NUMBER_KEYS[i]] = float(v[i])
	var blend := str(entry.get("blend", "none"))
	blend = BUFFER_BLEND_ALIAS.get(blend, blend)
	if not blend in BLEND_ORDER:
		blend = "none"
	var item := {"ref": _read_ref(state, image), "place": place, "blend": blend, "sampler": str(entry.get("sampler", "clip"))}
	var ref: Dictionary = buffer.ref
	var open_pass: Variant = null
	if str(ref.kind) == "pass" and not state.passes[int(ref.pass)].closed and not (ref.get("region", Rect2()) as Rect2).has_area():
		open_pass = state.passes[int(ref.pass)]
	if open_pass == null:
		open_pass = _open_pass(state, buffer.size, ref)
		if open_pass == null:
			return
		buffer.ref = {"kind": "pass", "pass": open_pass.id, "size": buffer.size, "region": Rect2(), "src": buffer.size}
	open_pass.items.append(item)


# 画素の差分（段階3b）。その時点のバッファの絵を敷いた新しい描く回に、差分を重ねる。
# obj は新しい物の画像（img）になり、tmp・cache は今の絵がその回になる。frm は _plan_frame_pixels。
static func _plan_pixels(state: Dictionary, entry: Dictionary) -> void:
	var buf := str(entry.get("buf"))
	if not entry.has("hash"):
		return
	if buf == "frm":
		_plan_frame_pixels(state, entry)
		return
	var size := _op_size(entry, Vector2.ZERO)
	if size.x < 1.0 or size.y < 1.0:
		return
	var base := {"kind": "none"}
	if buf == "obj":
		base = state.refs.get(int(entry.get("prev", 0)), base)
		if str(base.kind) == "none":
			base = {"kind": "input"}
	elif state.buffers.has(buf):
		base = state.buffers[buf].ref
	var made: Variant = _open_pass(state, size, {"kind": "none"})
	if made == null:
		if buf == "obj":
			state.refs[int(entry.get("img", 0))] = base
			state.object_image = int(entry.get("img", 0))
		return
	if not str(base.kind) in ["none", "blank"]:
		# 下地は左上を合わせる（大きさが違えば切り取る・透明で足す）。input（物の元の絵）は
		# ここでは大きさが分からないので中心合わせのまま（画素の関数は物と同じ大きさで開くので、ふつうは同じ大きさ）。
		var place := _still_place()
		var base_size: Vector2 = base.get("size", size)
		if str(base.kind) != "input":
			place.ox = (size.x - base_size.x) * 0.5
			place.oy = (size.y - base_size.y) * 0.5
		made.items.append({"ref": _read_ref(state, base), "place": place, "blend": "none", "sampler": "clip"})
	made.items.append({"ref": {"kind": "pixels", "hash": int(entry.hash), "size": size}, "place": _still_place(),
		"blend": "none", "sampler": "clip"})
	var ref := {"kind": "pass", "pass": made.id, "size": size, "region": Rect2(), "src": size}
	if buf == "obj":
		state.refs[int(entry.get("img", 0))] = ref
		state.object_image = int(entry.get("img", 0))
	else:
		state.buffers[buf] = {"ref": ref, "size": size}


# frm への画素の差分（段階3d）。画面と同じ大きさの透明な回に差分だけを置き、物の出力の上に重ねる（overlays の copy と同じ道）。
# 重ねるだけなので、下の段は消せない（透明を書いても下は見えたまま。9章の判断4）。差分は「書いた所の全部」なので、
# 前に出した frm の差分（同じ文の途中の分）はこれで置き換える。
static func _plan_frame_pixels(state: Dictionary, entry: Dictionary) -> void:
	var made: Variant = _open_pass(state, FRAME_SIZE, {"kind": "none"})
	if made == null:
		return
	made.items.append({"ref": {"kind": "pixels", "hash": int(entry.hash), "size": FRAME_SIZE}, "place": _still_place(),
		"blend": "none", "sampler": "clip"})
	made.closed = true
	for k in state.overlays.size():
		if bool(state.overlays[k].get("pixels", false)):
			state.overlays.remove_at(k)
			break
	state.overlays.append({"kind": "copy", "pixels": true,
		"ref": {"kind": "pass", "pass": made.id, "size": FRAME_SIZE, "region": Rect2(), "src": FRAME_SIZE}})


# 読み戻し（段階3c）。その時点のバッファの版を w×h（物の画素、左上が原点）の描く回にして、描かれた後に Drawer が CPU へ読む。
# 版がもうその大きさの描く回ならそのまま使う。読めない版（none）は透明の回にする（透明が読まれて「届いた」ことになる）。
# frm の読み戻しは下の絵を直接読む（3d）。
static func _plan_readback(state: Dictionary, entry: Dictionary) -> void:
	var buf := str(entry.get("buf"))
	if buf == "frm":
		# 下の絵（2h の子画面、段の項目の before）を Drawer が直接読む。描く回は要らない（3d）。
		state.reads.append({"frame": true, "pass": -1, "index": int(entry.get("n", 0)), "key": str(entry.get("key", "")),
			"w": int(FRAME_SIZE.x), "h": int(FRAME_SIZE.y)})
		return
	var size := _op_size(entry, Vector2.ZERO)
	if size.x < 1.0 or size.y < 1.0:
		return
	var ref: Dictionary = {"kind": "none"}
	if buf == "obj":
		ref = state.refs.get(state.object_image, ref)
	elif state.buffers.has(buf):
		ref = state.buffers[buf].ref
	var pass_id := -1
	if str(ref.kind) == "pass" and Vector2(ref.size) == size and not (ref.get("region", Rect2()) as Rect2).has_area():
		pass_id = int(ref.pass)
		_read_ref(state, ref)
	else:
		var made: Variant = _open_pass(state, size, ref)
		if made == null:
			return
		made.closed = true
		pass_id = int(made.id)
	state.reads.append({"pass": pass_id, "index": int(entry.get("n", 0)), "key": str(entry.get("key", "")),
		"w": int(size.x), "h": int(size.y)})


# 途中の effect の計画（4c。4d で plan_of からつないだ）。前の物の画像を読む、重さ w×h×(1＋段の数) の閉じた回を開く。
# item が無い命令は素通し。上限を超えて開けなかったら、効果を掛けずに前の画像を素通しにする。
static func _plan_effect(state: Dictionary, entry: Dictionary) -> void:
	var img: int = int(entry.get("img", 0))
	var prev: Dictionary = state.refs.get(int(entry.get("prev", 0)), {"kind": "input"})
	var item: Variant = entry.get("item")
	if not item is Dictionary or item.is_empty():
		state.refs[img] = prev
		state.object_image = img
		return
	var stages: int = ScriptEffects.stage_count(item)
	var w: int = int(entry.get("w", 0))
	var h: int = int(entry.get("h", 0))
	var made: Variant = _open_pass(state, Vector2(w, h), prev, 1 + stages)
	if made == null:
		state.refs[img] = prev
	else:
		made["effect"] = {"item": item, "half": Vector2(int(entry.get("w0", 0)), int(entry.get("h0", 0))) / 2.0,
			"t": float(entry.get("t", 0.0)), "len": float(entry.get("len", 0.0)), "stages": stages}
		made["closed"] = true
		var size := Vector2(w, h)
		state.refs[img] = {"kind": "pass", "pass": int(made.id), "size": size, "region": Rect2(), "src": size}
	state.object_image = img


# 作品のシェーダー（段階6d）。入力と出力の今の絵を、ちょうどの大きさの絵にしてから、出力の大きさの回に掛ける。
# blend が copy でなければ、もう1回使って前の絵に重ねる。回が開けなければ素通し。frm は物の出力の上に重ねる。
static func _plan_shader(state: Dictionary, entry: Dictionary) -> void:
	var buf := str(entry.get("buf"))
	var img := int(entry.get("img", 0))
	var size := _op_size(entry, Vector2.ZERO)
	var run: Variant = entry.get("run")
	var blend := str(entry.get("blend", "copy"))
	var prev: Dictionary = {"kind": "none"}
	if buf == "obj":
		prev = state.refs.get(int(entry.get("prev", 0)), {"kind": "input"})
		if str(prev.kind) == "none":
			prev = {"kind": "input"}
		# 失敗した時のために、先に素通しにしておく。
		state.refs[img] = prev
		state.object_image = img
	elif buf != "frm":
		if not state.buffers.has(buf):
			return
		prev = state.buffers[buf].ref
	if not run is Dictionary or size.x < 1.0 or size.y < 1.0:
		return
	var sources := {}
	for i in 4:
		sources["src%d" % i] = {"kind": "texture", "texture": ScriptShader.blank_texture()}
	var inputs: Array = entry.get("res", [])
	for i in mini(inputs.size(), 4):
		var input: Dictionary = inputs[i]
		var name := str(input.get("buf"))
		var ref: Dictionary = {"kind": "none"}
		if name == "random":
			ref = {"kind": "texture", "texture": ScriptShader.random_texture()}
		elif name == "obj":
			ref = state.refs.get(int(input.get("img", 0)), {"kind": "input"})
			if str(ref.kind) == "none":
				ref = {"kind": "input"}
		elif name == "frm":
			ref = _frame_ref(state, Rect2(Vector2.ZERO, FRAME_SIZE), true)
		elif state.buffers.has(name):
			ref = state.buffers[name].ref
		if name != "random":
			ref = _exact_ref(state, ref, _op_size(input, size))
		if ref.is_empty():
			return
		sources["src%d" % i] = ref
	var under := {}
	if blend != "copy":
		if buf == "frm":
			prev = _frame_ref(state, Rect2(Vector2.ZERO, FRAME_SIZE), true)
		under = _exact_ref(state, prev, size)
		if under.is_empty():
			return
	var params: Dictionary = run.params.duplicate()
	params["target_size"] = size
	var made: Dictionary = _shader_pass(state, size, run.shader, params, sources)
	if not made.is_empty() and blend != "copy":
		made = _shader_pass(state, size, UserBlendShader, {"mode": USER_BLENDS.get(blend, 1)},
			{"under_picture": under, "over_picture": made})
	if made.is_empty():
		return
	if buf == "frm":
		state.overlays.append({"kind": "copy", "ref": made})
	elif buf == "obj":
		state.refs[img] = made
	else:
		state.buffers[buf] = {"ref": made, "size": size}


# ref の絵を、大きさ size の1枚の「色に不透明度を掛けていない」値の絵（切り出しなし）にする（仕様 3.4）。開けなければ {}。
# 子画面に描いた絵は「色に不透明度を掛けた値」なので、写しながら割り戻す。シェーダーの出力と、ここで作った絵には
# "straight" の印を付け、二重に割らない（割らずにそのまま写す）。
static func _exact_ref(state: Dictionary, ref: Dictionary, size: Vector2) -> Dictionary:
	if _is_pixels_pass(state, ref):
		ref = _straight_pixels(state, ref)
		if ref.is_empty():
			return {}
	var straight := bool(ref.get("straight", false))
	if straight and str(ref.get("kind")) == "pass" and Vector2(ref.size) == size \
			and not (ref.get("region", Rect2()) as Rect2).has_area():
		return _read_ref(state, ref)
	var made: Variant = _open_pass(state, size, {"kind": "none"})
	if made == null:
		return {}
	made.closed = true
	var kind := str(ref.get("kind"))
	if kind == "solid":
		made.color = ref.color
	elif kind in ["pass", "input", "texture"]:
		# "texture"（乱数・透明）は、もともと掛けていない値。
		made.items.append({"ref": _read_ref(state, ref), "place": _still_place(),
			"blend": "copy" if straight or kind == "texture" else "straight", "sampler": "clip"})
	return {"kind": "pass", "pass": made.id, "size": size, "region": Rect2(), "src": size, "straight": true}


# 画素の差分を最後に重ねた回か。下地（掛けた値）と差分（掛けていない値）が混ざっている。
static func _is_pixels_pass(state: Dictionary, ref: Dictionary) -> bool:
	if str(ref.get("kind")) != "pass" or bool(ref.get("straight", false)):
		return false
	var items: Array = state.passes[int(ref.pass)].items
	return not items.is_empty() and str(items[items.size() - 1].ref.kind) == "pixels"


# 画素の差分の回を、下地だけ割り戻して作り直す（差分は割らない）。切り出し（region）は残す。開けなければ {}。
static func _straight_pixels(state: Dictionary, ref: Dictionary) -> Dictionary:
	var source: Dictionary = state.passes[int(ref.pass)]
	var items := []
	for item: Dictionary in source.items:
		var copy := item.duplicate()
		if str(item.ref.kind) != "pixels":
			var base: Dictionary = item.ref
			if _is_pixels_pass(state, base):
				base = _straight_pixels(state, base)
				if base.is_empty():
					return {}
			copy.ref = base
			copy.blend = "copy" if bool(base.get("straight", false)) or str(base.kind) == "texture" else "straight"
		items.append(copy)
	var made: Variant = _open_pass(state, Vector2(source.size), {"kind": "none"})
	if made == null:
		return {}
	made.closed = true
	made.color = source.color
	made.items = items
	var result := ref.duplicate()
	result.pass = made.id
	result.straight = true
	return result


# 作品のシェーダーを掛ける回を開く。sources は uniform の名前 → 絵の参照（pass か texture）。開けなければ {}。
static func _shader_pass(state: Dictionary, size: Vector2, shader: Shader, params: Dictionary, sources: Dictionary) -> Dictionary:
	var made: Variant = _open_pass(state, size, {"kind": "none"})
	if made == null:
		return {}
	made.closed = true
	made["shader"] = {"shader": shader, "params": params, "sources": sources}
	return {"kind": "pass", "pass": made.id, "size": size, "region": Rect2(), "src": size, "straight": true}


# 新しい描く回。前の絵 base を下に敷く。上限を超えたら null（描かない）。
static func _open_pass(state: Dictionary, size: Vector2, base: Dictionary, weight := 1) -> Variant:
	if size.x < 1.0 or size.y < 1.0:
		return null
	if state.passes.size() >= PASS_LIMIT:
		state.warnings.append("描く回が %d を超えたので、残りは描きません" % PASS_LIMIT)
		return null
	var pixels := int(size.x) * int(size.y) * weight
	if state.pixels + pixels > OBJECT_PIXEL_LIMIT:
		state.warnings.append("1つの物の仮想バッファの画素が %d を超えたので、残りは描きません" % OBJECT_PIXEL_LIMIT)
		return null
	state.pixels += pixels
	var created := {"id": state.passes.size(), "size": Vector2i(size), "color": Color(0, 0, 0, 0), "items": [], "closed": false}
	match str(base.kind):
		"solid":
			created.color = base.color
		"pass", "input", "texture":
			created.items.append({"ref": _read_ref(state, base), "place": _still_place(), "blend": "none", "sampler": "clip"})
	state.passes.append(created)
	return created


# 動かさない描き方（バッファの中心に、そのままの大きさで）。
static func _still_place() -> Dictionary:
	return {"ox": 0.0, "oy": 0.0, "oz": 0.0, "zoom": 1.0, "alpha": 1.0, "rx": 0.0, "ry": 0.0, "rz": 0.0, "billboard": 0}


# roots（frm に描く絵）から読まれていく回だけを、作った順に返す（使われない回は描かない）。
static func _reachable(passes: Array, roots: Array) -> Array:
	var needed := {}
	var stack: Array = []
	for ref: Variant in roots:
		if ref is Dictionary and str(ref.get("kind")) == "pass":
			stack.append(int(ref.pass))
	while not stack.is_empty():
		var id: int = stack.pop_back()
		if needed.has(id):
			continue
		needed[id] = true
		for item: Dictionary in passes[id].items:
			if str(item.ref.kind) == "pass":
				stack.append(int(item.ref.pass))
		if passes[id].has("shader"):
			for ref: Dictionary in passes[id].shader.sources.values():
				if str(ref.kind) == "pass":
					stack.append(int(ref.pass))
	var result := []
	for built: Dictionary in passes:
		if needed.has(built.id):
			var kept := {"id": built.id, "size": built.size, "color": built.color, "items": built.items,
				"text": built.get("text", [])}
			if built.has("effect"):
				kept["effect"] = built.effect
			if built.has("shader"):
				kept["shader"] = built.shader
			result.append(kept)
	return result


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
	# 引数の形の drawpoly をまとめた束は、四角形ごとの透明度を持つ（無ければ全体の alpha）。
	var alphas: PackedFloat64Array = poly.get("alphas", PackedFloat64Array())
	# 四角形の表（layout が "rows"）は、1行が「位置×4 → UV（色）×4 → 法線×4」の並び。ほかは頂点ごとの並び。
	var rows := str(poly.get("layout", "")) == "rows"
	var row_size := corners * stride
	var attribute := 4 if solid else 2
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
		var face_alpha := alpha
		if index < alphas.size():
			face_alpha = clampf(alphas[index], 0.0, 1.0)
			# 透明な面は描いても見えないので飛ばす（星・雪の消えている粒）。
			if face_alpha <= 0.0:
				continue
		var positions := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		var ok := true
		for corner in corners:
			var at := (index * corners + corner) * stride
			var extra := at + 3
			if rows:
				at = index * row_size + corner * 3
				extra = index * row_size + 12 + corner * attribute
			var position := Vector3(data[at], data[at + 1], data[at + 2])
			if not (is_finite(position.x) and is_finite(position.y) and is_finite(position.z)) or base_depth + position.z <= 1.0:
				ok = false
				break
			positions.append(position)
			if solid:
				uvs.append(Vector2.ZERO)
				colors.append(_straight_color(data[extra], data[extra + 1], data[extra + 2], data[extra + 3], face_alpha))
			else:
				var uv := Vector2(data[extra], data[extra + 1])
				if whole_image:
					uv = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)][corner]
				elif pixel_uv:
					uv = Vector2(uv.x / size_u, uv.y / size_v)
				uvs.append(uv)
				colors.append(Color(1.0, 1.0, 1.0, face_alpha))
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
# 先頭に仮想バッファの描く回（{"buffers": …}）があれば、BufferPass（自前の子画面）に描いて、その絵を Group が貼る。
class Drawer extends Control:
	# 子画面の画素の合計（canvas 全体で 33,554,432 まで）。Drawer ごとの使用量を覚える。
	static var _pixel_use := {}
	static var _over_logged := false
	# 差分の ImageTexture の数（Drawer ごと）。ScriptRender.pixel_texture_count が合計する。
	static var _pixel_count := {}
	var _pixel_cache := {}
	# 効果の回の鎖（4d）。鍵は子画面の番号、値は効果の鎖。chain_script・loader は効果の鎖が渡す。
	static var _chain_use := {}
	var chain_script: Script = null
	var loader := Callable()
	var _chains := {}
	var _groups: Array[Control] = []
	var _slots: Array[BufferPass] = []
	var _textures := {}
	var _spec: Dictionary = {}
	var _after: Texture2D
	var _below: Texture2D
	var _second := false
	# 読み戻し（段階3c）：段が渡す店、読む物の一覧、描き終わった後に読む印。
	var _store: Pixels.Store = null
	var _reads: Array = []
	var _read_pending := false

	func show_pieces(list: Array, before_image: Texture2D, after_image: Texture2D, figure_image: Texture2D) -> void:
		var rest := list
		var spec := {}
		var tables := {}
		_store = null
		if not list.is_empty() and list[0] is Dictionary and list[0].has("buffers"):
			spec = list[0].buffers
			# 店（読み戻しの持ち主）も比べる値に残さない。
			if list[0].has("store"):
				_store = list[0].store
				list[0].erase("store")
			# 差分の Image は比べる値（呼び出し側の values）に残さない。
			if list[0].has("tables"):
				tables = list[0].tables
				list[0].erase("tables")
			rest = list.slice(1)
		# 下の絵（段階2h）は、段の項目の before として canvas が渡す。
		_update_buffers(spec, after_image, before_image, tables)
		var resolved := []
		for piece: Dictionary in rest:
			if str(piece.get("source", "")) == "buffer":
				var texture: Texture2D = _textures.get(int(piece.pass))
				if texture == null:
					continue
				var copy := piece.duplicate()
				copy["texture"] = texture
				resolved.append(copy)
			else:
				resolved.append(piece)
		_show_runs(resolved, before_image, after_image, figure_image)

	func _show_runs(list: Array, before_image: Texture2D, after_image: Texture2D, figure_image: Texture2D) -> void:
		var runs := []
		for piece: Dictionary in list:
			# 描画面の絵（物・下の絵）は透過を掛けた色で持つので、その写しは別のまとまりにして透過を掛けたまま重ねる。
			var premultiplied := Group.premultiplied_source(piece)
			if piece.has("mesh") or runs.is_empty() or runs[runs.size() - 1].has("mesh") \
					or bool(runs[runs.size() - 1].premultiplied) != premultiplied:
				runs.append(piece if piece.has("mesh") else {"pieces": [piece], "premultiplied": premultiplied})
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

	# 仮想バッファの子画面を、描く回の数に合わせる。内容か入力の絵が変わったときだけ描き直す。
	func _update_buffers(spec: Dictionary, after_image: Texture2D, below_image: Texture2D = null, tables := {}) -> void:
		var passes: Array = spec.get("passes", [])
		var mine := 0
		for built: Dictionary in passes:
			var weight := 1
			if _chained(built):
				weight += int(built.effect.get("stages", 0))
			mine += (built.size as Vector2i).x * (built.size as Vector2i).y * weight
		var others := 0
		for key: Variant in _pixel_use:
			if key != get_instance_id():
				others += int(_pixel_use[key])
		if others + mine > CANVAS_PIXEL_LIMIT:
			if not _over_logged:
				_over_logged = true
				print("[スクリプト制御] スクリプト用の子画面の画素が %d を超えたので、描きません" % CANVAS_PIXEL_LIMIT)
			passes = []
			mine = 0
		if mine > 0:
			_pixel_use[get_instance_id()] = mine
		else:
			_pixel_use.erase(get_instance_id())
		# 時間で動く効果は t が spec に入るので、回の子画面も毎コマ描き直す。回の中身が同じ場合だけ省くことも考えたが、
		# 効果の出力は後ろの回が絵として読み、描く順番も「入力の絵と同じコマに決まっていない」ため（rearm の2回描き）、
		# 後ろの回・鎖・読み戻しの描き直しを回ごとに分けると取りこぼしが出る。数も上限（重さ）で抑えているので、まとめて描き直す。
		var changed := spec != _spec or not is_same(after_image, _after) or not is_same(below_image, _below)
		_spec = spec
		_after = after_image
		_below = below_image
		_reads = spec.get("reads", []) if not passes.is_empty() or _only_frame_reads(spec) else []
		# 下の絵を読む物（3d）で、下の絵がまだ無いとき：読めないので待ちを外す（下の絵ができたら changed で読み直す）。
		if below_image == null and _store != null:
			for read: Dictionary in _reads:
				if bool(read.get("frame", false)):
					_store.fail(str(read.key), int(read.index), int(read.w), int(read.h))
		# 二相の1：効果の回でなくなった番号の鎖は、先に外す。そのあと子画面の数をそろえる。
		for key: Variant in _chains.keys():
			if int(key) >= passes.size() or not _chained(passes[int(key)]):
				_release_chain(int(key))
		_fit_slots(passes.size())
		_textures.clear()
		if below_image != null:
			_textures[FRAME_PASS] = below_image
		# ほかの段の物の絵（2i）。鍵は描く回の番号。
		var layer_textures: Variant = spec.get("layers", {})
		if layer_textures is Dictionary:
			for number: Variant in layer_textures:
				if layer_textures[number] is Texture2D:
					_textures[int(number)] = layer_textures[number]
		# 二相の2：効果の回は、鎖があれば鎖の出力。無ければまだ入れない。
		for i in passes.size():
			if _chained(passes[i]):
				if _chains.has(i):
					_textures[int(passes[i].id)] = _chains[i].output
			else:
				_textures[int(passes[i].id)] = _slots[i].get_texture()
		_update_pixels(passes, tables)
		# 二相の3：番号の順に show_spec（大きさが決まる）。効果の回はその後で鎖を sync し、出力を入れ直す。
		for i in passes.size():
			var built: Dictionary = passes[i]
			var drawn := built
			if built.has("effect"):
				# 時刻は鎖へ渡す値。子画面の絵の比べ値には入れない（時間で動く効果で毎コマ作り直さないため）。
				drawn = built.duplicate()
				drawn.erase("effect")
			if _slots[i].show_spec(drawn, _textures, after_image):
				changed = true
			if _chained(built):
				if _sync_chain(i, built, _slots[i]):
					changed = true
				_textures[int(built.id)] = _chains[i].output
		_chain_use[get_instance_id()] = _chains.size()
		if _chains.is_empty():
			_chain_use.erase(get_instance_id())
		if changed and (not passes.is_empty() or not _reads.is_empty()):
			rearm()

	# 効果の回で、鎖で掛けるか（鎖の部品が渡されていて、効果の段がある）。
	func _chained(built: Dictionary) -> bool:
		if chain_script == null or not built.has("effect"):
			return false
		return int(built.effect.get("stages", 0)) > 0

	# 効果の回 i の鎖を（無ければ作って）sync する。作り直したら true。
	func _sync_chain(i: int, built: Dictionary, slot: BufferPass) -> bool:
		if not _chains.has(i):
			_chains[i] = chain_script.new()
		var effect: Dictionary = built.effect
		var parent: Node = self if i == _slots.size() - 1 else _slots[i + 1]
		var half: Vector2 = effect.half
		var basis := Transform2D(Vector2(1, 0), Vector2(0, 1), Vector2(built.size) / 2.0)
		return bool(_chains[i].sync(parent, slot, self, [effect.item], basis, {}, loader, half,
				float(effect.get("t", 0.0)), float(effect.get("len", 0.0))))

	func _release_chain(i: int) -> void:
		if _chains.has(i):
			_chains[i].release()
			_chains.erase(i)

	# 読む物が全部 frm の読み戻しか（描く回が無くても読む。3d）。
	func _only_frame_reads(spec: Dictionary) -> bool:
		var reads: Array = spec.get("reads", [])
		if reads.is_empty():
			return false
		for read: Dictionary in reads:
			if not bool(read.get("frame", false)):
				return false
		return true

	# 差分・印の ImageTexture を、hash が同じなら使い回し、使わなくなった物は捨てる。
	func _update_pixels(passes: Array, tables: Dictionary) -> void:
		var kept := {}
		for built: Dictionary in passes:
			for piece: Dictionary in built.pieces:
				if str(piece.source) != "pixels":
					continue
				var key := int(piece.hash)
				if kept.has(key):
					continue
				if _pixel_cache.has(key):
					kept[key] = _pixel_cache[key]
				elif tables.has(key):
					var table: Dictionary = tables[key]
					kept[key] = {"diff": ImageTexture.create_from_image(table.image),
						"mask": ImageTexture.create_from_image(table.mask)}
		_pixel_cache = kept
		for key: int in kept:
			_textures["d%d" % key] = kept[key].diff
			_textures["m%d" % key] = kept[key].mask
		if kept.is_empty():
			_pixel_count.erase(get_instance_id())
		else:
			_pixel_count[get_instance_id()] = kept.size() * 2

	# 子画面の数を needed にそろえる。後ろの回が前の回を子に持つ形（内側が先に描かれる）につなぐ。
	func _fit_slots(needed: int) -> void:
		while _slots.size() < needed:
			_slots.append(BufferPass.new())
		for i in needed:
			var parent: Node = self if i == needed - 1 else _slots[i + 1]
			var slot := _slots[i]
			if _chains.has(i):
				# 鎖のある番号は、子画面でなく鎖の root を新しい親へ移す（あとで親の子画面を捨てても巻き込まれない）。
				var root: Node = _chains[i].root
				if root != null and is_instance_valid(root) and root.get_parent() != parent:
					if root.get_parent() != null:
						root.get_parent().remove_child(root)
					parent.add_child(root)
				continue
			if slot.get_parent() != parent:
				if slot.get_parent() != null:
					slot.get_parent().remove_child(slot)
				parent.add_child(slot)
		while _slots.size() > needed:
			_release_chain(_slots.size() - 1)
			var extra: BufferPass = _slots.pop_back()
			if extra.get_parent() != null:
				extra.get_parent().remove_child(extra)
			extra.release()
			extra.queue_free()

	# 次のコマで子画面を描き直す。入力の絵と同じコマに描かれる順番が決まっていないので、もう1コマ後にもう一度描く。
	func rearm() -> void:
		for slot: BufferPass in _slots:
			slot.render_target_update_mode = SubViewport.UPDATE_ONCE
		for chain: Variant in _chains.values():
			chain.arm()
		var waits := not _slots.is_empty() or not _reads.is_empty()
		if not _reads.is_empty() and waits:
			_read_pending = true
		if not _second and waits and not RenderingServer.frame_post_draw.is_connected(_again):
			_second = true
			RenderingServer.frame_post_draw.connect(_again, CONNECT_ONE_SHOT | CONNECT_DEFERRED)

	func _again() -> void:
		_second = false
		if not is_inside_tree() or (_slots.is_empty() and _reads.is_empty()):
			return
		for slot: BufferPass in _slots:
			slot.render_target_update_mode = SubViewport.UPDATE_ONCE
		for chain: Variant in _chains.values():
			chain.arm()
		var stage := get_viewport()
		if stage is SubViewport:
			stage.render_target_update_mode = SubViewport.UPDATE_ONCE
		# 2回目の描き直しが終わった後に読み戻す（入力の絵が揃ってから）。
		if _read_pending and not RenderingServer.frame_post_draw.is_connected(_read_back):
			RenderingServer.frame_post_draw.connect(_read_back, CONNECT_ONE_SHOT)

	# 描き終わった子画面を CPU へ読み、店の読み戻しの記憶に入れる。1コマの枠（店が数える）を超えた分は読まない。
	# 読み方：描画デバイスがあれば待たずに非同期で（texture_get_data_async）、無ければ（互換の描画方式）get_image()。
	func _read_back() -> void:
		_read_pending = false
		if _store == null:
			return
		if not is_inside_tree():
			_fail_all()
			return
		var passes: Array = _spec.get("passes", [])
		for read: Dictionary in _reads:
			if bool(read.get("frame", false)):
				_read_frame(read)
				continue
			var slot: BufferPass = null
			for i in mini(passes.size(), _slots.size()):
				if int(passes[i].id) == int(read.pass):
					slot = _slots[i]
					break
			var key := str(read.key)
			var index := int(read.index)
			var w := int(read.w)
			var h := int(read.h)
			if slot == null:
				_store.fail(key, index, w, h)
				continue
			if not _store.allow_read(key, index, w, h):
				continue
			# 効果の回では鎖の出力（回の子画面と同じ大きさ）を読む。
			var texture: Texture2D = _textures.get(int(read.pass), slot.get_texture())
			var device := RenderingServer.get_rendering_device()
			if device != null:
				var source := RenderingServer.texture_get_rd_texture(texture.get_rid())
				# 店（RefCounted）の関数に束縛する。届く前に Drawer が解放されても呼び出しは安全。
				if source.is_valid() and device.texture_get_data_async(source, 0, _store.receive.bind(key, index, w, h)) == OK:
					continue
			# 非同期が使えなかった（OK でなかった）ので get_image() に切り替える。待ちは remember か fail が外す。
			var image := texture.get_image()
			if image != null and image.get_width() == w and image.get_height() == h:
				_store.remember(key, index, image)
			else:
				_store.fail(key, index, w, h)

	# 下の絵（段の項目の before、2h の子画面）を CPU へ読む（3d）。子画面は画面の大きさなので、1920×1080 に拡大・縮小して覚える。
	func _read_frame(read: Dictionary) -> void:
		var key := str(read.key)
		var index := int(read.index)
		var w := int(read.w)
		var h := int(read.h)
		if _below == null:
			_store.fail(key, index, w, h)
			return
		if not _store.allow_read(key, index, w, h):
			return
		var from := _below.get_size()
		var device := RenderingServer.get_rendering_device()
		if device != null:
			var source := RenderingServer.texture_get_rd_texture(_below.get_rid())
			if source.is_valid() and device.texture_get_data_async(source, 0,
					_store.receive_scaled.bind(key, index, int(from.x), int(from.y), w, h)) == OK:
				return
		var image := _below.get_image()
		if image == null or image.is_empty():
			_store.fail(key, index, w, h)
			return
		if image.get_width() != w or image.get_height() != h:
			image = image.duplicate()
			image.convert(Image.FORMAT_RGBA8)
			image.resize(w, h, Image.INTERPOLATE_NEAREST)
		_store.remember(key, index, image)

	# 読み戻しを諦める：読む物すべての待ちを外す。
	func _fail_all() -> void:
		for read: Dictionary in _reads:
			_store.fail(str(read.key), int(read.index), int(read.w), int(read.h))

	# 子を全部捨てる（段が作り直されるとき・物が消えるとき・作品を出し直すとき）。参照もすべて手放す。
	func release() -> void:
		for group: Control in _groups:
			remove_child(group)
			group.queue_free()
		_groups.clear()
		for key: Variant in _chains.keys():
			_release_chain(int(key))
		_fit_slots(0)
		_textures.clear()
		_chain_use.erase(get_instance_id())
		_spec = {}
		_after = null
		_below = null
		_pixel_cache = {}
		_reads = []
		_read_pending = false
		_store = null
		_pixel_count.erase(get_instance_id())
		_pixel_use.erase(get_instance_id())

	func _exit_tree() -> void:
		_chain_use.erase(get_instance_id())
		_pixel_use.erase(get_instance_id())
		_pixel_count.erase(get_instance_id())


# 仮想バッファの1つの描く回。自前の子画面（SubViewport）に、前の絵を敷いてから四角を順に描く。
class BufferPass extends SubViewport:
	var _spec: Dictionary = {}
	var _used := {}
	var _input: Texture2D
	# 作品のシェーダーだけの回の、描いている四角の材質（定数だけ変わった時に作り直さず値を入れ直す）。
	var _shader_material: ShaderMaterial = null

	func _init() -> void:
		transparent_bg = true
		disable_3d = true
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR

	# 描く内容 built（buffer_spec の1回分）を受け取る。変わったら true（描き直しが要る）。
	func show_spec(built: Dictionary, textures: Dictionary, input: Texture2D) -> bool:
		if built == _spec and textures == _used and is_same(input, _input):
			return false
		if textures == _used and is_same(input, _input) and _retune(built):
			_spec = built
			return true
		_spec = built
		_used = textures.duplicate()
		_input = input
		size = built.size
		_rebuild(built)
		return true

	# シェーダーだけの回で、変わったのが定数だけなら、今の材質に値を入れ直す（段階6の仕上げ。時間で動く定数で毎コマ作り直さない）。
	func _retune(built: Dictionary) -> bool:
		if _shader_material == null or _spec.is_empty() or built.size != _spec.size or built.color != _spec.color:
			return false
		var pieces: Array = built.pieces
		var before: Array = _spec.pieces
		if pieces.size() != 1 or before.size() != 1 or str(pieces[0].source) != "shader" or str(before[0].source) != "shader":
			return false
		var run: Dictionary = pieces[0].run
		var old: Dictionary = before[0].run
		if not is_same(run.shader, old.shader) or run.sources != old.sources or run.params.keys() != old.params.keys():
			return false
		for key: String in run.params:
			if run.params[key] != old.params[key]:
				_shader_material.set_shader_parameter(key, run.params[key])
		return true

	func _rebuild(built: Dictionary) -> void:
		_clear_layers()
		_shader_material = null
		var fill: Color = built.color
		if fill.a > 0.0:
			var back := ColorRect.new()
			back.color = fill
			back.size = Vector2(size)
			back.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(back)
		# 文字の回：文字の描き方は cutscene_script_assets.gd の text_layout が決める（測るのと同じ結果）。
		if not (built.get("text", []) as Array).is_empty():
			var painter := TextPainter.new()
			painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
			painter.size = Vector2(size)
			painter.laid = Assets.text_layout(built.text)
			add_child(painter)
		var layer: BufferLayer = null
		var last_key := ""
		for piece: Dictionary in built.pieces:
			if str(piece.source) == "shader":
				_add_shader(piece.run)
				continue
			var texture := _texture_of(piece)
			if texture == null and str(piece.source) != "solid":
				continue
			var blend := str(piece.blend)
			var custom := BLEND_ORDER.find(blend) > 3
			var key := "%s|%s|%s|%s" % [piece.source, piece.get("pass", piece.get("tex_id", piece.get("hash", -1))), piece.dot, blend]
			if layer == null or custom or key != last_key:
				if custom:
					# 下の絵を読む合成は、その直前までの絵を写してから重ねる。
					var snapshot := BackBufferCopy.new()
					snapshot.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
					add_child(snapshot)
				layer = BufferLayer.new()
				layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
				layer.size = Vector2(size)
				layer.image = texture
				layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if piece.dot else CanvasItem.TEXTURE_FILTER_PARENT_NODE
				layer.material = _pixel_material(piece) if str(piece.source) == "pixels" else _material_of(blend)
				add_child(layer)
				last_key = "" if custom else key
			layer.items.append(piece)
			layer.queue_redraw()

	# 作品のシェーダーの回（段階6d）：回いっぱいの四角を、そのシェーダーで描く。
	func _add_shader(run: Dictionary) -> void:
		var drawing := ShaderMaterial.new()
		drawing.shader = run.shader
		for key: String in run.params:
			drawing.set_shader_parameter(key, run.params[key])
		for key: String in run.sources:
			var ref: Dictionary = run.sources[key]
			var texture: Texture2D = _used.get(int(ref.pass)) if str(ref.kind) == "pass" else ref.texture
			drawing.set_shader_parameter(key, texture)
		var sheet := ShaderSheet.new()
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet.size = Vector2(size)
		sheet.material = drawing
		if (_spec.pieces as Array).size() == 1:
			_shader_material = drawing
		add_child(sheet)

	func _texture_of(piece: Dictionary) -> Texture2D:
		if str(piece.source) == "pixels":
			return _used.get("d%d" % int(piece.hash))
		if str(piece.source) == "buffer":
			return _used.get(int(piece.pass))
		if str(piece.source) == "after":
			return _input
		if str(piece.source) == "texture":
			return piece.get("texture")
		return null

	# 画素の差分：印が 0 の所は捨て、残りは差分の色をそのまま書く（透明度も置き換え）。
	func _pixel_material(piece: Dictionary) -> Material:
		var mask: Texture2D = _used.get("m%d" % int(piece.hash))
		var drawing := ShaderMaterial.new()
		drawing.shader = PixelsShader
		drawing.set_shader_parameter("mask", mask)
		return drawing

	func _material_of(blend: String) -> Material:
		if blend == "copy" or blend == "straight":
			var exact := ShaderMaterial.new()
			exact.shader = CopyShader
			# "straight" は、不透明度を掛けた値を割り戻して書く（作品のシェーダーの入力）。
			exact.set_shader_parameter("unpremultiply", blend == "straight")
			return exact
		var mode := BLEND_ORDER.find(blend)
		if mode <= 0:
			return null
		if mode <= 3:
			var simple := CanvasItemMaterial.new()
			simple.blend_mode = [CanvasItemMaterial.BLEND_MODE_MIX, CanvasItemMaterial.BLEND_MODE_ADD,
				CanvasItemMaterial.BLEND_MODE_SUB, CanvasItemMaterial.BLEND_MODE_MUL][mode]
			return simple
		var mixing := ShaderMaterial.new()
		mixing.shader = BlendShader
		mixing.set_shader_parameter("blend_mode", mode)
		return mixing

	func _clear_layers() -> void:
		for child: Node in get_children():
			if not child is SubViewport:
				remove_child(child)
				child.queue_free()

	# 参照を全部手放す（子画面の中身も捨てる）。
	func release() -> void:
		_clear_layers()
		_shader_material = null
		_spec = {}
		_used = {}
		_input = null


# 文字を描く部品（段階2f）。text_layout の結果どおりに、装飾（影・縁取り）の下絵を先に描いてから文字を重ねる。
class TextPainter extends Control:
	var laid: Dictionary = {}

	func _draw() -> void:
		var deco := int(laid.get("deco", 0))
		var thickness := int(laid.get("thickness", 0))
		var shadow := int(laid.get("shadow", 0))
		for line: Dictionary in laid.get("lines", []):
			var base_y := float(line.base)
			for run: Dictionary in line.runs:
				var at := Vector2(float(line.x) + float(run.x), base_y)
				var font: Font = run.font
				var edge: Color = run.edge
				if shadow > 0:
					var shade := edge
					if deco == 2:
						shade.a *= 0.5
					draw_string(font, at + Vector2(shadow, shadow), run.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(run.size), shade)
				if deco == 6:
					for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
						draw_string(font, at + corner, run.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(run.size), edge)
				if thickness > 0:
					draw_string_outline(font, at, run.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(run.size), thickness, edge)
				draw_string(font, at, run.text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(run.size), run.ink)


# 回いっぱいの四角（UV は 0〜1）。作品のシェーダーの回が使う。
class ShaderSheet extends Control:
	func _draw() -> void:
		var points := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0.0), size, Vector2(0.0, size.y)])
		var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		draw_polygon(points, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uvs)


# 1つのまとまり（同じ絵・サンプラー・合成モード）の四角を描く。
class BufferLayer extends Control:
	var items: Array = []
	var image: Texture2D

	func _draw() -> void:
		for piece: Dictionary in items:
			var points: PackedVector2Array = piece.points
			var colors := PackedColorArray()
			colors.resize(points.size())
			colors.fill(piece.color)
			draw_polygon(points, colors, piece.uvs, image)


# 1つのまとまり。draw の四角（polygons）か、drawpoly の三角形の束（mesh）を描く。
# 描画面の絵（物の絵 after・下の絵 before・figure）は透過を掛けた色で持つ。普通の重ね方では透過がもう一度掛かり、
# 半透明の所が暗く薄くなるので、その絵の写しは透過を掛けたまま重ねる（頂点の色も同じ形にする）。
# 読み込んだ絵・仮想バッファ・塗りは今までどおり普通の重ね方。
class Group extends Control:
	static var _premultiplied_material: CanvasItemMaterial

	static func premultiplied_source(piece: Dictionary) -> bool:
		return str(piece.get("source", "figure")) in ["after", "before", "figure"]

	static func _premultiplied() -> CanvasItemMaterial:
		if _premultiplied_material == null:
			_premultiplied_material = CanvasItemMaterial.new()
			_premultiplied_material.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
		return _premultiplied_material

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
			material = _premultiplied() if bool(run.get("premultiplied", false)) else null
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
				"buffer", "texture":
					image = piece.get("texture")
				"solid":
					image = null
			if image == null and String(piece.get("source", "")) != "solid":
				continue
			var points: PackedVector2Array = piece.points
			var color: Color = piece.get("color", Color.WHITE)
			if material != null:
				color = Color(color.r * color.a, color.g * color.a, color.b * color.a, color.a)
			var colors := PackedColorArray()
			colors.resize(points.size())
			colors.fill(color)
			draw_polygon(points, colors, piece.uvs, image)
