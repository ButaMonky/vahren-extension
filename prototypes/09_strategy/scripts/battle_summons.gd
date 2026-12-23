# 召喚の係（BATTLE-SUMMON-SKILLS §1.2・§1.3・§6、段階 S2）。
#   欄 summon がある召喚の技（C++ は溜めの後に EV_SUMMON_DUE だけを出す）と Lua の summon_unit{...} から、
#   兵種を出す・強さを決める・陣営を決める・つなぐ・消す、を1か所で行う。
#   出した召喚物の行は消えても残す（巻き戻しで生き返ったユニットにも同じ決まりが効くように）。
#   つなぐ・CPU が動かす（cpu_always）は C++ の途中保存に入らないので、復元のたびに入れ直す（§7）。
#   召喚は戦闘の乱数を引かない（並べた兵種を並べた順に全部出す）。
#   ⑨ 限度数（§1.4、段階 S2b）：A の行（技の欄 limits）を発動の前と出す時に見る。uses・spawned は鍵ごとに数えて持ち、
#   alive は召喚物の表から数える。C の足し引きは状態の summon_limit と Lua の summon_limit_add（戦闘の終わりまで、巻き戻しで戻らない）。
#   人材を呼ぶ（写し。§2、段階 S3）：options.persons の人材を1人ずつ、隊長1人だけの部隊として出す。型は人材の兵種・技・補正・装備、
#   強さはその人材のレベル（戦闘に本人がいればその時の値）。C++ の person は -1 のまま、origin に元の人材の番号を付ける。
extends RefCounted

const Growth := preload("res://scripts/growth.gd")
const Forever := preload("res://scripts/summon_forever.gd")

const ALIVE_MAX := 24             # 使い手ごとに同時に居られる召喚物（C++ の SUMMON_ALIVE_MAX と同じ）
const LUA_CALL_LIMIT := 4         # 1回の Lua の実行で summon_unit を呼べる回数
const LUA_UNIT_LIMIT := 24        # 1回の Lua の実行で出せる体数の合計
const ROW_LIMIT := 4096           # 1戦闘で覚えておく召喚物の行
const COUNT_LIMIT := 4096         # ⑨ の数えの鍵（uses・spawned）
const ADD_LIMIT := 4096           # Lua の summon_limit_add の行
const ADD_TOTAL_MAX := 999        # Lua の足し引きの合計（-999〜999）
const BYS := ["skill", "caster", "squad", "side", "field"]
const CHECKPOINT_KEYS := ["unit", "source", "squad", "type", "vanish_with_caster", "until", "leash_to", "leash_radius",
	"player", "cpu_always"]

# 出した召喚物：{unit, source, squad, type（召喚した技の型。Lua は -1）, vanish_with_caster, until（C++ の刻み。-1＝消えない）,
#   leash_to, leash_radius, player（プレイヤーが指示できる new_player）, cpu_always}
var rows: Array = []
# ⑨ の数え：[what, by, 鍵] → 数。鍵は skill：[使い手, 技の鍵]／caster：使い手／squad：部隊／side：陣営／field：0。
var counts := {}
# ⑨ forever（段階 S6b、#1779）：[what, by, 鍵] → 数。鍵は skill：[人材ID, 技ID]／caster・squad：人材ID／side：陣営／field：0。
#   forever_base は戦闘の前までの数え（戦略の保存から。戦闘の途中保存には入れない）、forever_added はこの戦闘で増えた分。
var forever_base := {}
var forever_added := {}
# Lua の summon_limit_add を適用した順：[unit, n, what（"" はどれでも）, skill（"" はどれでも）]
var limit_adds: Array = []
# 写し（段階 S3）：ユニット番号 → 元の人材ID。C++ の origin は保存に入らないので、復元のたびに入れ直す。
var origins := {}
var _warned := {}
# 1回の Lua の実行で使った回数・体数（Lua を動かす前に begin_lua で 0 に戻す）。
var lua_calls := 0
var lua_units := 0


func clear() -> void:
	rows.clear()
	counts.clear()
	forever_base.clear()
	forever_added.clear()
	limit_adds.clear()
	origins.clear()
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


# 欄 summon の技の溜めが終わった（EV_SUMMON_DUE）。⑨ A の行の残りで切って出す（溜めの間にほかの人が呼んだ分）。
func spawn_due(sim, source: int, kind: int, options: Dictionary) -> Array[int]:
	return spawn(sim, source, options, kind, room(sim, source, kind, options))


