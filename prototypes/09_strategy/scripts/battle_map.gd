# 戦場の地図（計算用）。画面のことは何も知らない。
# 位置はすべて「マス単位」（1マス＝1.0）。高さは整数（試作04では 0〜255、1単位＝画面で2px）。
extends RefCounted

signal cover_changed(cell: Vector2i)

var width := 0
var height := 0
var name := ""
var world := ""                      # どの世界の素材を主に使うか（素材ライブラリの世界の名前。空なら決めない）
var weather := ""                    # 既定の天気（data/strategy/rules.json の weathers の id。空なら天気なし）
var bgm := ""                        # 戦闘の曲の合図（data/audio の cues の名前。空なら自動で選ぶ）
const ObjectChildren := preload("res://scripts/object_children.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const Backdrop := preload("map_backdrop.gd")
var backdrop_image := ""             # 遠景の参照（地図の隣の ./名前.png。空なら遠景なし、#1793）
var backdrop_source := ""            # 遠景の画像の実際の場所（地図を開いた側が決める。ファイルには書かない）
var terrain: Array[String] = []      # マスごとの地形ID
const Surface := preload("map_surface.gd")
var cover := {}                      # マス番号 → 地面にかぶせる地形
var side := {}                       # マス番号 → 崖の縦の面に描く地形
var heights := PackedInt32Array()    # マスごとの高さ（0〜255）
const Footprint := preload("res://scripts/map_footprint.gd")
const TerrainAssets := preload("res://scripts/terrain_map_assets.gd")
const ObjectLoops := preload("res://scripts/object_loop_assets.gd")
var void_cells := PackedByteArray()
var borders:=preload("map_borders.gd").new()
var visual_threshold:=6
var moves: Dictionary={}
var sea := 64
var edge := PackedByteArray()        # マスごとの「岸の形」 0=自動（登れる差ならなだらか） 1=段差を残す
var blocked := PackedByteArray()     # 通れないオブジェクトが置かれたマス = 1（歩きのユニットは入れない）
signal auto_objects_changed(region: Rect2i)
var variation_seed := 0              # 景観の変化に使う地図の種。省略した地図は0
const Variants := preload("terrain_variants.gd")
var visual_seed := 0                 # 地形画像専用の種。景観の炎や戦闘の乱数とは独立
var variant_pins := {}               # マス番号 → 上面・崖面の対象地形と固定素材
var variant_origin := Vector2i.ZERO  # 詳細表示で切り出した地図の元の座標
var variant_sampler := Variants.new()
var has_tile_variants: bool:
	get: return not variant_pins.is_empty() or not variant_sampler.is_empty()
var auto_exclusions := {}            # 自動の物を再配置しないマス番号
var show_auto_objects := true
var show_terrain_blend := true        # 地形表示の設定。地図ファイルには書き込まない。
var auto_placement                   # 地形から作った物はマスごとの軽い配列に保持する
var _auto_frozen := false
var _manual_cells := {}
var _auto_hit_offsets := {}           # 足元以外の占有マス → その形を持つ物の番号
var _manual_blocked := PackedByteArray()
var _manual_walk := PackedByteArray()
var _manual_add := PackedInt32Array()
var _manual_cost := PackedInt32Array()
var _shared_manual_physics := false
var _auto_physical := {}             # 足場・障害物の自動配置が占めているマス
var objects: Array = []              # 置かれたオブジェクト {"id","x","y","dx","dy","dir","h"（高さ。-1 で定義のまま）,"def","base"}
var obj_add := PackedInt32Array()    # マスごとの「物の上の面」の高さ（地面からの上乗せ）。歩ける面 = 地面の高さ + これ
var obj_walk := PackedByteArray()    # 1 = 足場の物の上（地形が水でも歩ける）
var season := ""   # 地図の季節（物の見た目に使う。戦略の戦闘は戦闘の設定の season が先）
var child_objects: Array = []   # 物に付けた子の物（object_children.gd。見た目だけ。保存しない）
var child_effects: Array = []   # 物に付けた粒のエフェクト（煙・火）
var obj_cost := PackedInt32Array()   # マス番号 → 物で決めた進む重さ（0 なら地形のまま。茂み・瓦礫など、定義の move_cost）
var points := {}                     # 名前 → Vector2（マス単位）
var areas := {}                      # 名前 → Rect2i（両端のマスを含む）
var zones: Array = []                # 効果範囲 {"name","effect","shape","center","radius","rect"(Rect2i),"cells"}
var deploy: Array = []               # 配置区域 {"name","role"（attack 攻め側 / defend 守り側 / arrive マップ切り替えの到着）,"dir"（攻め側が来る方角）,"team","rect"(Rect2i)}
var gimmicks: Array = []             # マップギミックの台本のファイル（data フォルダからの相対パス）
var gimmick_scripts := {}             # 地図内で作成・変更した台本
var terrain_overrides := {}           # この地図だけの地形の上書き（地形の名前 → 変える項目。D-01 の 4 章）
var base_terrain_defs := {}          # マップを切り替える前の素材本来の性質
var common_terrain_defs := {}        # 別世界への地図切り替えではこちらから解決し直す
var _terrain_asset_model: Dictionary = {}
var terrain_library_root := preload("library.gd").ROOT
var terrain_aliases := {}            # 開いた世界で過去に変更した地形IDと現在のID
var terrain_defs := {}               # 地形IDごとの定義（terrains.json）
var common_object_defs := {}         # 別の地図へ移るときに地図固有の同梱物を引き継がない
var _object_loop_bundle: Variant
var _object_loop_origin := ""
var object_loop_clips := {}
var object_loop_issues: Array = []
var object_defs := {}                # オブジェクトIDごとの定義（素材ライブラリの library.json）
var rules := {}

const FORMAT := "vahren-map"
const EffectData := preload("res://scripts/effect_data.gd")
const VERSION := 1
const PREFAB_IDENTITY := {"turns": 0, "mirror_x": false}


# 地図ファイル（data/maps/*.json）を読む。形の説明は data/maps/README.md
func setup(m: Dictionary, p_terrain_defs: Dictionary, p_rules: Dictionary, p_object_defs: Dictionary,
		library_root:=preload("library.gd").ROOT) -> void:
	auto_placement = null
	_auto_frozen = false
	auto_exclusions.clear()
	_auto_physical.clear()
	_manual_cells.clear()
	objects.clear()
	visual_seed = int(m.get("visual_seed",0))
	variant_origin = Vector2i.ZERO
	variation_seed = int(m.get("variation_seed", 0))
	terrain_library_root=library_root
	common_terrain_defs = EffectData.terrains_v2(p_terrain_defs)
	_object_loop_bundle = m.get(ObjectLoops.FIELD)
	_object_loop_origin = String(m.get(ObjectLoops.ORIGIN, ""))
	set_object_definitions(p_object_defs, m)
	rules = p_rules
	if String(m.get("format", "")) != FORMAT:
		push_error("地図ファイルではありません（format が %s ではない）" % FORMAT)
	if int(m.get("version", 0)) > 2:
		push_error("新しすぎる地図ファイルです（version %d）" % int(m["version"]))
	name = String(m.get("name", ""))
	world = String(m.get("world", ""))
	_terrain_asset_model = {"world": world}
	if m.has(TerrainAssets.FIELD):
		_terrain_asset_model[TerrainAssets.FIELD] = m[TerrainAssets.FIELD]
		_terrain_asset_model[TerrainAssets.ORIGIN] = m.get(TerrainAssets.ORIGIN, "")
	base_terrain_defs = TerrainAssets.definitions(_terrain_asset_model, common_terrain_defs, terrain_library_root, terrain_aliases)
	weather = String(m.get("weather", ""))
	season = String(m.get("season", ""))
	bgm = String(m.get("bgm", ""))
	backdrop_image = Backdrop.image_ref(m)
	backdrop_source = String(m.get(Backdrop.SOURCE, "")) if not backdrop_image.is_empty() else ""
	gimmick_scripts = m.gimmick_scripts.duplicate(true) if m.get("gimmick_scripts") is Dictionary else {}
	terrain_overrides = m.terrain_overrides.duplicate(true) if m.get("terrain_overrides") is Dictionary else {}
	for old in terrain_aliases:
		for path in gimmick_scripts:
			if gimmick_scripts[path] is Dictionary:
				gimmick_scripts[path]=preload("terrain_script_refs.gd").rewrite_script(gimmick_scripts[path],old,terrain_aliases[old]).data
		if terrain_overrides.has(old):
			var current: String = terrain_aliases[old]
			if not terrain_overrides.has(current): terrain_overrides[current]=terrain_overrides[old]
			terrain_overrides.erase(old)
	if m.get("terrain_scripts") is Dictionary:   # 古い小さな言語は上書きに直す
		var old := EffectData.overrides_from_scripts(m["terrain_scripts"])
		for id in old:
			var current: String = terrain_aliases.get(id,id)
			if not terrain_overrides.has(current): terrain_overrides[current] = old[id]
	refresh_terrain_overrides()
	width = int(m["size"][0])
	height = int(m["size"][1])
	var n := width * height
	variant_pins = Variants.decode_pins(m.get("variant_pins",[]),n,terrain_aliases)
	cover = Surface.decode(m.get("cover", []), n)
	side = Surface.decode(m.get("side", []), n)
	if not terrain_aliases.is_empty():
		for values in [cover,side]:
			for i in values: values[i]=terrain_aliases.get(values[i],values[i])
	for i in cover.keys():
		if not terrain_defs.get(cover[i], {}).get("can_cover", false): cover.erase(i)
	for i in side.keys():
		if not terrain_defs.has(side[i]): side.erase(i)
	sea=clampi(int(m.get("sea",64)),0,255)
	visual_threshold=clampi(int(m.get("slope_threshold",6)),0,255)
	borders.read(m.get("edges",{}),Vector2i(width,height))
	_edges.clear()
	var working = m.get("_editor_grid")
	if working is EditorGrid:
		# 履歴の配列は不変。編集中の地図だけが書き換えられるようにする。
		terrain = working.terrain.duplicate()
		if not terrain_aliases.is_empty():
			for i in terrain.size(): terrain[i]=terrain_aliases.get(terrain[i],terrain[i])
		heights = working.heights.duplicate()
		edge = working.edge.duplicate()
		void_cells = working.holes.duplicate()
	else:
		void_cells=Footprint.decode(m.get("void",[]),n)
		terrain.resize(n)
		heights.resize(n)
		edge.resize(n)
		var palette: Dictionary = m["terrain_palette"]
		if not terrain_aliases.is_empty():
			palette=palette.duplicate()
			for symbol in palette: palette[symbol]=terrain_aliases.get(palette[symbol],palette[symbol])
		var t_rows: Array = m["terrain"]
		var h_rows: Array = m["height"]
		var e_rows: Array = m.get("edge", [])
		for y in height:
			var tr := String(t_rows[y])
			var hr := String(h_rows[y])
			var er := String(e_rows[y]) if y < e_rows.size() else ""
			# 正規の高さの行は一括でバイト列に戻す。古い短い行は従来通り個別に読む。
			var levels := PackedByteArray()
			if hr.length() == width*2 and hr.is_valid_hex_number(false) and not hr.begins_with("-") and not hr.begins_with("+"):
				levels = hr.hex_decode()
			for x in width:
				var i := y * width + x
				terrain[i] = String(palette[tr[x]])
				heights[i] = levels[x] if x < levels.size() else hr.substr(x*2,2).hex_to_int()
				var digit := er.unicode_at(x)-48 if x < er.length() else 0
				edge[i] = digit if digit >= 0 and digit <= 9 else 0
	for number in m.get("auto_exclusions", []):
		if typeof(number) not in [TYPE_INT, TYPE_FLOAT]: continue
		var i := int(number)
		if i == number and i >= 0 and i < n: auto_exclusions[i] = true
	blocked.resize(n)
	for o in m.get("objects", []):
		var id := String(o["id"])
		if not object_defs.has(id):
			push_error("オブジェクトの定義がありません: %s" % id)
			continue
		var def: Dictionary = object_defs[id]
		var ob := {"id": id, "x": int(o["x"]), "y": int(o["y"]), "dx": float(o.get("dx", 0.0)), "dy": float(o.get("dy", 0.0)),
			"dir": int(o.get("dir", 0)), "h": int(o.get("h", -1)), "def": def, "base": 0}
		for key in ["scale", "angle"]:
			if o.has(key): ob[key] = float(o[key])
		if o.has("team"):
			ob["team"] = int(o["team"])
		if o.has("lift"):
			ob["lift"] = int(o["lift"])
		if bool(o.get("flip", false)):
			ob["flip"] = true
		if not bool(def.get("decal", false)):
			var pose := read_prefab_pose(o.get("prefab_pose"))
			if not pose.is_empty():
				ob.prefab_pose = pose
		if o.get("event_name") is String:
			var event_name := String(o.event_name).strip_edges()
			if not event_name.is_empty():
				ob["event_name"] = event_name
		for flag in ["stopped", "hide_children"]:   # 子の物：止めている・子を出さない（置いた物ごと）
			if bool(o.get(flag, false)): ob[flag] = true
		if o.get("group") is String and String(o.group) != "":
			ob["group"] = String(o.group)   # 一組（object_groups.gd）：まとめて選ぶための印
		if o.get("sign_text") is String and String(o.sign_text) != "":
			ob["sign_text"] = String(o.sign_text)   # 置いた看板ごとの文字（定義の sign の文字より先）
		objects.append(ob)
	rebuild_objects()
	auto_placement = ClassDB.instantiate("AutoPlacementNative")
	refresh_auto_objects()
	for k in m.get("points", {}):
		var p: Array = m["points"][k]
		points[String(k)] = Vector2(float(p[0]), float(p[1]))
	for k in m.get("areas", {}):
		var r: Array = m["areas"][k]
		var a := Vector2i(int(r[0][0]), int(r[0][1]))
		var b := Vector2i(int(r[1][0]), int(r[1][1]))
		areas[String(k)] = Rect2i(a, b - a + Vector2i.ONE)
	for d in m.get("deploy", []):
		var r: Array = d["rect"]
		var a := Vector2i(int(r[0][0]), int(r[0][1]))
		var b := Vector2i(int(r[1][0]), int(r[1][1]))
		deploy.append({"name": String(d.get("name", "")), "role": String(d.get("role", "attack")), "dir": String(d.get("dir", "any")),
			"team": int(d.get("team", -1)), "rect": Rect2i(a, b - a + Vector2i.ONE),
			"formation": String(d.get("formation", "")), "hold": bool(d.get("hold", false))})
	for g in m.get("gimmicks", []):
		gimmicks.append(String(g))
	for z in m.get("zones", []):
		var zone := {"name": String(z.get("name", "")), "effect": String(z["effect"]), "shape": String(z["shape"])}
		if int(z.get("stacks", 1)) != 1:   # 1 回にかける重なり（省略 = 1）
			zone["stacks"] = int(z["stacks"])
		match zone["shape"]:
			"circle":
				zone["center"] = Vector2(float(z["center"][0]), float(z["center"][1]))
				zone["radius"] = float(z["radius"])
			"rect":
				var a := Vector2i(int(z["rect"][0][0]), int(z["rect"][0][1]))
				var b := Vector2i(int(z["rect"][1][0]), int(z["rect"][1][1]))
				zone["rect"] = Rect2i(a, b - a + Vector2i.ONE)
			"area":
				zone["rect"] = areas.get(String(z["area"]), Rect2i())
				zone["shape"] = "rect"
			_:
				push_error("影響範囲の形が分かりません: %s" % zone["shape"])
				continue
		var cells: Array[Vector2i] = []
		for y in height:
			for x in width:
				if in_zone(zone, Vector2(x + 0.5, y + 0.5)):
					cells.append(Vector2i(x, y))
		zone["cells"] = cells
		zones.append(zone)


# 効果範囲のマスの一覧を作り直す（エディターで形を変えたとき）
func refresh_zone_cells(zone: Dictionary) -> void:
	var cells: Array[Vector2i] = []
	for y in height:
		for x in width:
			if in_zone(zone, Vector2(x + 0.5, y + 0.5)):
				cells.append(Vector2i(x, y))
	zone["cells"] = cells


# 位置 pos（マス単位）が影響範囲の中か
func in_zone(zone: Dictionary, pos: Vector2) -> bool:
	if zone["shape"] == "circle":
		return pos.distance_to(zone["center"]) <= float(zone["radius"])
	var r: Rect2i = zone["rect"]
	return pos.x >= r.position.x and pos.y >= r.position.y and pos.x < r.end.x and pos.y < r.end.y


# 位置 pos にいるユニットにかかる効果の名前（地形の効果 + 影響範囲の効果）。飛ぶユニットは地形の効果を受けない。
# 並び順はいつも同じ（地形の順 → 地図に書いた範囲の順）にして、重複は1つにまとめる
func effects_at(pos: Vector2, move: String) -> PackedStringArray:
	var out := PackedStringArray()
	var c := cell_of(pos)
	if move != "fly" and in_bounds(c):
		for e in terrain_def(c).get("effects", []):
			if not out.has(String(e)):
				out.append(String(e))
	for z in zones:
		if in_zone(z, pos) and not out.has(String(z["effect"])):
			out.append(String(z["effect"]))
	return out


# ---------- 物の足場と高さ ----------
# 物の高さ（置いたときに変えたもの。無ければ定義の高さ）
static func object_height(ob: Dictionary) -> int:
	if String(ob.get("state", "")) == "broken":
		return int(obj_props(ob).get("height", 0))
	var h := int(ob.get("h", -1))
	return h if h >= 0 else int(ob["def"].get("height", 0))


# 物の今の性質（壊れていれば、定義の broken の中身で上書きしたもの）
static func obj_props(ob: Dictionary) -> Dictionary:
	var def: Dictionary = ob["def"]
	var st := String(ob.get("state", ""))
	if st == "" or st == "normal" or ob.get("_shape_pending", false): return def   # 壊れる動きの途中は前の姿のまま
	# 状態ごとの姿と性質（壊れた後の broken・定義の states）は object_states.gd で重ねる
	return ObjectStates.props(def, ObjectStates.art_state(ob))


# 地面に描く物（定義の decal）：マス番号 → そのマスにかかる物の一覧（置いた順）
var decal_at := {}


# エディターで一時的に隠す物の種類（"standing" 立っている物・"decal" 地面に描く物・"floating" 浮かせた物）。
# 保存しない。戦闘や試験戦闘の地図には持ち込まない
var editor_hidden := {}


static func object_kind(ob: Dictionary) -> String:
	if bool(ob["def"].get("decal", false)): return "decal"
	if object_lift(ob) > 0: return "floating"
	return "standing"


func hidden_in_editor(ob: Dictionary) -> bool:
	return not editor_hidden.is_empty() and editor_hidden.has(object_kind(ob))


# 浮かせる高さ（高さの単位。置いた物ごと。無ければ定義の lift）
static func object_lift(ob: Dictionary) -> int:
	return int(ob.get("lift", ob["def"].get("lift", 0)))


# 同じマスに重ねて置ける物か（定義の overlap、地面に描く物、浮かせた物）
static func overlaps_freely(ob: Dictionary) -> bool:
	return bool(ob["def"].get("overlap", false)) or bool(ob["def"].get("decal", false)) or object_lift(ob) > 0 \
		or bool(ob["def"].get("ghost", false))


# 触れない物か（煙・湯気など見た目だけの物。定義の ghost）。通り方・高さ・占有・体力に効かない
static func is_ghost(ob: Dictionary) -> bool:
	return bool(ob["def"].get("ghost", false))


# 定義の footing（マスごとの通り方）の一マス分。{"x,y": 足場の高さ | "block" | "pass"}。無ければ null
static func footing_at(def: Dictionary, local: Array) -> Variant:
	var footing: Variant = def.get("footing")
	if not footing is Dictionary or local.size() < 2: return null
	var v: Variant = footing.get("%d,%d" % [int(local[0]), int(local[1])])
	if v is String and v in ["block", "pass"]: return v
	if (v is int or v is float) and is_finite(float(v)): return clampi(int(v), 0, 255)
	return null


# 足場のマスがある物か（物全体の walkable、またはマスごとの足場）
static func has_footing(def: Dictionary) -> bool:
	if bool(def.get("walkable", false)): return true
	var footing: Variant = def.get("footing")
	if footing is Dictionary:
		for v: Variant in footing.values():
			if v is int or v is float: return true
	return false


# 物の占めるマスごとの通り方：[マス, "walk"/"block"/"pass", 足場の上の高さ（土台から）]。
# 定義の footing のマスはそれに従い、無いマスは物全体の性質（walkable・passable・門）に従う。
# 置いたときに高さを変えた物は、足場の高さも同じだけずらす。
func object_footprint(ob: Dictionary) -> Array:
	return _footprint_for_cells(ob, obj_props(ob), object_cells(ob))


# 積み上げ中は、同じ物の土台を調べるのに使った状態と占有マスをそのまま使う。
func _footprint_for_cells(ob: Dictionary, def: Dictionary, cells: Array[Vector2i]) -> Array:
	var local: Array = def.get("cells", [[0, 0]])
	if def.has("dirs") and ObjectStates.dir_extra(def, int(ob.get("dir", 0))).has("cells"):
		local = ObjectStates.dir_extra(def, int(ob.get("dir", 0))).cells
	var h := object_height(ob)
	var shift := h - int(def.get("height", 0))
	var closed := gates_closed and gate_mode(ob) == "closed"
	var whole := "walk" if bool(def.get("walkable", false)) else ("block" if not bool(def.get("passable", true)) or closed else "pass")
	var out: Array = []
	for k in cells.size():
		var kind := whole
		var top := h
		var v: Variant = footing_at(def, local[k]) if k < local.size() else null
		if v is String:
			kind = "block" if v == "pass" and closed else String(v)
		elif v is int:
			kind = "walk"
			top = maxi(0, int(v) + shift)
		out.append([cells[k], kind, top])
	return out


static func is_decal(ob: Dictionary) -> bool:
	return bool(ob["def"].get("decal", false))


# 戦闘中は門を閉じる。エディターでは入口として通れる扱い
var gates_closed := false


# 門の戦闘での扱い："closed"（壊れるまで誰も通れない）／"own"（持ち主の陣営だけ通れる）／""（門ではない）。
# 定義の gate（"closed" / "own"）で決める。古い closed_in_battle: true は "closed"。
# 持ち主のいない（陣営 0・1 でない）"own" の門は、通れる味方がいないので "closed" と同じ
static func gate_mode(ob: Dictionary) -> String:
	if String(ob.get("state", "")) == "broken":
		return ""
	var def: Dictionary = ob["def"]
	var g := String(def.get("gate", "closed" if bool(def.get("closed_in_battle", false)) else ""))
	if g == "own" and not int(ob.get("team", 2)) in [0, 1]:
		return "closed"
	return g

# 状態・向きで変わる占有、門、橋の高さは従来の関数で決める。
# 戻り値は占有マス、地面の絵か、移動費用、各マスの通り方。
func _stack_detail(ob: Dictionary) -> Array:
	var def := obj_props(ob)
	if def.get("decal", false):
		return [[] if editor_hidden.has("decal") else object_cells(ob), true, 0, []]
	if object_lift(ob) > 0: return [[], false, 0, []]
	var cells := object_cells(ob)
	if def.get("ghost", false): return [cells, false, 0, []]
	return [cells, false, object_move_cost(def), _footprint_for_cells(ob, def, cells)]


# 自動配置が確定した戦闘だけで使用。旧DLLでは従来の計算を使う。
func _stack_battle() -> bool:
	if not ClassDB.class_exists("AutoPlacementNative"): return false
	var worker = ClassDB.instantiate("AutoPlacementNative")
	if worker == null or not worker.has_method(&"stack_battle"): return false
	var result: Dictionary = worker.stack_battle(self, objects, Vector2i(width, height))
	if result.is_empty(): return false
	_manual_cells = {}
	decal_at = result.decals
	# 通行表を参照している側にも更新を届ける。
	obj_add.clear()
	obj_add.append_array(result.add)
	obj_walk.clear()
	obj_walk.append_array(result.walk)
	obj_cost.clear()
	obj_cost.append_array(result.cost)
	blocked.clear()
	blocked.append_array(result.blocked)
	if result.refresh_children:
		ObjectChildren.refresh(self)
	else:
		child_objects = []
		child_effects = []
	_rebuild_links(result.linked)
	return true


# 置かれた順に物を積み上げて、マスごとの上乗せの高さ・足場・通れないマスを作り直す。
# 足場の物（walkable）を置くと、そのマスの歩ける面は物の上になる（城壁の上・階段・橋）。
# 足場でない物は、通れない（passable=false）なら通れないマスになる。物の上に物を置くと、上の物はその上の面に立つ
func rebuild_objects() -> void:
	if _auto_frozen and objects.size() >= 256 and _stack_battle(): return
	_stack_script()


# 編集中の地図と小規模な戦闘、未対応の環境向け。
func _stack_script() -> void:
	var n := width * height
	obj_add.resize(n)
	obj_add.fill(0)
	obj_walk.resize(n)
	obj_walk.fill(0)
	obj_cost.resize(n)
	obj_cost.fill(0)
	blocked.resize(n)
	blocked.fill(0)
	var previous_cells := _manual_cells
	_manual_cells = {}
	decal_at = {}
	for ob in objects:
		var def: Dictionary = obj_props(ob)
		var cells := object_cells(ob)
		if object_lift(ob) > 0 and not bool(def.get("decal", false)):
			# 浮かせた物（アドバルーンなど）：下を通れる。高さ・通り方には効かない
			ob["base"] = 0
			continue
		if bool(def.get("decal", false)):
			# 地面に描く物：高さ・通り方には効かない。描く係のために、マスごとの一覧を作る
			ob["base"] = 0
			var origin := Vector2i(int(ob["x"]), int(ob["y"]))
			for cc in cells:
				if not in_bounds(cc): continue
				if not _auto_frozen: _manual_cells[idx(cc)] = true
				if editor_hidden.has("decal"): continue
				var list: Array = decal_at.get(idx(cc), [])
				list.append(ob)
				decal_at[idx(cc)] = list
			continue
		# 触れない物（煙など）は下の物の上に立つだけで、占有・高さ・通り方を変えない
		var ghost := bool(def.get("ghost", false))
		var base := 0
		for cc in cells:
			if in_bounds(cc):
				base = maxi(base, obj_add[idx(cc)])
				if not _auto_frozen and not ghost: _manual_cells[idx(cc)] = true
		ob["base"] = base
		if ghost:
			continue
		var weight := object_move_cost(def)
		# 物全体が通路か障害物なら、マスごとの三つ組を作らず同じ結果を反映できる。
		if not bool(def.get("walkable", false)) and not (def.get("footing") is Dictionary):
			var blocks := not bool(def.get("passable", true)) or (gates_closed and gate_mode(ob) == "closed")
			if blocks or weight > 0:
				for cc in cells:
					if not in_bounds(cc): continue
					var i := idx(cc)
					if blocks: blocked[i] = 1
					else: obj_cost[i] = maxi(obj_cost[i], weight)
			continue
		for e: Array in _footprint_for_cells(ob, def, cells):
			var cc: Vector2i = e[0]
			if not in_bounds(cc):
				continue
			var i := idx(cc)
			if weight > 0 and e[1] != "block": obj_cost[i] = maxi(obj_cost[i], weight)
			if e[1] == "walk":
				obj_add[i] = base + int(e[2])
				obj_walk[i] = 1
				blocked[i] = 0
			elif e[1] == "block":
				blocked[i] = 1
	ObjectChildren.refresh(self)
	_rebuild_links()
	if _auto_frozen: return
	_manual_blocked = blocked
	_manual_walk = obj_walk
	_manual_add = obj_add
	_manual_cost = obj_cost
	_shared_manual_physics = true
	if auto_placement == null: return
	# 手置きの占有が変わった範囲だけ、自動の物との重なりを調べ直す。
	var dirty := Rect2i()
	for i: int in previous_cells:
		if not _manual_cells.has(i): dirty = _include_cell(dirty, i)
	for i: int in _manual_cells:
		if not previous_cells.has(i): dirty = _include_cell(dirty, i)
	for entry: Dictionary in _auto_physical.values(): _apply_physical(entry)
	if dirty.has_area(): refresh_auto_objects(dirty)


# 変更したマス番号を、描き直す四角に含める。
func _include_cell(rect: Rect2i, i: int) -> Rect2i:
	var cell := Rect2i(i % width, i / width, 1, 1)
	return rect.merge(cell) if rect.has_area() else cell


# 全体を指定した時は設定も読み直す。一筆では最終地形が変わった範囲だけ渡す。
func refresh_auto_objects(region := Rect2i()) -> void:
	if _auto_frozen or auto_placement == null: return
	if not region.has_area():
		region = Rect2i(0, 0, width, height)
		auto_placement.configure(region.size, terrain_defs, object_defs)
		_auto_hit_offsets.clear()
		var ids: PackedStringArray = auto_placement.type_ids()
		for type in range(1, ids.size()):
			for c in object_defs[ids[type]].get("cells", []):
				var offset := Vector2i(int(c[0]), int(c[1]))
				if offset == Vector2i.ZERO: continue
				if not _auto_hit_offsets.has(offset): _auto_hit_offsets[offset] = {}
				_auto_hit_offsets[offset][type] = true
	var changed: Rect2i = auto_placement.refresh(region, terrain, cover, void_cells, _manual_cells, auto_exclusions)
	if not changed.has_area(): return
	if auto_placement.has_physics() or not _auto_physical.is_empty():
		_refresh_auto_physics(changed)
	auto_objects_changed.emit(changed)


# 地図順で現在の自動配置を取得する。通常の物を混ぜない。
func auto_object_indices() -> PackedInt32Array:
	return auto_placement.indices() if auto_placement != null else PackedInt32Array()


# 描画や一覧の件数だけが要る場合は配列を組み立てない。
func auto_object_count() -> int:
	return auto_placement.count() if auto_placement != null else 0


# 複数マスの物は、つかんだマスから元の配置マスを求める。
func auto_source_at(cell: Vector2i) -> int:
	if auto_placement == null or not in_bounds(cell): return -1
	var types: PackedInt32Array = auto_placement.instance_types()
	var origin := idx(cell)
	if types[origin] != 0: return origin
	for offset: Vector2i in _auto_hit_offsets:
		var source := cell - offset
		if not in_bounds(source): continue
		var i := idx(source)
		if _auto_hit_offsets[offset].has(types[i]): return i
	return -1


# 選んだ自動の物だけを、手で置いた物と同じ辞書に戻す。
func auto_object_at(i: int) -> Dictionary:
	if auto_placement == null or i < 0 or i >= width * height: return {}
	var types: PackedInt32Array = auto_placement.instance_types()
	if types[i] == 0: return {}
	return _auto_record(i, auto_placement.type_ids()[types[i]], auto_placement.positions()[i], auto_placement.transforms()[i])


# 描画・戦闘で使う位置は定義の足元を基準にし、地形とマスの印も付けて渡す。
func _auto_record(i: int, id: String, position: Vector2, variation: Vector2) -> Dictionary:
	var def: Dictionary = object_defs[id]
	var anchor: Array = def.get("anchor", [0.5, 0.5])
	var x := i % width
	var y := i / width
	return {"id":id, "x":x, "y":y, "dx":position.x - x - float(anchor[0]),
		"dy":position.y - y - float(anchor[1]), "dir":0, "h":-1, "def":def, "base":0,
		"scale":variation.x, "angle":variation.y, "auto_cell":i, "auto_terrain":cover.get(i, terrain[i])}


# 地図で実際に通行や高さを変える種類だけ、占有するマスを控える。
func _refresh_auto_physics(region: Rect2i) -> void:
	var types: PackedInt32Array = auto_placement.instance_types()
	var ids: PackedStringArray = auto_placement.type_ids()
	var next := {}
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var i := y * width + x
			if _auto_physical.has(i):
				for c: int in _auto_physical[i].cells:
					blocked[c] = _manual_blocked[c]
					obj_add[c] = _manual_add[c]
					obj_walk[c] = _manual_walk[c]
					obj_cost[c] = _manual_cost[c]
				_auto_physical.erase(i)
			if types[i] == 0: continue
			var def: Dictionary = object_defs[ids[types[i]]]
			if def.get("ghost", false): continue
			var walk: bool = def.get("walkable", false)
			var weight := object_move_cost(def)
			if not walk and def.get("passable", true) and not def.has("footing") and weight == 0: continue
			var cells := PackedInt32Array()
			var kinds := PackedInt32Array()   # マスごと：0 通れる・1 通れない・2 足場（footing のある物だけ）
			var heights := PackedInt32Array()
			for cell in def.get("cells", [[0,0]]):
				cells.append((y + int(cell[1])) * width + x + int(cell[0]))
				if def.has("footing"):
					var v: Variant = footing_at(def, cell)
					var kind := 2 if walk else (0 if def.get("passable", true) else 1)
					var top := int(def.get("height", 0))
					if v is String: kind = 1 if v == "block" else 0
					elif v is int:
						kind = 2
						top = int(v)
					kinds.append(kind)
					heights.append(top)
			next[i] = {"cells":cells, "walk":walk, "height":int(def.get("height", 0)), "cost":weight,
				"block":not walk and not def.get("passable", true)}
			if def.has("footing"):
				next[i].kinds = kinds
				next[i].heights = heights
	for entry: Dictionary in next.values(): _apply_physical(entry)
	_auto_physical.merge(next)
	_edges.clear()


# 自動配置同士や手置きの物との重なりは配置時に解決済み。
func _apply_physical(entry: Dictionary) -> void:
	# 実際に自動の障害物・足場を重ねるときにだけ配列を分け、消した後に手置きの値へ戻せるようにする。
	if _shared_manual_physics:
		blocked = blocked.duplicate()
		obj_walk = obj_walk.duplicate()
		obj_add = obj_add.duplicate()
		obj_cost = obj_cost.duplicate()
		_shared_manual_physics = false
	var weight: int = entry.get("cost", 0)
	if entry.has("kinds"):
		for k in entry.cells.size():
			var c: int = entry.cells[k]
			if weight > 0 and entry.kinds[k] != 1: obj_cost[c] = maxi(obj_cost[c], weight)
			if entry.kinds[k] == 2:
				obj_walk[c] = 1
				obj_add[c] = entry.heights[k]
				blocked[c] = 0
			elif entry.kinds[k] == 1: blocked[c] = 1
		return
	for c: int in entry.cells:
		if entry.walk:
			obj_walk[c] = 1
			obj_add[c] = entry.height
			blocked[c] = 0
		elif entry.get("block", true): blocked[c] = 1
		if weight > 0 and not (entry.get("block", true) and not entry.walk): obj_cost[c] = maxi(obj_cost[c], weight)


# 消した場所に印を残し、塗り直しても同じ位置からは生えないようにする。
func remove_auto_object(i: int) -> bool:
	if auto_object_at(i).is_empty(): return false
	auto_exclusions[i] = true
	refresh_auto_objects(_include_cell(Rect2i(), i))
	return true


# 固定の物は通常の一覧へ移し、移動後も元の位置で複製されないようにする。
func fix_auto_object(i: int) -> Dictionary:
	var ob := auto_object_at(i)
	if ob.is_empty(): return {}
	auto_exclusions[i] = true
	ob.erase("auto_cell")
	ob.erase("auto_terrain")
	objects.append(ob)
	rebuild_objects()
	return ob


# 一括固定では個々の物を追加するたびに通行や配置を作り直さない。
func fix_all_auto_objects() -> void:
	if auto_object_count() == 0: return
	_transfer_auto_objects(true)
	rebuild_objects()


# 地図の印を消すと、現在の地形と手置きの物を基に再び配置する。
func clear_auto_exclusions() -> void:
	if auto_exclusions.is_empty(): return
	var dirty := Rect2i()
	for i: int in auto_exclusions: dirty = _include_cell(dirty, i)
	auto_exclusions.clear()
	refresh_auto_objects(dirty)


# 戦闘に渡すときだけ通常の物に変え、その後の地形変化では作り直さない。
func freeze_auto_objects() -> void:
	if _auto_frozen: return
	_auto_frozen = true
	if auto_placement == null: return
	_transfer_auto_objects(false)
	auto_placement = null
	_auto_physical.clear()
	_manual_cells.clear()
	rebuild_objects()


# 連続配列を一度だけ取得して、地図順に普通の物へ書き出す。
func _transfer_auto_objects(remember: bool) -> void:
	var types: PackedInt32Array = auto_placement.instance_types()
	var ids: PackedStringArray = auto_placement.type_ids()
	var positions: PackedVector2Array = auto_placement.positions()
	var transforms: PackedVector2Array = auto_placement.transforms()
	for i in auto_object_indices():
		var ob := _auto_record(i, ids[types[i]], positions[i], transforms[i])
		ob.erase("auto_cell")
		ob.erase("auto_terrain")
		objects.append(ob)
		if remember: auto_exclusions[i] = true


# マス i の歩ける面の高さ（地面＋物）
func surface_at(i: int) -> int:
	return heights[i] + (obj_add[i] if i < obj_add.size() else 0)


func surface_heights() -> PackedInt32Array:
	var out := heights.duplicate()
	for i in out.size():
		out[i] += obj_add[i]
	return out


# オブジェクトが占めるマス（定義の cells を置いた位置にずらしたもの）
# ---------- つながる物（城壁・柵など） ----------
# 定義に connect（仲間の名前）を持つ物は、上下左右の隣に同じ仲間がいるかを ob["link"] に入れる。
# 値は4つの向きの足し算：1＝東(+x)、2＝南(+y)、4＝西(-x)、8＝北(-y)。0 は隣に仲間なし（単独）。
# 絵を選ぶためだけの値で、戦闘の計算には使わない。壊れた物は仲間に数えない
const LINK_DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

func _rebuild_links(candidates: Array = objects) -> void:
	var group_at := {}
	for ob in candidates:
		var def: Dictionary = ob["def"]
		if not def.has("connect") or String(ob.get("state", "")) == "broken":
			continue
		for cc in object_cells(ob):
			group_at[cc] = String(def["connect"])
	for ob in candidates:
		var def: Dictionary = ob["def"]
		if not def.has("connect"):
			continue
		if String(ob.get("state", "")) == "broken":
			ob["link"] = 0
			continue
		var g := String(def["connect"])
		var cells := object_cells(ob)
		var mask := 0
		for k in 4:
			for cc in cells:
				var n: Vector2i = cc + LINK_DIRS[k]
				if cells.has(n):
					continue
				if String(group_at.get(n, "")) == g:
					mask |= 1 << k
					break
		ob["link"] = mask


# つながり方の名前（エディターの表示用）：[形, 向きの説明]
static func link_shape(mask: int) -> String:
	var n := 0
	for k in 4:
		if mask & (1 << k):
			n += 1
	match n:
		0: return "単独"
		1: return "端"
		2: return "まっすぐ" if mask == 5 or mask == 10 else "角"
		3: return "T字"
	return "十字"


# 組み物の向きだけを読む。以前の絵の向きやデカールの足元には使わない。
static func read_prefab_pose(value) -> Dictionary:
	if not value is Dictionary:
		return {}
	var turns = value.get("turns")
	var mirror = value.get("mirror_x")
	if typeof(turns) not in [TYPE_INT, TYPE_FLOAT] or not mirror is bool:
		return {}
	if not is_finite(turns) or turns < 0 or turns > 3 or turns != floorf(turns):
		return {}
	return {"turns": int(turns), "mirror_x": mirror}


# 元の向きに、横・縦の反転を先に行う組み物の操作を重ねる。
static func compose_prefab_pose(pose: Dictionary, turns: int, h: bool, v: bool) -> Dictionary:
	var old_turns := int(pose.get("turns", 0))
	var reflected := h != v
	var next := posmod(turns + (2 if v else 0) + (-old_turns if reflected else old_turns), 4)
	return read_prefab_pose({"turns": next, "mirror_x": reflected != bool(pose.get("mirror_x", false))})


static func _prefab_delta(point: Vector2, pose: Dictionary) -> Vector2:
	if pose.mirror_x:
		point.x = -point.x
	match int(pose.turns):
		1: return Vector2(-point.y, point.x)
		2: return -point
		3: return Vector2(point.y, -point.x)
	return point


# マスも絵の支点も同じ外接範囲の左上へ移す。足跡に空きがあっても境界を膨らませない。
static func _prefab_shift(cells: Array, pose: Dictionary) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	var first := Vector2(cells[0][0], cells[0][1])
	var last := first
	for cell in cells:
		var point := Vector2(cell[0], cell[1])
		first = first.min(point)
		last = last.max(point)
	return first - _prefab_delta(first, pose).min(_prefab_delta(last, pose))


func object_plane_anchor(ob: Dictionary) -> Vector2:
	var def: Dictionary = ob["def"]
	var raw: Array = def.get("anchor", [0.5, 0.5])
	var anchor := Vector2(raw[0], raw[1])
	if ob.has("prefab_pose") and ob.prefab_pose != PREFAB_IDENTITY and not bool(def.get("decal", false)):
		var pose: Dictionary = ob.prefab_pose
		var center := Vector2(0.5, 0.5)
		anchor = _prefab_delta(anchor - center, pose) + center + _prefab_shift(def.get("cells", [[0, 0]]), pose)
	# dx/dy は組み物を回した時点で変換済み。
	return Vector2(ob.x + ob.get("dx", 0.0) + anchor.x, ob.y + ob.get("dy", 0.0) + anchor.y)


func object_cells(ob: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var def: Dictionary = ob["def"]
	if ob.has("state") and def.has("states"): def = obj_props(ob)   # 状態で占めるマスが変わる物
	if def.has("dirs") and ObjectStates.dir_extra(def, int(ob.get("dir", 0))).has("cells"):
		def = def.duplicate()
		def["cells"] = ObjectStates.dir_extra(def, int(ob.get("dir", 0))).cells   # 向きで占めるマスが変わる物
	if ob.has("prefab_pose") and ob.prefab_pose != PREFAB_IDENTITY and not bool(def.get("decal", false)):
		var pose: Dictionary = ob.prefab_pose
		var cells: Array = def.get("cells", [[0, 0]])
		var origin := Vector2(ob.x, ob.y) + _prefab_shift(cells, pose)
		for cell in cells:
			out.append(Vector2i(origin + _prefab_delta(Vector2(cell[0], cell[1]), pose)))
		return out
	# 地面に描く物は、横向き（向き 1・3）のとき足元の縦横を入れ替える（絵を 90 度回すのに合わせる）
	var turn := bool(def.get("decal", false)) and posmod(int(ob.get("dir", 0)), 2) == 1
	for c in def.get("cells", [[0, 0]]):
		var cx := int(c[1]) if turn else int(c[0])
		var cy := int(c[0]) if turn else int(c[1])
		out.append(Vector2i(int(ob["x"]) + cx, int(ob["y"]) + cy))
	return out


func idx(c: Vector2i) -> int:
	return c.y * width + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))


