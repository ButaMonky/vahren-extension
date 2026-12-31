# 物が弾を止める（blocks_shots、#3117）・物の後ろの兵を守る（cover、#3118）ためのマスの値を作り、C++ へ送る係。
# ・弾を止める値：そのマスの地面から上の物の高さ（0 = 止めない）。
#   歩ける物（城壁の上・足場）のマスは 1（上に立つ兵は越えて撃てる。下から撃つ弾は止まる）。
#   それ以外は物の高さ。ただし MIN_HEIGHT（3）より低ければ 3 にする（同じ高さの平地どうしなら必ず止まる）。
# ・遮蔽の値：0〜100 %。
# ・壊れた・燃え尽きた物は、定義の broken・states の broken／burnt に書いたときだけ止める・守る（書かなければ止めない・守らない）。
# ・地図に置いた物（map.objects）だけを見る。草木の自動配置の物は対象外。地面に描く物・浮かせた物・触れない物も対象外。
# ・止められた弾が当たる物（#3117 の続き）：弾を止めるマスに体力のある物（耐久物 structures.gd）があれば、止められた弾は
#   その物に当たる（爆発する弾はそこで爆発する）。マスごとの耐久物のユニットの番号を、番号が決まった後（link_units の後）に送る。
# ・瓦礫の体力（#3117 の続き）：壊れた後も弾を止める瓦礫に rubble_hp（定義の broken・states の broken／burnt。守りは同じ所の armor、
#   書かなければ 0）を書くと、止めた弾で削れる。削れきった物には rubble_cleared が付き、弾を止めない（絵は削りきった絵 cleared_image、無ければ描かない。object_states.gd）。
#   削るのは C++（battle_shot_block.cpp）、印を付けて送り直すのは structures.gd。
# ・弾の線の高さ・山なりの弾・遮蔽の向き・止められた弾・爆風が壁を越えない決まりは native/core/battle_shot_block.cpp の頭に書いてある。
extends RefCounted