# ⑨ A：この技であと何体出せるか（uses の行が使い切りなら 0）。行は全部満たすときだけ。
func room(sim, caster: int, kind: int, options: Dictionary) -> int:
	if caster < 0 or caster >= sim.n:
		return 0
	var skill: String = sim.summon_skill_key(kind)
	var left := ALIVE_MAX
	for row: Dictionary in options.get("limits", []):
		var span := String(row.get("span", "battle"))
		# 人材でない使い手の forever の行は数えない（その行は見ない。§15-8）。
		if span == "forever" and forever_key(sim, String(row.by), caster, skill) == null:
			continue
		var used := count(sim, String(row.what), String(row.by), caster, skill, span)
		var cap := limit_of(sim, caster, row, skill)
		if row.what == "uses":
			if used >= cap:
				return 0
		else:
			left = mini(left, cap - used)
	return maxi(0, left)


# ⑨ の数（B の summon_count と同じ）。alive は今生きている召喚物、uses・spawned はこの戦闘の数え。
func count(sim, what: String, by: String, caster: int, skill: String, span := "battle") -> int:
	if caster < 0 or caster >= sim.n:
		return 0
	if span == "forever":
		var key: Variant = forever_key(sim, by, caster, skill)
		if key == null or what == "alive":
			return 0
		var slot := [what, by, key]
		return int(forever_base.get(slot, 0)) + int(forever_added.get(slot, 0))
	if what != "alive":
		return int(counts.get([what, by, _key(sim, by, caster, skill)], 0))
	var total := 0
	match by:
		"skill":
			for row: Dictionary in rows:
				var unit := int(row.unit)
				if int(row.source) == caster and unit < sim.n and sim.alive[unit] != 0 \
						and sim.summon_skill_key(int(row.type)) == skill:
					total += 1
		_:
			var key: Variant = _key(sim, by, caster, skill)
			for unit in mini(sim.n, sim.summon_sources.size()):
				var source: int = sim.summon_sources[unit]
				if source >= 0 and sim.alive[unit] != 0 and _key(sim, by, source, skill) == key:
					total += 1
	return total


# ⑨ A の行の上限：max（数か能力から）＋ C の足し引き。0 未満は 0。
func limit_of(sim, caster: int, row: Dictionary, skill: String) -> int:
	var cap := 0
	var limit: Variant = row.get("max", 0)
	if limit is Dictionary:
		var stat := String(limit.get("stat", "level"))
		var value := 0.0
		match stat:
			"level":
				value = float(sim.caster_level(caster))
			"hp":
				value = float(sim.max_hp[caster])
			"atk":
				value = float(sim._unit_stat(caster, "attack"))
			"def":
				value = float(sim._unit_stat(caster, "defense"))
			"speed":
				value = float(sim._unit_stat(caster, "move"))
		cap = floori(value * float(limit.get("percent", 100)) / 100.0) + int(limit.get("add", 0))
	else:
		cap = int(limit)
	return maxi(0, maxi(0, cap) + added(sim, caster, String(row.what), skill))


# ⑨ C：使い手にかかっている状態の summon_limit（add × 重ね数）と、Lua の summon_limit_add の合計。
func added(sim, caster: int, what: String, skill: String) -> int:
	var total := 0
	if sim.native.has_method("get_unit_effects"):
		var list: PackedInt32Array = sim.native.get_unit_effects(caster)
		for i in range(0, list.size(), 3):
			var effect := list[i]
			if effect < 0 or effect >= sim.effect_ids.size():
				continue
			var rows_c: Variant = sim.effect_defs.get(sim.effect_ids[effect], {}).get("summon_limit")
			if not rows_c is Array:
				continue
			for item: Variant in rows_c:
				if item is Dictionary and _matches(item.get("what", ""), item.get("skill", ""), what, skill) \
						and (item.get("add") is int or item.get("add") is float):
					total += int(item.add) * list[i + 1]
	var lua := 0
	for item: Array in limit_adds:
		if int(item[0]) == caster and _matches(item[2], item[3], what, skill):
			lua = clampi(lua + int(item[1]), -ADD_TOTAL_MAX, ADD_TOTAL_MAX)
	return total + lua


# Lua の summon_limit_add の要求（[unit, n, what, skill]）を書いた順に足す。
func apply_limit_adds(sim, requests: Variant) -> void:
	if not requests is Array:
		return
	for row: Variant in requests:
		if not row is Array or row.size() != 4 or not (row[0] is int or row[0] is float) or not (row[1] is int or row[1] is float):
			continue
		var unit := int(row[0])
		var n := clampi(int(row[1]), -99, 99)
		if unit < 0 or unit >= sim.n:
			continue
		if limit_adds.size() >= ADD_LIMIT:
			warn_once("adds", "summon_limit_add が多すぎるため、これより後の足し引きは使いません。")
			return
		limit_adds.append([unit, n, String(row[2]), String(row[3])])