func h_at(c: Vector2i) -> int:
	return heights[idx(c)] if in_bounds(c) else 0


func h_at_pos(pos: Vector2) -> int:
	return h_at(cell_of(pos))


# 地図ごとの上書き（terrain_overrides）を当てて、この地図で使う地形の定義を作り直す
func refresh_terrain_overrides() -> void:
	terrain_defs = EffectData.apply_overrides(base_terrain_defs, terrain_overrides)
	refresh_variant_rules()
	if auto_placement != null and not _auto_frozen: refresh_auto_objects()


# 地形の種類を設定し直した時だけ、絵の抽選表も作り直す。
func refresh_variant_rules() -> void:
	variant_sampler.setup(terrain_defs)


# 上面には覆いを含む地形、崖面には指定された崖の地形か地面を使う。
func variant_tile_at(cell: Vector2i, face := "top", fallback := "") -> String:
	if not in_bounds(cell) or face not in Variants.FACES: return fallback
	var id := effective_terrain_at(cell) if face == "top" else side_terrain_at(cell)
	if not variant_pins.is_empty():
		var pin: Dictionary = variant_pins.get(idx(cell),{}).get(face,{})
		if pin.get("terrain") == id: return pin.tile
	return variant_sampler.choose(id,cell + variant_origin,face,visual_seed,fallback)


