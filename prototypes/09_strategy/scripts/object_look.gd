# 物の「見た目の場面」（定義の look）：物の絵をカットエディター（AviUtl2 のように作った演出の編集画面）の場面に置き、
# 図形・テキスト・画像のレイヤー、フィルタ効果、合成モードを重ねて見た目を作る。作るのも描くのもカットエディターの部品。
#   look = {"scene": 場面のファイル（世界のフォルダから）, "base": 元の絵（世界のフォルダから）,
#           "glow": 加算のレイヤーだけを描いた絵（無ければ省く）, "glow_when": "always"（いつも）か "dark"（暗いときだけ）,
#           動きのある場面だけ "frames": コマ数, "fps": 速さ, "glow_frames": [光の絵のコマ]（物の絵の動きは台帳の anims の <ID>_look）}
#   保存のときに場面を一度だけ描いて（cutscene_frame_render.gd）、物の絵（image）と光の絵（glow）にする。
#   戦闘は焼いた絵を読むだけなので、重さは今までと同じ。加算のレイヤーは明かりと同じ足し算の層で重ねる（object_lights.gd）。
#   場面の枠は「元の絵の大きさ＋まわりの余白」。元の絵の中央が枠の中央で、足元の点は余白の分だけずれる。
#   向き・状態ごとの場面（定義の look_variants）：{"dir:1": {...}, "state:damaged": {...}} に同じ形（scene・base・base_foot・glow・glow_when）。
#   焼いた絵は今までの向きの絵（dirs[k].image）・状態の絵（states[st].image）に書くので、戦闘の描き方は変わらない。
extends RefCounted

const MARGIN := 48            # 新しく作る場面の、元の絵のまわりの余白（px）
const STAGE := Vector2(1920, 1080)   # カットエディターの舞台（場面の枠の中心が舞台の中心）
const BASE_ID := "object_base"       # 場面の中の、元の絵のレイヤーの ID


# 定義の look（無ければ空）
static func look_of(def: Dictionary) -> Dictionary:
	var raw: Variant = def.get("look")
	if not raw is Dictionary or String((raw as Dictionary).get("scene", "")) == "": return {}
	var out: Dictionary = (raw as Dictionary).duplicate()
	if String(out.get("glow_when", "always")) not in ["always", "dark"]: out["glow_when"] = "always"
	return out


static func resolve(folder: String, path: String) -> String:
	if path == "" or path.begins_with("res://") or path.is_absolute_path(): return path
	return folder.path_join(path)


# 向き・状態ごとの場面（無ければ空）。key は "dir:1"〜"dir:3"、"state:<状態の名前>"
static func variant_of(def: Dictionary, key: String) -> Dictionary:
	if key == "normal": return look_of(def)
	var all: Variant = def.get("look_variants")
	if not all is Dictionary: return {}
	var raw: Variant = (all as Dictionary).get(key)
	if not raw is Dictionary or String((raw as Dictionary).get("scene", "")) == "": return {}
	var out: Dictionary = (raw as Dictionary).duplicate()
	if String(out.get("glow_when", "always")) not in ["always", "dark"]: out["glow_when"] = "always"
	return out


# 置いた物の今の姿に合う光の絵の鍵：状態の場面 → 向きの場面 → ふだんの場面。光を出さないなら ""
#   state：ObjectStates.art_state の名前、has_dir_art：向きの絵（dirs）があるか
static func glow_key(def: Dictionary, state: String, dir: int, has_dir_art: bool) -> String:
	var glows: Dictionary = def.get("_glow_variants", {}) if def.get("_glow_variants") is Dictionary else {}
	if state != "normal" and state != "":
		var k := "state:" + state
		if glows.has(k): return k
		if state == "burnt" and glows.has("state:broken"): return "state:broken"
		if state in ["broken", "burnt"]: return ""
	if dir != 0:
		var dk := "dir:%d" % dir
		if glows.has(dk): return dk
		if has_dir_art: return ""
	return "normal" if def.get("_glow_img") is Image else ""


# 元の絵の大きさから、新しい場面（元の絵のレイヤーだけ）を作る
static func new_scene(base_size: Vector2i, base_path: String) -> Dictionary:
	var w := base_size.x + MARGIN * 2
	var h := base_size.y + MARGIN * 2
	return {"duration": 1.0, "layer_order": "free",
		"scene_settings": {"width": str(w), "height": str(h), "background": ""},
		"tracks": [{"id": BASE_ID, "name": "物の絵", "kind": "portrait", "layer": 1, "start": 0.0, "end": 1.0,
			"source": base_path, "keys": {}, "properties": {"x": STAGE.x * 0.5, "y": STAGE.y * 0.5, "scale": 1.0, "opacity": 1.0}}]}