static func _matches(row_what: Variant, row_skill: Variant, what: String, skill: String) -> bool:
	return (String(row_what).is_empty() or String(row_what) == what) and (String(row_skill).is_empty() or String(row_skill) == skill)


# by の鍵。side は呼び手の陣営（召喚物の陣営ではない）。
func _key(sim, by: String, caster: int, skill: String) -> Variant:
	match by:
		"skill":
			return [caster, skill]
		"caster":
			return caster
		"squad":
			return int(sim.squad_of[caster]) if caster < sim.squad_of.size() else -1
		"side":
			var root := caster
			var guard := 0
			while root < sim.summon_sources.size() and sim.summon_sources[root] >= 0 and guard < 64:
				root = sim.summon_sources[root]
				guard += 1
			return int(sim.team[root])
	return 0


# forever の鍵。使い手が本人の人材（写しでない元の隊長）でなければ null（数えない）。
#   skill：[人材ID, 技ID]（技IDの無い Lua の召喚は null）／caster：人材ID／squad：使い手の部隊の元の隊長の人材ID／
#   side：使い手の陣営／field：0。
func forever_key(sim, by: String, caster: int, skill: String) -> Variant:
	if caster < 0 or caster >= sim.n:
		return null
	var person: String = sim._unit_person_id(caster)
	if person.is_empty():
		return null
	match by:
		"skill":
			var slot := Forever.slot_of(by, skill)
			return null if slot.is_empty() else [person, skill]
		"caster":
			return person
		"squad":
			var squad: int = int(sim.squad_of[caster]) if caster < sim.squad_of.size() else -1
			if squad < 0 or squad >= sim.squad_members.size() or sim.squad_members[squad].is_empty():
				return null
			var leader: String = sim._unit_person_id(int(sim.squad_members[squad][0]))
			return null if leader.is_empty() else leader
		"side":
			return _key(sim, by, caster, skill)
		"field":
			return 0
	return null


# 戦闘の前までの forever の数え（ステージの _summon_forever：{"persons": {人材ID: 表}, "sides": {"陣営": 表}, "field": 表}）。
func setup_forever(value: Variant) -> void:
	forever_base.clear()
	forever_added.clear()
	if not value is Dictionary:
		return
	var persons: Variant = value.get("persons", {})
	if persons is Dictionary:
		for person: Variant in persons:
			if not person is String:
				continue
			var holder := Forever.clean(persons[person], "person")
			for what: String in holder:
				for slot: String in holder[what]:
					if slot.begins_with("skill:"):
						forever_base[[what, "skill", [person, slot.substr(6)]]] = int(holder[what][slot])
					else:
						forever_base[[what, slot, person]] = int(holder[what][slot])
	var sides: Variant = value.get("sides", {})
	if sides is Dictionary:
		for side: Variant in sides:
			if side is String and String(side).is_valid_int() and int(side) >= 0 and int(side) <= 2:
				var holder := Forever.clean(sides[side], "faction")
				for what: String in holder:
					forever_base[[what, "side", int(side)]] = int(holder[what].get("side", 0))
	var field := Forever.clean(value.get("field", {}), "field")
	for what: String in field:
		forever_base[[what, "field", 0]] = int(field[what].get("field", 0))


# この戦闘で増えた forever の数えを、戦略へ返す形にする。sides は陣営の番号 → 勢力ID。
func forever_result(sides: Dictionary) -> Dictionary:
	var out := {}
	for slot: Array in forever_added:
		var what: String = slot[0]
		var by: String = slot[1]
		var key: Variant = slot[2]
		var n := int(forever_added[slot])
		if n <= 0:
			continue
		var holder: Dictionary
		var name := by
		match by:
			"skill":
				holder = out.get_or_add("persons", {}).get_or_add(String(key[0]), {})
				name = "skill:" + String(key[1])
			"caster", "squad":
				holder = out.get_or_add("persons", {}).get_or_add(String(key), {})
			"side":
				var faction: Variant = sides.get(int(key), sides.get(str(key)))
				if not faction is String or String(faction).is_empty():
					continue
				holder = out.get_or_add("factions", {}).get_or_add(String(faction), {})
			"field":
				holder = out.get_or_add("field", {})
			_:
				continue
		var row: Dictionary = holder.get_or_add(what, {})
		row[name] = int(row.get(name, 0)) + n
	return out


