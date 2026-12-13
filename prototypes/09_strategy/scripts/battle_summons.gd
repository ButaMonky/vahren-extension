# 召喚の係（BATTLE-SUMMON-SKILLS §1.2・§1.3・§6、段階 S2）。
#   欄 summon がある召喚の技（C++ は溜めの後に EV_SUMMON_DUE だけを出す）と Lua の summon_unit{...} から、
#   兵種を出す・強さを決める・陣営を決める・つなぐ・消す、を1か所で行う。
#   出した召喚物の行は消えても残す（巻き戻しで生き返ったユニットにも同じ決まりが効くように）。
#   つなぐ・CPU が動かす（cpu_always）は C++ の途中保存に入らないので、復元のたびに入れ直す（§7）。
#   召喚は戦闘の乱数を引かない（並べた兵種を並べた順に全部出す）。
extends RefCounted

const Growth := preload("res://scripts/growth.gd")

const ALIVE_MAX := 24             # 使い手ごとに同時に居られる召喚物（C++ の SUMMON_ALIVE_MAX と同じ）
const LUA_CALL_LIMIT := 4         # 1回の Lua の実行で summon_unit を呼べる回数
const LUA_UNIT_LIMIT := 24        # 1回の Lua の実行で出せる体数の合計
const ROW_LIMIT := 4096           # 1戦闘で覚えておく召喚物の行
const CHECKPOINT_KEYS := ["unit", "source", "squad", "type", "vanish_with_caster", "until", "leash_to", "leash_radius",
	"player", "cpu_always"]

# 出した召喚物：{unit, source, squad, type（召喚した技の型。Lua は -1）, vanish_with_caster, until（C++ の刻み。-1＝消えない）,
#   leash_to, leash_radius, player（プレイヤーが指示できる new_player）, cpu_always}
var rows: Array = []
var _warned := {}
# 1回の Lua の実行で使った回数・体数（Lua を動かす前に begin_lua で 0 に戻す）。
var lua_calls := 0
var lua_units := 0


func clear() -> void:
	rows.clear()
	_warned.clear()
	lua_calls = 0
	lua_units = 0


func warn_once(key: String, message: String) -> void:
	if not _warned.has(key):
		_warned[key] = true
		push_warning(message)


func begin_lua() -> void:
	lua_calls = 0
	lua_units = 0


# 欄 summon の技の溜めが終わった（EV_SUMMON_DUE）。今の技の数（alive_cap）の残りで切って出す。
func spawn_due(sim, source: int, kind: int, options: Dictionary) -> Array[int]:
	var cap := int(options.get("alive_cap", ALIVE_MAX)) - _alive_by(sim, source, kind)
	return spawn(sim, source, options, kind, cap)