# 今の面の種類と一緒に絵を固定する。別の地形に塗り替えた間は固定を使わない。
func pin_tile_variant(cell: Vector2i, face: String, tile: String) -> bool:
	if not in_bounds(cell) or face not in Variants.FACES: return false
	var i := idx(cell)
	var facets: Dictionary = variant_pins.get(i,{}).duplicate()
	if tile.is_empty():
		if not facets.erase(face): return false
	else:
		var id := effective_terrain_at(cell) if face=="top" else side_terrain_at(cell)
		var pin := {"terrain":id,"tile":tile}
		if facets.get(face) == pin: return false
		facets[face] = pin
	if facets.is_empty(): variant_pins.erase(i)
	else: variant_pins[i] = facets
	return true


func effective_terrain_at(c: Vector2i) -> String:
	var i := idx(c)
	return cover.get(i, terrain[i])


func side_terrain_at(c: Vector2i) -> String:
	var i := idx(c)
	return side.get(i, terrain[i])


func set_cover_at(c: Vector2i, id: String) -> bool:
	if not in_bounds(c): return false
	if not id.is_empty() and not terrain_defs.get(id, {}).get("can_cover", false): return false
	var i := idx(c)
	if cover.get(i, "") == id: return false
	if id.is_empty(): cover.erase(i)
	else: cover[i] = id
	_edges.clear()
	cover_changed.emit(c)
	return true