const BattleMap := preload("res://scripts/battle_map.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const ObjectUnder := preload("res://scripts/object_under.gd")

const MIN_HEIGHT := 3


# 物の今の状態での [弾を止めるか, 遮蔽 %]。
static func values(ob: Dictionary) -> Array:
	var def: Dictionary = ob["def"]
	# どこにも書いていない物はすぐ飛ばす（ほとんどの物はここで終わる）
	if not def.has("blocks_shots") and not def.has("cover") and not def.has("broken") and not def.has("states"):
		return [false, 0]
	var st := "normal" if bool(ob.get("_shape_pending", false)) else ObjectStates.art_state(ob)
	if st == "broken" or st == "burnt":
		var over := broken_over(def, st == "burnt")
		var stops := bool(over.get("blocks_shots", false)) and not bool(ob.get("rubble_cleared", false))   # 削れきった瓦礫は止めない
		return [stops, _percent(over.get("cover", 0))]
	var p: Dictionary = BattleMap.obj_props(ob)
	return [bool(p.get("blocks_shots", false)), _percent(p.get("cover", 0))]


# 壊れた・燃え尽きた物の性質：定義の broken に states の broken（燃え尽きたなら burnt も）を重ねたもの（定義そのものの欄は入れない）
static func broken_over(def: Dictionary, burnt: bool) -> Dictionary:
	var over := {}
	var b: Variant = def.get("broken")
	if b is Dictionary: over.merge(b, true)
	over.merge(ObjectStates.extra(def, "broken"), true)
	if burnt: over.merge(ObjectStates.extra(def, "burnt"), true)
	return over


# 瓦礫の [体力, 守り]：壊れた後も弾を止める瓦礫に rubble_hp（1 以上）を書いたときだけ。無ければ空（今までどおり削れない）。
static func rubble_of(def: Dictionary, burnt: bool) -> Array:
	if not def.has("broken") and not def.has("states"): return []
	var over := broken_over(def, burnt)
	var hp: Variant = over.get("rubble_hp")
	if not bool(over.get("blocks_shots", false)) or not (hp is int or hp is float) or float(hp) <= 0.0: return []
	var armor: Variant = over.get("armor", 0)
	return [float(hp), maxf(0.0, float(armor)) if (armor is int or armor is float) else 0.0]


# 遮蔽の値を 0〜100 の整数にそろえる（数でなければ 0）
static func _percent(v: Variant) -> int:
	if not (v is int or v is float): return 0
	return clampi(int(v), 0, 100)


# 地図全体のマスの値：[止める高さ, 遮蔽 %]（どちらも PackedByteArray）。値のある物が1つも無ければ空の配列2つ。
static func grids(map: BattleMap, candidates = null) -> Array:
	var block := PackedByteArray()
	var cover := PackedByteArray()
	for ob: Dictionary in (map.objects if candidates == null else candidates):
		var v := values(ob)
		var stops: bool = v[0]
		var guard: int = v[1]
		if not stops and guard <= 0: continue
		if BattleMap.is_decal(ob) or BattleMap.object_lift(ob) > 0 or bool(BattleMap.obj_props(ob).get("ghost", false)):
			continue
		if block.is_empty():
			block.resize(map.width * map.height)   # 0 で埋まる
			cover.resize(map.width * map.height)
		for e: Array in map.object_footprint(ob):
			var c: Vector2i = e[0]
			if not map.in_bounds(c): continue
			var i := map.idx(c)
			if stops:
				var h := 1 if String(e[1]) == "walk" else clampi(maxi(int(e[2]), MIN_HEIGHT), 1, 255)
				block[i] = maxi(block[i], h)
			if guard > 0:
				cover[i] = maxi(cover[i], guard)
	return [block, cover]


# 今の地図の値を C++ へ丸ごと送る（戦闘の準備・地図の切り替え・物が壊れてマスが変わったとき）。
static func send(sim, candidates = null) -> void:
	if sim.native == null or sim.map == null: return
	var g := grids(sim.map, candidates)
	sim.native.set_shot_grid(g[0], g[1])


# 止められた弾が当たる物のマス（ユニットの番号、−1 = いない）。弾を止める物か下を通れる橋（橋の板）の、体力のある物だけ。
#   今は止めないが、壊れた後・足せる状態で止めるかもしれない物（定義のどこかに blocks_shots がある物）も入れる。
#   1つのマスに2つ以上あれば、今止める物・下を通れる橋を先に、次にそのマスで高い物、同じなら先に置いた物。
#   該当する物が1つも無ければ空の配列（止められた弾は何にも当たらない）。
static func owners(sim) -> PackedInt32Array:
	var out := PackedInt32Array()
	if sim.map == null or sim.structures == null: return out
	var map: BattleMap = sim.map
	var rank := PackedInt32Array()
	for s: Dictionary in sim.structures.list:
		var unit: int = s.get("unit", -1)
		var ob: Dictionary = s.ob
		if unit < 0 or BattleMap.is_decal(ob) or BattleMap.object_lift(ob) > 0 or BattleMap.is_ghost(ob):
			continue
		var now: bool = values(ob)[0] or ObjectUnder.object_clearance(ob) >= 0
		if not now and not JSON.stringify(ob["def"]).contains("\"blocks_shots\""):
			continue
		if out.is_empty():
			out.resize(map.width * map.height)
			out.fill(-1)
			rank.resize(map.width * map.height)   # 0 で埋まる
		for e: Array in map.object_footprint(ob):
			var c: Vector2i = e[0]
			if not map.in_bounds(c): continue
			var i := map.idx(c)
			var r := (512 if now else 256) + clampi(int(e[2]), 0, 255)
			if r > rank[i]:
				rank[i] = r
				out[i] = unit
	return out


# 止められた弾が当たる物のマスを C++ へ送る（耐久物の番号が決まった後：戦闘の準備・地図の切り替えの link_units の後）。
static func send_owners(sim) -> void:
	if sim.native == null or sim.map == null or not sim.native.has_method("set_shot_owners"): return
	sim.native.set_shot_owners(owners(sim))
