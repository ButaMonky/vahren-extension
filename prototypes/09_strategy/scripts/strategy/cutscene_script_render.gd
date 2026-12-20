# スクリプト制御の「描き手」（#2673 段階2b）。
# Lua の文は絵を作らず、「描く命令の並び（描画リスト）」を返すだけ。この部品は、その並びを実際に描く形へ直す。
# 部品ごとに分けてあるので、後の小段（drawpoly・仮想バッファなど）は該当の部品を足す・差し替えるだけで済む。
#   1. make_stage     … 描画リストから、物のフィルタ効果の並びに入れる1つの段を作る（画面なし・計算だけ）。
#   2. places_of      … draw 1回ごとの「位置・拡大・傾き・不透明度」を、呼んだ時の値の差まで含めて1つにまとめる。
#   3. tilt_matrix    … X軸・Y軸の回転を、今の物（Cuts.standard_matrix）と同じ式の行列にする。
#   4. pieces         … 段の中身を、描画面の上の四角（絵の貼り先）の並びにする。描くのは cutscene_scene_pieces.gd。
#   5. blend_key      … スクリプトの合成モードの名前を、物の出力が持つ5種の名前に直す。
# 今は子画面（SubViewport）をこの部品では作らない（段そのものがフィルタ効果の描画面を1枚使う）。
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
const NUMBER_KEYS := ["ox", "oy", "oz", "zoom", "alpha", "rx", "ry", "rz"]


# ---- 1. 段を作る ----
# result は ScriptControl.run の結果（_finish_list を通った後）。scale は最後に決まった物の拡大率。
# frm に描いていない文（draw_state が偽）は、元の物をそのまま出すので段を作らず、空の辞書を返す。
static func make_stage(result: Dictionary, scale: float) -> Dictionary:
	if not bool(result.get("draw_state", false)):
		return {}
	return {"kind": Filters.EFFECT, "enabled": true, "filter_name": TITLE, "filter_options": {}, "properties": {},
		"script_draw": {"places": places_of(result.get("list", [])), "scale": maxf(scale, 1e-3),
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
# basis は物の画素（中心が原点）→描画面の画素。surface は描画面の大きさ。
# 写しは物の中心の回りで拡大・回転して置くので、描画面の四隅を物の画素に戻してから動かし、また basis で写す。
static func pieces(item: Dictionary, basis: Transform2D, surface: Vector2) -> Array:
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
	return result


# ---- 5. 合成モード ----
# スクリプトの合成モード（"none"・"add"・数字など）を、物の出力の合成（Cuts.LAYER_BLENDS の鍵）にする。
static func blend_key(name: String) -> String:
	return OUTPUT_BLENDS.get(name, "normal")