func terrain_def(c: Vector2i) -> Dictionary:
	return terrain_defs[effective_terrain_at(c)]


# マス a から隣のマス b へ進めるか。
# 歩きは「水に入れない」「通れないオブジェクトのマスに入れない」「高さの差が max_step より大きい所（崖）は越えられない」。
# 飛ぶユニットは地図の中ならどこでも通れる。
func movement_limits(move: String) -> Vector2i:
	var definition: Dictionary=moves.get(move,{})
	var up:=int(definition.get("max_step",-1))
	if up<0 and move!="fly": up=int(rules.get("max_step",6))
	var down:=int(definition.get("max_drop",-1))
	return Vector2i(up,up if down<0 else down)

func looks_steep(a: Vector2i,b: Vector2i) -> bool:
	if is_void(a) or is_void(b): return false
	var value:=borders.get_value(a,b,width)
	if value!=0: return value==2
	var diff:=absi(h_at(a)-h_at(b))
	return diff>0 and (edge[idx(a)]==1 or edge[idx(b)]==1 or diff>visual_threshold)

func can_step(a: Vector2i, b: Vector2i, move: String) -> bool:
	if not in_bounds(a) or not in_bounds(b): return false
	if move!="fly":
		if is_void(a) or is_void(b) or not _open(b): return false
		var value:=borders.get_value(a,b,width)
		if value!=0: return value==1
		if a.x!=b.x and a.y!=b.y and (not borders.horizontal.is_empty() or not borders.vertical.is_empty()):
			var c:=Vector2i(b.x,a.y)
			var d:=Vector2i(a.x,b.y)
			return can_step(a,c,move) and can_step(c,b,move) and can_step(a,d,move) and can_step(d,b,move)
	var limits:=movement_limits(move)
	var diff:=surface_at(idx(b))-surface_at(idx(a))
	return (limits.x<0 or diff<=limits.x) and (limits.y<0 or -diff<=limits.y)


