# 戦闘の計算の窓口（試作06）。重い計算は C++ の BattleNative（native/ フォルダ）が行い、
# ここはデータを渡す・命令を伝える・結果を配列で受け取るだけ。
#
# 表示側は、ユニットや部隊の状態を「番号で引く配列」で読む（1体ずつのオブジェクトは作らない）
#   pos[i]・facing[i]・hp[i]・alive[i]・eff[i]（効果のビット）…毎刻み更新
#   team[i]・utype[i]（兵種の番号）・squad_of[i]・radius[i]・fly[i]・max_hp[i] …変わらない
#   squad_alive[s]・squad_leader[s]・squad_order[s]（0:なし 1:移動 2:攻撃）・squad_goal[s]・squad_team[s]・squad_members[s]
# 同じ地図・同じ配置・同じ命令・同じ乱数の種なら、同じ結果になる（命令は order_log に記録）
extends RefCounted

const BattleMap := preload("res://scripts/battle_map.gd")
const GimmickRunner := preload("res://scripts/gimmick_runner.gd")

var map: BattleMap
var gimmicks: GimmickRunner           # ギミックの台本のうち、計算に効く部分（地形の変化・当たり判定）
var rules := {}
var native                            # BattleNative（C++）
var dt := 1.0 / 30.0
var tick := 0
var winner := -1
var auto_teams := [true, true]
var types: Array = []                 # 兵種の番号 → 定義（units.json の中身）
var type_ids: Array[String] = []
var effect_names: Array[String] = []  # 効果のビットの番号 → 名前
var order_log: Array = []
var events: Array = []                # この刻みに起きたこと {"type","from","to","ranged","high"} など（want_events のときだけ作る）
var want_events := false              # 表示の光る・攻撃の線は C++ の SpriteBatcher が直接読むので、ふだんは作らない

var n := 0
var pos := PackedVector2Array()
var facing := PackedVector2Array()
var hp := PackedFloat32Array()
var max_hp := PackedFloat32Array()
var alive := PackedByteArray()
var eff := PackedInt32Array()
var team := PackedInt32Array()
var utype := PackedInt32Array()
var squad_of := PackedInt32Array()
var radius := PackedFloat32Array()
var fly := PackedByteArray()

var squad_n := 0
var squad_alive := PackedInt32Array()
var squad_leader := PackedInt32Array()
var squad_order := PackedInt32Array()
var squad_team := PackedInt32Array()
var squad_goal := PackedVector2Array()
var squad_members: Array[PackedInt32Array] = []


# マス i の [歩けるか(0/1), 進む重さ, 地形の効果のビット]
func cell_props(i: int) -> Array:
	var td: Dictionary = map.terrain_defs[map.terrain[i]]
	var w := 1 if bool(td.get("passable", true)) and map.blocked[i] == 0 else 0
	var bits := 0
	for e in td.get("effects", []):
		bits |= 1 << _effect_bit(String(e))
	return [w, int(td["move_cost"]), bits]