# 1体以上出た召喚を数える（uses は1回、spawned は体数）。kind は技の型（Lua はその Lua の技の型、無ければ -1）。
func _count_spawn(sim, caster: int, kind: int, amount: int) -> void:
	var skill: String = sim.summon_skill_key(kind)
	for by: String in BYS:
		var forever: Variant = forever_key(sim, by, caster, skill)
		if forever != null:
			for what: String in ["uses", "spawned"]:
				var slot := [what, by, forever]
				if not forever_added.has(slot) and forever_added.size() >= COUNT_LIMIT:
					warn_once("forever", "ずっと数える召喚の数えが多すぎるため、これより後の数えは覚えません。")
					continue
				forever_added[slot] = int(forever_added.get(slot, 0)) + (1 if what == "uses" else amount)
		var key: Variant = _key(sim, by, caster, skill)
		for what: String in ["uses", "spawned"]:
			var slot := [what, by, key]
			if not counts.has(slot) and counts.size() >= COUNT_LIMIT:
				warn_once("counts", "召喚の数えが多すぎるため、これより後の数えは覚えません。")
				continue
			counts[slot] = int(counts.get(slot, 0)) + (1 if what == "uses" else amount)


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
	var persons: Array[String] = []
	for id: Variant in options.get("persons", []):
		if kinds.size() >= room:
			break
		var person := String(id)
		var number: int = sim.copy_type(person)
		if number < 0:
			warn_once("person:" + person, "呼ぶ人材 %s がこの戦闘の人材の一覧にいないため出しません。" % person)
			continue
		kinds.append(number)
		ids.append(String(sim.copy_squad(person).leader))
		persons.append(person)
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
				leash_to = sim.living_origin_unit(String(follow.get("person", "")))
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
		if i < persons.size():
			_set_copy(sim, out[i], persons[i])
		else:
			_set_level(sim, out[i], ids[i], level)
		if rows.size() < ROW_LIMIT:
			rows.append({"unit": out[i], "source": source, "squad": squad, "type": kind,
				"vanish_with_caster": bool(options.get("vanish_with_caster", true)), "until": until,
				"leash_to": leash_to, "leash_radius": leash_radius, "player": squad_mode == "new_player" and not join,
				"cpu_always": cpu})
		else:
			warn_once("rows", "召喚物が多すぎるため、これより後の召喚物は消える時刻・つなぎを覚えません。")
	# 写しには、その人材の常に効く技の一覧（battle_passives。段階 S6）も付ける。
	for i in mini(out.size(), persons.size()):
		for skill: Variant in sim.copy_squad(persons[i]).get("leader_passives", []):
			if not sim.unit_skills.grant_now(sim, out[i], String(skill)):
				warn_once("copy_passive:" + String(skill), "写しに常に効く技「%s」を付けられません。" % String(skill))
	# grant（段階 S5）：呼んだユニットに技を付ける（範囲 battle）。召喚物に付けられるのは常に効く技だけ。
	for skill: Variant in options.get("grant", []):
		for unit: int in out:
			if not sim.unit_skills.grant_now(sim, unit, String(skill)):
				warn_once("grant:" + String(skill), "召喚物に技「%s」を付けられません（作品に無い技か、攻撃の技。召喚物に付けられるのは常に効く技だけです）。" % String(skill))
	if not out.is_empty():
		_count_spawn(sim, source, kind, out.size())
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


# 途中保存の読み込み・巻き戻しの後：C++ に入らない印（つなぎ・cpu_always・元の人材）を全部入れ直す。
func reapply(sim) -> void:
	sim.apply_unit_origins()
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


# ⑨ の数え（[what, by, 鍵, 数]）と Lua の足し引き（[unit, n, what, skill]）を途中保存の形にする（§9.1）。
func checkpoint_counts() -> Array:
	var out: Array = []
	for slot: Array in counts:
		out.append([slot[0], slot[1], slot[2], counts[slot]])
	return out


# forever のこの戦闘で増えた分（[what, by, 鍵, 数]）を途中保存の形にする。
func checkpoint_forever() -> Array:
	var out: Array = []
	for slot: Array in forever_added:
		out.append([slot[0], slot[1], slot[2], forever_added[slot]])
	return out