# 流れ場を速く作るための下ごしらえ。マスごとに「そこへ入って来られる隣のマス」と
# 「その重さ」を8方向ぶん並べておく（地図は戦闘中に変わらないので一度だけ作る）。
# nb[i*8+k] が隣のマス番号（入れないときは -1）、cost[i*8+k] がその重さ。
var _edges := {}

const DIRS8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
]


func incoming_edges(move: String) -> Dictionary:
	if _edges.has(move):
		return _edges[move]
	var n := width * height
	var nb := PackedInt32Array()
	var cost := PackedInt32Array()
	nb.resize(n * 8)
	cost.resize(n * 8)
	nb.fill(-1)
	for i in n:
		var c := Vector2i(i % width, i / width)
		for k in 8:
			var d := DIRS8[k]
			var from := c - d   # from から c へ d の向きで進む
			if not in_bounds(from) or not can_step(from, c, move):
				continue
			var diag := d.x != 0 and d.y != 0
			if diag and (not can_step(from, from + Vector2i(d.x, 0), move) or not can_step(from, from + Vector2i(0, d.y), move)):
				continue
			nb[i * 8 + k] = idx(from)
			cost[i * 8 + k] = step_cost(from, c, move, diag)
	_edges[move] = {"nb": nb, "cost": cost}
	return _edges[move]