func setup(p_map: BattleMap, stage: Dictionary, unit_defs: Dictionary, p_rules: Dictionary, p_seed: int, p_gimmicks: Array = []) -> void:
	map = p_map
	rules = p_rules
	dt = 1.0 / float(rules["tick_rate"])
	native = ClassDB.instantiate("BattleNative")
	if native == null:
		push_error("C++ の部品（BattleNative）が読み込めません。bin フォルダの .dll / .so と battle.gdextension を確かめてください")
		return
	# 地図：高さ・歩けるか・進む重さ・地形の効果（ビット）
	var cells := map.width * map.height
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	var tfx := PackedInt32Array()
	walk.resize(cells)
	cost.resize(cells)
	tfx.resize(cells)
	effect_names.clear()
	for i in cells:
		var pr := cell_props(i)
		walk[i] = pr[0]
		cost[i] = pr[1]
		tfx[i] = pr[2]
	native.set_map(map.width, map.height, map.heights, walk, cost, tfx)
	for z in map.zones:
		var bit := 1 << _effect_bit(String(z["effect"]))
		if z["shape"] == "circle":
			var c: Vector2 = z["center"]
			native.add_zone_circle(c.x, c.y, float(z["radius"]), bit)
		else:
			var r: Rect2i = z["rect"]
			native.add_zone_rect(r.position.x, r.position.y, r.end.x - 1, r.end.y - 1, bit)
	native.set_rules(rules)
	# 兵種
	types.clear()
	type_ids.clear()
	var type_index := {}
	for id in unit_defs:
		if typeof(unit_defs[id]) != TYPE_DICTIONARY:
			continue
		type_index[id] = types.size()
		types.append(unit_defs[id])
		type_ids.append(String(id))
		native.add_unit_type(unit_defs[id])
	# 部隊
	native.begin(p_seed)
	for s in stage["squads"]:
		var sid: int = native.add_squad(int(s["team"]), type_index[String(s["leader"])],
			Vector2(float(s["x"]), float(s["y"])), Vector2(float(s["facing"][0]), float(s["facing"][1])))
		var troops := PackedInt32Array()
		for tr in s["troops"]:
			for i in int(tr["count"]):
				troops.append(type_index[String(tr["type"])])
		native.add_troops(sid, troops)
	native.finish_setup()
	gimmicks = GimmickRunner.new()
	gimmicks.setup(self, p_gimmicks)
	# 変わらない情報
	n = native.unit_count()
	var info: PackedInt32Array = native.get_unit_info()
	team.resize(n)
	utype.resize(n)
	squad_of.resize(n)
	radius.resize(n)
	fly.resize(n)
	for i in n:
		team[i] = info[i * 3]
		utype[i] = info[i * 3 + 1]
		squad_of[i] = info[i * 3 + 2]
		var t: Dictionary = types[utype[i]]
		radius[i] = float(t["radius"])
		fly[i] = 1 if String(t["move"]) == "fly" else 0
	max_hp = native.get_max_hp()
	squad_n = native.squad_count()
	squad_members.clear()
	for s in squad_n:
		squad_members.append(native.get_squad_members(s))
	order_log.clear()
	for t in 2:
		native.set_auto_team(t, auto_teams[t])
	_pull()


func _effect_bit(name: String) -> int:
	var i := effect_names.find(name)
	if i < 0:
		effect_names.append(name)
		i = effect_names.size() - 1
	return i


# C++ から最新の状態を受け取る
func _pull() -> void:
	tick = native.get_tick()
	winner = native.get_winner()
	pos = native.get_positions()
	facing = native.get_facings()
	hp = native.get_hp()
	alive = native.get_alive()
	eff = native.get_effects()
	var st: PackedInt32Array = native.get_squad_state()
	squad_alive.resize(squad_n)
	squad_leader.resize(squad_n)
	squad_order.resize(squad_n)
	squad_team.resize(squad_n)
	for s in squad_n:
		squad_alive[s] = st[s * 4]
		squad_leader[s] = st[s * 4 + 1]
		squad_order[s] = st[s * 4 + 2]
		squad_team[s] = st[s * 4 + 3]
	squad_goal = native.get_squad_goals()


func step() -> void:
	if winner == -1:
		gimmicks.step(tick + 1)
	native.step()
	_pull()
	events.clear()
	if not want_events:
		return
	var ev: PackedFloat32Array = native.get_events()
	for k in range(0, ev.size(), 5):
		var flags := int(ev[k + 3])
		match int(ev[k]):
			0: events.append({"type": "hit", "from": int(ev[k + 1]), "to": int(ev[k + 2]), "ranged": (flags & 1) != 0, "high": (flags & 2) != 0, "dmg": ev[k + 4]})
			1: events.append({"type": "death", "id": int(ev[k + 1])})
			2: events.append({"type": "promote", "squad": int(ev[k + 1]), "id": int(ev[k + 2])})


func order_move(squad_id: int, p: Vector2) -> void:
	native.order_move(squad_id, p)
	order_log.append([tick, squad_id, "move", p])
	_pull()


func order_attack(squad_id: int, target: int) -> void:
	native.order_attack(squad_id, target)
	order_log.append([tick, squad_id, "attack", target])
	_pull()


func set_auto(t: int, on: bool) -> void:
	auto_teams[t] = on
	native.set_auto_team(t, on)


func alive_count(t: int) -> int:
	return native.alive_count(t)


func checksum() -> String:
	return native.checksum()


# 測定用：グリッド・部隊・ユニット・押し合いにかかった時間の合計（ms）
func profile() -> PackedFloat32Array:
	return native.get_profile()


func type_of(i: int) -> Dictionary:
	return types[utype[i]]