# 出す本体。options は CombatSkill.summon_options の形（Lua は sim が同じ形に直して渡す）。
#   limit：出せる数の上限（-1 は上限なし。使い手ごとの同時の数は別に見る）。出た番号を出た順に返す。
func spawn(sim, source: int, options: Dictionary, kind := -1, limit := -1) -> Array[int]:
	var out: Array[int] = []
	if sim.winner != -1 or source < 0 or source >= sim.n or sim.alive[source] == 0:
		return out
	# 召喚物は召喚できない（今の C++ の決まりと同じ）。
	if source < sim.summon_sources.size() and sim.summon_sources[source] >= 0:
		return out
	var side := String(options.get("side", "ally"))
	var team: int = sim.team[source]
	if side == "enemy":
		if team > 1:
			return out
		team = 1 - team
	elif side == "neutral":
		team = 2
	var room := ALIVE_MAX - _alive_by(sim, source, -2)
	if limit >= 0:
		room = mini(room, limit)
	var kinds := PackedInt32Array()
	var ids: Array[String] = []
	for id: String in options.get("units", []):
		var number: int = sim.form_type(id, "", "")
		if number < 0:
			warn_once("unit:" + id, "召喚する兵種 %s が見つからないため出しません。" % id)
			continue
		for i in int(options.get("count", 1)):
			if kinds.size() >= room:
				break
			kinds.append(number)
			ids.append(id)
	if kinds.is_empty():
		return out
	var squad_mode := String(options.get("squad", "new"))
	var join := squad_mode == "join" and side == "ally"
	var result: Dictionary = sim.native.summon_units(source, kinds, _center(sim, source, options), join, team)
	var squad := int(result.get("squad", -1))
	if squad < 0:
		return out
	for unit: int in result.get("units", PackedInt32Array()):
		out.append(unit)
	sim._read_summon_sources = true
	sim._pull()
	if join and squad < sim.squad_members.size():
		sim.squad_members[squad] = sim.native.get_squad_members(squad)
	var cpu := side != "ally"
	if cpu:
		sim.native.set_squad_cpu_always(squad, true)
	var leash_to := -1
	var leash_radius := 0.0
	var follow: Dictionary = options.get("follow", {})
	if not follow.is_empty() and not join:
		match String(follow.get("to")):
			"caster":
				leash_to = source
			"person":
				leash_to = sim._living_person_unit(String(follow.get("person", "")))
			"unit":
				var unit := int(follow.get("unit", -1))
				leash_to = unit if unit >= 0 and unit < sim.n and sim.alive[unit] != 0 else -1
		leash_radius = float(follow.get("radius", 1.0))
		if leash_to >= 0:
			sim.native.set_squad_leash(squad, leash_to, leash_radius)
	var seconds := int(options.get("seconds", 0))
	var until: int = sim.native_tick + maxi(1, roundi(float(seconds) / sim.dt)) if seconds > 0 else -1
	var level := _level(sim, source, options.get("level", {}))
	for i in out.size():
		_set_level(sim, out[i], ids[i], level)
		if rows.size() < ROW_LIMIT:
			rows.append({"unit": out[i], "source": source, "squad": squad, "type": kind,
				"vanish_with_caster": bool(options.get("vanish_with_caster", true)), "until": until,
				"leash_to": leash_to, "leash_radius": leash_radius, "player": squad_mode == "new_player" and not join,
				"cpu_always": cpu})
		else:
			warn_once("rows", "召喚物が多すぎるため、これより後の召喚物は消える時刻・つなぎを覚えません。")
	return out


# 刻みの最後：使い手が倒れた・撤退した、または時間が来た召喚物を、倒れた扱いにせず消す（§1.2 ④）。
func step(sim) -> void:
	if rows.is_empty() or sim.winner != -1:
		return
	var gone := false
	for row: Dictionary in rows:
		var unit := int(row.unit)
		if unit >= sim.n or sim.alive[unit] == 0:
			continue
		var source := int(row.source)
		var lost_caster: bool = row.vanish_with_caster and (source < 0 or source >= sim.n or sim.alive[source] == 0)
		var timed_out: bool = int(row.until) >= 0 and sim.native_tick >= int(row.until)
		if (lost_caster or timed_out) and sim.native.dismiss_unit(unit):
			gone = true
	if gone:
		sim._pull()


# 途中保存の読み込み・巻き戻しの後：C++ に入らない印（つなぎ・cpu_always）を全部入れ直す。
func reapply(sim) -> void:
	if not sim.native.has_method("set_squad_cpu_always"):
		return
	var done := {}
	var living: PackedByteArray = sim.native.get_alive()
	for row: Dictionary in rows:
		var squad := int(row.squad)
		if done.has(squad) or squad < 0 or squad >= sim.native.squad_count():
			continue
		done[squad] = true
		if row.cpu_always:
			sim.native.set_squad_cpu_always(squad, true)
		if int(row.leash_to) >= 0 and int(row.leash_to) < living.size() and living[int(row.leash_to)] != 0:
			sim.native.set_squad_leash(squad, int(row.leash_to), float(row.leash_radius))


# プレイヤーが指示できない部隊（敵・中立の召喚物。§1.3）。
func cpu_squad(squad: int) -> bool:
	return rows.any(func(row: Dictionary) -> bool: return int(row.squad) == squad and row.cpu_always)


# 「別の部隊でプレイヤーが指示」（new_player）の部隊なら、呼び手の番号。違えば -1。
func player_source(squad: int) -> int:
	for row: Dictionary in rows:
		if int(row.squad) == squad and row.player:
			return int(row.source)
	return -1