# 物の定義の進む重さ（move_cost。平地が 10。0 か無ければ地形のまま）。通れる物・足場のマスにだけ効く
static func object_move_cost(def: Dictionary) -> int:
	return clampi(int(def.get("move_cost", 0)), 0, 200)


func object_cost_at(c: Vector2i) -> int:
	var i := idx(c)
	return obj_cost[i] if i < obj_cost.size() else 0


# a から b へ進むときの重さ（整数）。斜めは 1.4 倍、上り坂は重くなる。
func step_cost(a: Vector2i, b: Vector2i, move: String, diagonal: bool) -> int:
	var base := 10 if move == "fly" else maxi(int(terrain_def(b)["move_cost"]), object_cost_at(b))
	var c := base * (14 if diagonal else 10) / 10
	if move != "fly":
		var up := h_at(b) - h_at(a)
		if up > 0:
			c += int(rules["uphill_cost"]) * up
	return c


# ---- 道探し（A*：近そうな方向から優先して調べ、一番軽い道を見つける方法） ----
# 行き先のマスから「そこへ入って来られるマス」をたどって逆向きに探し、出発点に着いたら、
# 出発点から行き先へ向かうマスの中心の列を返す。行けない場所なら近くの行ける場所へ。見つからなければ空。
var _a_g := PackedInt32Array()
var _a_next := PackedInt32Array()
var _a_seen := PackedInt32Array()
var _a_stamp := 0
var _a_heap := PackedInt64Array()
var _a_size := 0
const PATH_LIMIT := 12000             # 調べるマスの上限（行けない場所で地図全体を調べ尽くさないように）