static func read_forever(value: Variant) -> Variant:
	if not value is Array or value.size() > COUNT_LIMIT:
		return null
	var out := {}
	for row: Variant in value:
		if not row is Array or row.size() != 4 or not ["uses", "spawned"].has(row[0]) or not BYS.has(row[1]) \
				or not row[3] is int or int(row[3]) < 0:
			return null
		var key: Variant = row[2]
		var ok := false
		match String(row[1]):
			"skill":
				ok = key is Array and key.size() == 2 and key[0] is String and not String(key[0]).is_empty() \
					and key[1] is String and not String(key[1]).is_empty()
			"caster", "squad":
				ok = key is String and not String(key).is_empty()
			"side":
				ok = key is int and int(key) >= 0 and int(key) <= 2
			"field":
				ok = key is int and int(key) == 0
		var slot := [row[0], row[1], key]
		if not ok or out.has(slot):
			return null
		out[slot] = int(row[3])
	return out


# 保存の数えを確かめる。正しければ数えの辞書、誤りなら null。
static func read_counts(value: Variant, unit_count: int, squad_count: int) -> Variant:
	if not value is Array or value.size() > COUNT_LIMIT:
		return null
	var out := {}
	for row: Variant in value:
		if not row is Array or row.size() != 4 or not ["uses", "spawned"].has(row[0]) or not BYS.has(row[1]) \
				or not row[3] is int or int(row[3]) < 0:
			return null
		var key: Variant = row[2]
		var ok := false
		match String(row[1]):
			"skill":
				ok = key is Array and key.size() == 2 and key[0] is int and int(key[0]) >= 0 and int(key[0]) < unit_count \
					and key[1] is String
			"caster":
				ok = key is int and int(key) >= 0 and int(key) < unit_count
			"squad":
				ok = key is int and int(key) >= -1 and int(key) < squad_count
			"side":
				ok = key is int and int(key) >= 0 and int(key) <= 2
			"field":
				ok = key is int and int(key) == 0
		var slot := [row[0], row[1], key]
		if not ok or out.has(slot):
			return null
		out[slot] = int(row[3])
	return out


static func read_limit_adds(value: Variant, unit_count: int) -> Variant:
	if not value is Array or value.size() > ADD_LIMIT:
		return null
	var out: Array = []
	for row: Variant in value:
		if not row is Array or row.size() != 4 or not row[0] is int or int(row[0]) < 0 or int(row[0]) >= unit_count \
				or not row[1] is int or absi(int(row[1])) > 99 or not row[2] is String or not row[3] is String \
				or not ["", "uses", "spawned", "alive"].has(row[2]):
			return null
		out.append(row.duplicate())
	return out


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
			var unit: int = sim.living_origin_unit(String(options.get("place_person", "")))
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


# 写し：元の人材の印（origin）を付け、その人材のレベル・成長の上書きで強さを入れる（§2.3）。
func _set_copy(sim, unit: int, person: String) -> void:
	origins[unit] = person
	if sim.native.has_method("set_unit_origin"):
		sim.native.set_unit_origin(unit, sim.origin_number(person))
	var squad: Dictionary = sim.copy_squad(person)
	var def: Variant = sim._late_source.get("unit_defs", {}).get(String(squad.get("leader", "")))
	if not def is Dictionary or not sim.native.has_method("set_unit_growth"):
		return
	var personal: Variant = squad.get("leader_growth", {})
	sim._set_unit_growth(unit, def, sim.person_level(person), personal if personal is Dictionary else {}, sim._growth_rules_all, {})
	sim._refresh_learned(unit)


# 保存の写しの表 [[unit, 人材ID], ...]（番号順）。
func checkpoint_origins() -> Array:
	var out: Array = []
	var units := origins.keys()
	units.sort()
	for unit: int in units:
		out.append([unit, origins[unit]])
	return out


static func read_origins(value: Variant, unit_count: int) -> Variant:
	if not value is Array or value.size() > ROW_LIMIT:
		return null
	var out := {}
	for row: Variant in value:
		if not row is Array or row.size() != 2 or not row[0] is int or int(row[0]) < 0 or int(row[0]) >= unit_count \
				or not row[1] is String or String(row[1]).is_empty() or out.has(row[0]):
			return null
		out[int(row[0])] = String(row[1])
	return out


func _set_level(sim, unit: int, id: String, level: int) -> void:
	var def: Variant = sim._late_source.get("unit_defs", {}).get(id)
	if not def is Dictionary or not sim.native.has_method("set_unit_growth"):
		return
	var rules: Dictionary = sim._growth_rules_all
	level = mini(level, Growth.level_cap(def, rules))
	if level > 1:
		sim._set_unit_growth(unit, def, level, {}, rules, {})
	sim._refresh_learned(unit)