func checkpoint_rows() -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		var copy: Array = []
		for key: String in CHECKPOINT_KEYS:
			copy.append(row[key])
		out.append(copy)
	return out


# 保存の行を確かめる。正しければ行の配列、誤りなら null。
static func read_rows(value: Variant, unit_count: int, squad_count: int, type_count: int) -> Variant:
	if not value is Array or value.size() > ROW_LIMIT:
		return null
	var out: Array = []
	var seen := {}
	for row: Variant in value:
		if not row is Array or row.size() != CHECKPOINT_KEYS.size():
			return null
		var unit: Variant = row[0]
		var source: Variant = row[1]
		var squad: Variant = row[2]
		var kind: Variant = row[3]
		var until: Variant = row[5]
		var leash_to: Variant = row[6]
		var leash_radius: Variant = row[7]
		if not (unit is int and source is int and squad is int and kind is int and until is int and leash_to is int) \
				or not (leash_radius is float or leash_radius is int) or not (row[4] is bool and row[8] is bool and row[9] is bool):
			return null
		if unit < 0 or unit >= unit_count or seen.has(unit) or source < 0 or source >= unit_count or squad < 0 \
				or squad >= squad_count or kind < -1 or kind >= type_count or until < -1 or leash_to < -1 \
				or leash_to >= unit_count or float(leash_radius) < 0.0 or float(leash_radius) > 64.0:
			return null
		seen[unit] = true
		out.append({"unit": unit, "source": source, "squad": squad, "type": kind, "vanish_with_caster": row[4],
			"until": until, "leash_to": leash_to, "leash_radius": float(leash_radius), "player": row[8], "cpu_always": row[9]})
	return out


# 使い手の生きている召喚物の数。kind >= 0 はその技の分だけ、-2 は全部（C++ の数えと同じ。データの道でない今の召喚も数える）。
func _alive_by(sim, source: int, kind: int) -> int:
	var count := 0
	if kind == -2:
		for unit in mini(sim.n, sim.summon_sources.size()):
			if sim.summon_sources[unit] == source and sim.alive[unit] != 0:
				count += 1
		return count
	for row: Dictionary in rows:
		if int(row.source) == source and int(row.type) == kind and int(row.unit) < sim.n and sim.alive[int(row.unit)] != 0:
			count += 1
	return count


# ⑥ 出る中心：使い手のそば（★）／狙った相手のそば／指定の人材のそば。居なければ使い手のそば。
func _center(sim, source: int, options: Dictionary) -> Vector2:
	var at: Vector2 = sim.pos[source]
	match String(options.get("place", "caster")):
		"target":
			var targets: PackedInt32Array = sim.native.get_targets()
			var target := targets[source] if source < targets.size() else -1
			if target >= 0 and target < sim.n and sim.alive[target] != 0:
				at = sim.pos[target]
		"person":
			var unit: int = sim._living_person_unit(String(options.get("place_person", "")))
			if unit >= 0:
				at = sim.pos[unit]
		"point":
			var point: Variant = options.get("point")
			if point is Vector2:
				at = point
		"near":
			var near := int(options.get("near", -1))
			if near >= 0 and near < sim.n and sim.alive[near] != 0:
				at = sim.pos[near]
	return at


# ⑤ 強さ：使い手のレベルの○％（★ 20％）か、決まったレベル。成長の無い戦闘は部隊のレベル（無ければ 1）。
func _level(sim, source: int, value: Variant) -> int:
	if value is Dictionary and value.has("fixed"):
		return maxi(1, int(value.fixed))
	var percent := int(value.get("percent", 20)) if value is Dictionary else 20
	return maxi(1, floori(float(sim.caster_level(source)) * float(percent) / 100.0))


func _set_level(sim, unit: int, id: String, level: int) -> void:
	var def: Variant = sim._late_source.get("unit_defs", {}).get(id)
	if not def is Dictionary or not sim.native.has_method("set_unit_growth"):
		return
	var rules: Dictionary = sim._growth_rules_all
	level = mini(level, Growth.level_cap(def, rules))
	if level > 1:
		sim._set_unit_growth(unit, def, level, {}, rules, {})