func find_path(start: Vector2i, goal: Vector2i, move: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	if not in_bounds(start) or not in_bounds(goal):
		return out
	if is_void(goal):
		goal=nearest_land(goal,move)
		if not in_bounds(goal): return out
	goal = _nearest_open(goal, move)
	var n := width * height
	if _a_g.size() != n:
		_a_g.resize(n)
		_a_next.resize(n)
		_a_seen.resize(n)
		_a_seen.fill(0)
	_a_stamp += 1
	var edges: Dictionary = incoming_edges(move)
	var nb: PackedInt32Array = edges["nb"]
	var cost: PackedInt32Array = edges["cost"]
	var si := idx(start)
	var gi := idx(goal)
	_a_size = 0
	_a_seen[gi] = _a_stamp
	_a_g[gi] = 0
	_a_next[gi] = -1
	_a_push((_octile(gi, si) << 20) | gi)
	var expanded := 0
	var found := false
	while _a_size > 0 and expanded < PATH_LIMIT:
		var key := _a_pop()
		var i := int(key & 0xFFFFF)
		if i == si:
			found = true
			break
		expanded += 1
		var gcur := _a_g[i]
		var base := i * 8
		for k in 8:
			var from := nb[base + k]
			if from < 0:
				continue
			var ng := gcur + cost[base + k]
			if _a_seen[from] != _a_stamp or ng < _a_g[from]:
				_a_seen[from] = _a_stamp
				_a_g[from] = ng
				_a_next[from] = i
				_a_push(((ng + _octile(from, si)) << 20) | from)
	if not found:
		return out
	var i := _a_next[si]
	while i >= 0:
		out.append(Vector2(i % width + 0.5, i / width + 0.5))
		i = _a_next[i]
	return out


func _octile(a: int, b: int) -> int:
	var dx := absi(a % width - b % width)
	var dy := absi(a / width - b / width)
	return 10 * maxi(dx, dy) + 4 * mini(dx, dy)


func _nearest_open(c: Vector2i, move: String) -> Vector2i:
	if move == "fly" or _open(c):
		return c
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if in_bounds(n) and _open(n):
					return n
	return c


func is_void(c: Vector2i) -> bool:
	return in_bounds(c) and not void_cells.is_empty() and void_cells[idx(c)]!=0

func nearest_land(c: Vector2i,move: String) -> Vector2i:
	if not is_void(c): return c
	var best:=Vector2i(-1,-1)
	var distance:=INF
	for i in void_cells.size():
		if void_cells[i]: continue
		var p:=Vector2i(i%width,i/width)
		if move!="fly" and not _open(p): continue
		var d:=c.distance_squared_to(p)
		if d<distance:
			best=p
			distance=d
	return best

func _open(c: Vector2i) -> bool:
	if is_void(c): return false
	if obj_walk.size() > idx(c) and obj_walk[idx(c)] == 1:
		return true
	return bool(terrain_def(c).get("passable", true)) and blocked[idx(c)] == 0


func _a_push(v: int) -> void:
	if _a_size >= _a_heap.size():
		_a_heap.resize(maxi(256, _a_heap.size() * 2))
	var k := _a_size
	_a_size += 1
	while k > 0:
		var p := (k - 1) >> 1
		var pv := _a_heap[p]
		if pv <= v:
			break
		_a_heap[k] = pv
		k = p
	_a_heap[k] = v


func _a_pop() -> int:
	var top := _a_heap[0]
	_a_size -= 1
	if _a_size > 0:
		var v := _a_heap[_a_size]
		var k := 0
		while true:
			var l := k * 2 + 1
			if l >= _a_size:
				break
			var m := l
			if l + 1 < _a_size and _a_heap[l + 1] < _a_heap[l]:
				m = l + 1
			if _a_heap[m] >= v:
				break
			_a_heap[k] = _a_heap[m]
			k = m
		_a_heap[k] = v
	return top


# 外周を広げる履歴の中だけで使う。ゲーム用・作業用ファイルは従来の文字列で保存する。
class EditorGrid:
	var terrain: Array[String]
	var heights: PackedInt32Array
	var edge: PackedByteArray
	var holes: PackedByteArray

# ---------- 保存（マップエディター用） ----------
# 読み込んだときと同じ形（vahren-map 版1）の辞書にする。地形は1文字の記号に置き換える
func _encode_rows(ground: Array, levels: PackedInt32Array, edges: PackedByteArray, size: Vector2i) -> Dictionary:
	var palette := {}      # 地形ID → 記号
	var symbols := "gdfrwskmpnabcehijloqtuvxyz0123456789"
	var used: Array[String] = []
	for t in ground:
		if not used.has(t):
			used.append(t)
	used.sort()
	var pal_out := {}
	for i in used.size():
		var sym := symbols[i] if i < symbols.length() else char(0x100 + i - symbols.length())
		palette[used[i]] = sym
		pal_out[sym] = used[i]
	var t_rows: Array[String] = []
	var h_rows: Array[String] = []
	var e_rows: Array[String] = []
	var terrain_row := PackedStringArray()
	var edge_row := PackedStringArray()
	var level_row := PackedByteArray()
	terrain_row.resize(size.x)
	edge_row.resize(size.x)
	level_row.resize(size.x)
	var edge_symbols := PackedStringArray()
	for value in 256: edge_symbols.append(str(value))
	for y in size.y:
		var start := y * size.x
		for x in size.x:
			var i := start + x
			terrain_row[x] = palette[ground[i]]
			level_row[x] = clampi(levels[i],0,255)
			edge_row[x] = edge_symbols[edges[i]]
		t_rows.append("".join(terrain_row))
		h_rows.append(level_row.hex_encode())
		e_rows.append("".join(edge_row))
	return {"terrain_palette": pal_out, "terrain": t_rows, "height": h_rows, "edge": e_rows}


func editor_snapshot() -> Dictionary:
	var grid := EditorGrid.new()
	grid.terrain = terrain.duplicate()
	grid.heights = heights.duplicate()
	grid.edge = edge.duplicate()
	grid.holes = void_cells.duplicate()
	return _map_dict({"_editor_grid": grid}, false)


func to_dict(ground: Array = terrain, levels: PackedInt32Array = heights, edges: PackedByteArray = edge) -> Dictionary:
	return _map_dict(_encode_rows(ground, levels, edges, Vector2i(width, height)), true)


# 退避時の地図を、従来と同じキー順・地面の文字列で組み立てる。
func encode_saved_grid(snapshot: Dictionary) -> Dictionary:
	var encoded := {}
	for key: Variant in snapshot:
		if key == "_editor_grid":
			var grid: EditorGrid = snapshot[key]
			encoded.merge(_encode_rows(grid.terrain, grid.heights, grid.edge, Vector2i(snapshot.size[0], snapshot.size[1])))
		else:
			if key == "terrain_overrides":
				Footprint.set_ranges(encoded, snapshot._editor_grid.holes)
			encoded[key] = snapshot[key]
	if not snapshot.has("terrain_overrides"):
		Footprint.set_ranges(encoded, snapshot._editor_grid.holes)
	return encoded


# 地図に置いた物をイベント用の名前で取る。名前が重なった地図のときは対象を決めない。
func object_by_event_name(event_name: String) -> Dictionary:
	var wanted := event_name.strip_edges()
	var found := {}
	if wanted.is_empty():
		return found
	for ob: Dictionary in objects:
		if ob.get("event_name", "") != wanted:
			continue
		if not found.is_empty():
			return {}
		found = ob
	return found


# 素材を読み直す時は、地面の大きな配列を書き出さずに配置IDだけを渡す。
func object_loop_model() -> Dictionary:
	if _object_loop_bundle == null:
		return {}
	return {ObjectLoops.FIELD: _object_loop_bundle, ObjectLoops.ORIGIN: _object_loop_origin,
		"name": name, "objects": objects}


# 地面の全マスを複製せずに、描画と地形定義に必要な参照を渡す。
func terrain_asset_model() -> Dictionary:
	var model := _terrain_asset_model.duplicate()
	model.world = world
	return model


# 素材台帳を読み直しても、この地図が持つ同名の物とコマを優先する。
func set_object_definitions(base: Dictionary, model: Dictionary) -> void:
	common_object_defs = base
	object_defs = base
	object_loop_clips.clear()
	object_loop_issues.clear()
	if not ObjectLoops.has_references(model):
		return
	var resolved := ObjectLoops.read_map(model)
	object_loop_clips = resolved.clips
	object_loop_issues = resolved.issues
	object_defs = base.duplicate()
	object_defs.merge(resolved.definitions, true)


func _map_dict(grid: Dictionary, save_holes: bool) -> Dictionary:
	var objs: Array = []
	for ob in objects:
		var o := {"id": ob["id"], "x": ob["x"], "y": ob["y"]}
		if float(ob["dx"]) != 0.0:
			o["dx"] = ob["dx"]
		if float(ob["dy"]) != 0.0:
			o["dy"] = ob["dy"]
		if int(ob["dir"]) != 0:
			o["dir"] = ob["dir"]
		if int(ob.get("h", -1)) >= 0:
			o["h"] = ob["h"]
		if float(ob.get("scale", 1.0)) != 1.0: o.scale = ob.scale
		if float(ob.get("angle", 0.0)) != 0.0: o.angle = ob.angle
		if ob.has("team"):
			o["team"] = ob["team"]
		if int(ob.get("lift", 0)) != 0:
			o["lift"] = ob["lift"]
		if bool(ob.get("flip", false)):
			o["flip"] = true
		if ob.has("prefab_pose") and not bool(ob.def.get("decal", false)):
			o.prefab_pose = ob.prefab_pose.duplicate()
		if ob.has("event_name"):
			o["event_name"] = ob.event_name
		if ob.has("sign_text"):
			o["sign_text"] = ob.sign_text
		for flag in ["stopped", "hide_children"]:
			if bool(ob.get(flag, false)): o[flag] = true
		if String(ob.get("group", "")) != "":
			o["group"] = ob.group
		objs.append(o)
	var pts := {}
	for k in points:
		pts[k] = [points[k].x, points[k].y]
	var ars := {}
	for k in areas:
		var r: Rect2i = areas[k]
		ars[k] = [[r.position.x, r.position.y], [r.end.x - 1, r.end.y - 1]]
	var zs: Array = []
	for z in zones:
		var o := {"name": z["name"], "effect": z["effect"], "shape": z["shape"]}
		if z["shape"] == "circle":
			o["center"] = [z["center"].x, z["center"].y]
			o["radius"] = z["radius"]
		else:
			var r: Rect2i = z["rect"]
			o["rect"] = [[r.position.x, r.position.y], [r.end.x - 1, r.end.y - 1]]
		if int(z.get("stacks", 1)) != 1:
			o["stacks"] = int(z["stacks"])
		zs.append(o)
	var ds: Array = []
	for d in deploy:
		var r: Rect2i = d["rect"]
		var o := {"name": d["name"], "role": d["role"], "rect": [[r.position.x, r.position.y], [r.end.x - 1, r.end.y - 1]]}
		if d["role"] == "attack":
			o["dir"] = d["dir"]
		if int(d["team"]) >= 0:
			o["team"] = d["team"]
		if String(d.get("formation", "")) != "":
			o["formation"] = d["formation"]
		if bool(d.get("hold", false)):
			o["hold"] = true
		ds.append(o)
	var result := {"format": FORMAT, "version": VERSION, "name": name, "size": [width, height]}
	result.merge(grid)
	if visual_seed != 0: result.visual_seed = visual_seed
	if not variant_pins.is_empty(): result.variant_pins = Surface.encode(variant_pins).duplicate(true)
	if variation_seed != 0: result.variation_seed = variation_seed
	if not auto_exclusions.is_empty():
		var indices := auto_exclusions.keys()
		indices.sort()
		result.auto_exclusions = indices
	result.merge({"objects": objs, "points": pts, "areas": ars, "zones": zs, "deploy": ds, "gimmicks": gimmicks})
	for k in ["world", "weather", "season", "bgm"]:
		if String(get(k)) != "":
			result[k] = String(get(k))
	if not backdrop_image.is_empty():
		result[Backdrop.FIELD] = {"image": backdrop_image}
		if not backdrop_source.is_empty(): result[Backdrop.SOURCE] = backdrop_source
	if not gimmick_scripts.is_empty():
		result["gimmick_scripts"] = gimmick_scripts.duplicate(true)
	if _object_loop_bundle != null:
		result[ObjectLoops.FIELD] = _object_loop_bundle.duplicate(true) if _object_loop_bundle is Dictionary else _object_loop_bundle
		if not _object_loop_origin.is_empty(): result[ObjectLoops.ORIGIN] = _object_loop_origin
	if _terrain_asset_model.has(TerrainAssets.FIELD):
		var bundle: Variant = _terrain_asset_model[TerrainAssets.FIELD]
		result[TerrainAssets.FIELD] = bundle.duplicate(true) if bundle is Dictionary else bundle
		result[TerrainAssets.ORIGIN] = _terrain_asset_model[TerrainAssets.ORIGIN]
	if sea!=64: result.sea=sea
	var overrides:=borders.export_at(width,Vector2i(width,height))
	if not overrides.is_empty(): result.edges=overrides
	if visual_threshold!=6: result.slope_threshold=visual_threshold
	if not cover.is_empty(): result.cover = Surface.encode(cover)
	if not side.is_empty(): result.side = Surface.encode(side)
	if save_holes:
		Footprint.set_ranges(result,void_cells)
	if not terrain_overrides.is_empty():
		result["terrain_overrides"] = terrain_overrides.duplicate(true)
	return result


# 地図ファイルの文字（行ごとに1行で、人が読みやすい形）
static func dict_to_text(m: Dictionary) -> String:
	var keys := ["format", "version", "sea", "void", "edges", "cover", "side", "slope_threshold", "variation_seed", "visual_seed", "variant_pins", "auto_exclusions", "name", "world", "weather", "season", "bgm", Backdrop.FIELD, "size", "terrain_palette", "terrain", "height", "edge", "objects", "points", "areas", "zones", "deploy", "gimmicks", "terrain_overrides", "gimmick_scripts", ObjectLoops.FIELD, TerrainAssets.FIELD]
	var parts: Array[String] = []
	for k in keys:
		if not m.has(k):
			continue
		var v = m[k]
		if k in ["terrain", "height", "edge", "objects", "zones", "deploy"] and v.size() > 0:
			var rows: Array[String] = []
			for r in v:
				rows.append("  " + JSON.stringify(r))
			parts.append(' "%s": [\n%s\n ]' % [k, ",\n".join(rows)])
		else:
			parts.append(' "%s": %s' % [k, JSON.stringify(v)])
	return "{\n" + ",\n".join(parts) + "\n}\n"


# 新しい地図（既定は全部 草地・高さ4）。#808：名前・最初の地形・高さも選べる。
static func blank_dict(w: int, h: int, map_name := "新しい地図", terrain_id := "grass", level := 4) -> Dictionary:
	var t_rows: Array[String] = []
	var h_rows: Array[String] = []
	var e_rows: Array[String] = []
	for y in h:
		t_rows.append("g".repeat(w))
		h_rows.append(("%02x" % clampi(level, 0, 255)).repeat(w))
		e_rows.append("0".repeat(w))
	return {"format": FORMAT, "version": VERSION, "name": map_name, "size": [w, h],
		"terrain_palette": {"g": terrain_id}, "terrain": t_rows, "height": h_rows, "edge": e_rows,
		"objects": [], "points": {}, "areas": {}, "zones": []}