# 場面の元の絵のレイヤーが指す絵を、今の元の絵（絶対パス）に合わせる（世界のフォルダを動かしても開けるように）
static func point_base(scene: Dictionary, base_path: String) -> void:
	for t: Variant in scene.get("tracks", []):
		if t is Dictionary and String(t.get("id", "")) == BASE_ID: t["source"] = base_path


# 場面の枠の大きさ
static func scene_size(scene: Dictionary) -> Vector2i:
	var s: Variant = scene.get("scene_settings")
	if not s is Dictionary: return Vector2i(STAGE)
	return Vector2i(maxi(1, int(String(s.get("width", "1920")).to_int())), maxi(1, int(String(s.get("height", "1080")).to_int())))


# 焼いた絵の足元の点：元の絵の足元 ＋（枠 − 元の絵）/ 2 ＋ 元の絵のレイヤーを動かした分
static func baked_foot(scene: Dictionary, base_size: Vector2i, base_foot: Vector2) -> Vector2:
	var frame := Vector2(scene_size(scene))
	var shift := Vector2.ZERO
	for t: Variant in scene.get("tracks", []):
		if t is Dictionary and String(t.get("id", "")) == BASE_ID:
			var p: Dictionary = t.get("properties", {})
			shift = Vector2(float(p.get("x", STAGE.x * 0.5)) - STAGE.x * 0.5, float(p.get("y", STAGE.y * 0.5)) - STAGE.y * 0.5)
	return base_foot + (frame - Vector2(base_size)) * 0.5 + shift


# 加算で重ねるレイヤー（戦闘では足し算の層で、周りの地面や兵も照らす）の ID
static func glow_tracks(scene: Dictionary) -> Array:
	var out: Array = []
	for t: Variant in scene.get("tracks", []):
		if t is Dictionary and String(t.get("blend", "normal")) == "add" and String(t.get("id", "")) != "": out.append(String(t.id))
	return out


# 読み込み：光の絵を def._glow_img に入れる（Library.prepare_def から）
# 動きのある場面は、光の絵のコマを def._glow_frames（[Image, ...]）にも入れる（速さは look.fps）
static func load_glow(def: Dictionary, folder: String, loader: Callable) -> void:
	var look := look_of(def)
	if look.is_empty() or String(look.get("glow", "")) == "": return
	var path := resolve(folder, String(look.glow))
	if not FileAccess.file_exists(path): return
	var img: Image = loader.call(path)
	if img != null and not img.is_empty(): def["_glow_img"] = img
	var frames: Variant = look.get("glow_frames")
	if frames is Array and (frames as Array).size() >= 2:
		var out: Array = []
		for f: Variant in frames:
			var p := resolve(folder, String(f))
			var fi: Image = loader.call(p) if FileAccess.file_exists(p) else null
			if fi == null or fi.is_empty(): return   # 一枚でも欠けたら止まった光にする
			out.append(fi)
		def["_glow_frames"] = out


# 向き・状態ごとの場面の光の絵を def._glow_variants（鍵 → Image）に入れる
static func load_variant_glows(def: Dictionary, folder: String, loader: Callable) -> void:
	var all: Variant = def.get("look_variants")
	if not all is Dictionary: return
	var out := {}
	var frame_sets := {}
	for key: String in all:
		var v := variant_of(def, key)
		if v.is_empty() or String(v.get("glow", "")) == "": continue
		var path := resolve(folder, String(v.glow))
		if not FileAccess.file_exists(path): continue
		var img: Image = loader.call(path)
		if img != null and not img.is_empty(): out[key] = img
		# 動きのある姿の光：コマの絵（そろわなければ使わない）
		var gf: Variant = v.get("glow_frames")
		if gf is Array and (gf as Array).size() >= 2:
			var frames: Array = []
			for fp: Variant in gf:
				var p2 := resolve(folder, String(fp))
				var fi: Image = loader.call(p2) if FileAccess.file_exists(p2) else null
				if fi == null or fi.is_empty(): break
				frames.append(fi)
			if frames.size() == (gf as Array).size(): frame_sets[key] = frames
	if not out.is_empty(): def["_glow_variants"] = out
	if not frame_sets.is_empty(): def["_glow_variant_frames"] = frame_sets
