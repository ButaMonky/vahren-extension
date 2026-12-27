# 戦略シナリオで使う、制作した戦闘の技。
extends RefCounted

const CastLua := preload("res://scripts/skill_cast_lua.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")

const SUMMON_COUNT_MAX := 12
const SUMMON_ALIVE_MAX := 24
# 召喚の設定（BATTLE-SUMMON-SKILLS §1.1、段階 S2）。欄 summon がある技は GDScript が出す（§1.2）。
const SUMMON_UNIT_LIST_MAX := 8
const SUMMON_SQUADS := ["new", "join", "new_player"]
const SUMMON_PLACES := ["caster", "target", "person"]
const SUMMON_SIDES := ["ally", "enemy", "neutral"]
const SUMMON_SECONDS_MAX := 3600
const SUMMON_FOLLOW_RADIUS_MAX := 12.0
const SUMMON_KEYS := ["squad", "vanish_with_caster", "seconds", "level", "place", "place_person", "follow", "side", "limits",
	"persons", "grant"]
# 呼んだユニットに付ける技（§1.1 の grant、段階 S5）：技IDの配列、範囲は battle。
const SUMMON_GRANT_MAX := 4
# ⑨ 限度数 A（BATTLE-SUMMON-SKILLS §1.4）：技の欄 summon.limits の行。
const SUMMON_LIMIT_ROWS := 8
const SUMMON_LIMIT_WHATS := ["uses", "spawned", "alive"]
const SUMMON_LIMIT_BYS := ["skill", "caster", "squad", "side", "field"]
const SUMMON_LIMIT_STATS := ["level", "hp", "atk", "def", "speed"]
const SUMMON_LIMIT_MAX := 9999
const PULSE_COUNT_MAX := 8
const PULSE_INTERVAL_DEFAULT := 0.50
const PIERCING_HITS_MAX := 32
const PIERCING_HITS_DEFAULT := 3
const RICOCHET_BOUNCES_MAX := 8
const RICOCHET_BOUNCES_DEFAULT := 2
const CHAIN_HOPS_MAX := 8
const CHAIN_HOPS_DEFAULT := 2
const HEAL_AMOUNT_MAX := 10000.0
const MUZZLE_OFFSET_MAX := 128.0
const BEAM_WIDTH_MAX := 8.0
const BEAM_OFFSET_MAX := 4.0
const PARTICLE_PHASES := {"launch": "発射の粒子", "hit": "命中の粒子"}
const GROUND_PARTICLE_PHASES := {"place": "設置の粒子", "hit": "命中の粒子"}
const SUMMON_PARTICLE_PHASES := {"cast": "詠唱の粒子", "appear": "出現の粒子"}
const STRIKE_PARTICLE_PHASES := {"prepare": "構えの粒子", "hit": "命中の粒子"}
const AREA_PARTICLE_PHASES := {"activate": "発動の粒子", "hit": "命中の粒子"}
const PARTICLE_FIELDS := {
	"beam_particles": PARTICLE_PHASES, "projectile_particles": PARTICLE_PHASES,
	"ground_particles": GROUND_PARTICLE_PHASES, "summon_particles": SUMMON_PARTICLE_PHASES,
	"fixed_strike_particles": STRIKE_PARTICLE_PHASES, "area_burst_particles": AREA_PARTICLE_PHASES,
}
const ParticlePresets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const VOLLEY_SHOT_COUNT_MAX := 8
const VOLLEY_FAN_MAX_DEGREES := 140.0
const VOLLEY_LAUNCH_STEP_MAX := 3.0
const VOLLEY_DEFAULT := {"windup": 0.35, "shot_count": 3, "shot_interval": 0.20, "recovery": 0.45}
const VOLLEY_KINDS := ["homing_shot", "piercing_shot", "ricochet_shot", "chain_shot"]
const ON_HIT_EFFECTS := {"": "なし", "poison": "毒", "chill": "冷え"}
const LUNGE_DISTANCE_MAX := 3.0
const SPLASH_RADIUS_MIN := 0.05
const SPLASH_RADIUS_MAX := 8.0
const SPLASH_POWER_MAX := 200.0
# 技の欄 exp_steal（当てるたびに相手の本人から奪う経験値、成長④ #1362）の上限。
const EXP_STEAL_MAX := 10000.0
# 補助の技（ally_buff、#1383 成長⑤）と対象選び target の値。
const BUFF_COOLDOWN_MIN := 0.1
const BUFF_COOLDOWN_MAX := 600.0
const BUFF_DELAY_MAX := 600.0
const BUFF_STACKS_MAX := 16
const BUFF_CAST_WHEN := ["missing", "any"]
const TARGET_COUNT_MAX := 64
const TARGET_KEYS := ["base", "base_person", "base_mark", "shape", "radius", "angle", "length", "width", "area",
	"side", "roles", "include_self", "persons", "unit_types", "in_area", "with_status", "without_status",
	"skip_affected", "hp_below", "pick", "count", "pick_lua"]
const TARGET_BASES := ["self", "person", "mark"]
# 基準 target（狙っている相手）は今の攻撃の相手探しそのもの（#1792 で「base: target ＝ 今の相手探し」と読み替えた）。書けない。
const TARGET_BASES_RESERVED := ["target"]
# #1792：対象の指定 target を書ける技の種類。範囲（area_burst）は当てる相手、回復（ally_heal）は回復する相手を選ぶ。
const TARGET_SKILL_KINDS := ["ally_buff", "ally_heal", "area_burst"]
const TARGET_SHAPES := ["circle", "fan", "line", "area", "all"]
const TARGET_SIDES := ["ally", "enemy", "both"]
const TARGET_ROLES := ["leader", "troop", "building"]
const TARGET_PICKS := ["all", "nearest", "hp_low", "hurt", "random", "lua"]
const ON_HIT_KINDS := ["fixed_strike", "homing_shot", "piercing_shot", "instant_beam", "ricochet_shot", "chain_shot", "area_burst", "ground_field"]


# 槍の届く固定点と発動時刻の初期値。
static func spear(name: String) -> Dictionary:
	return {"name": name, "kind": "fixed_strike", "reach": 3.0, "radius": 0.45,
		"duration": 0.8, "hit_start": 0.25, "hit_end": 0.40}


# 追尾弾の射程、速さ、総飛距離の初期値。
static func homing_shot(name: String) -> Dictionary:
	return {"name": name, "kind": "homing_shot", "reach": 7.0, "speed": 8.0, "distance": 13.0}


# 発射時の向きに直進し、複数の敵に命中する技の初期値。
static func piercing_shot(name: String) -> Dictionary:
	return {"name": name, "kind": "piercing_shot", "reach": 7.0, "speed": 12.0, "distance": 12.0,
		"max_hits": PIERCING_HITS_DEFAULT}


# 発動の刻みに全区間へ当たる光線の初期値。
static func instant_beam(name: String) -> Dictionary:
	return {"name": name, "kind": "instant_beam", "reach": 7.0, "width": 0.8,
		"projectile_muzzle": {"forward": 0.0, "side": 0.0}}


# 地図の端で向きを反転する弾の初期値。
static func ricochet_shot(name: String) -> Dictionary:
	return {"name": name, "kind": "ricochet_shot", "reach": 7.0, "speed": 12.0, "distance": 18.0,
		"max_bounces": RICOCHET_BOUNCES_DEFAULT}


# 命中した相手の位置から近くの敵へ飛ぶ弾の初期値。
static func chain_shot(name: String) -> Dictionary:
	return {"name": name, "kind": "chain_shot", "reach": 7.0, "speed": 8.0, "distance": 13.0,
		"hop_range": 4.0, "max_hops": CHAIN_HOPS_DEFAULT}


# 対象のいた位置で円が広がる技の初期値。
static func area_burst(name: String) -> Dictionary:
	return {"name": name, "kind": "area_burst", "reach": 6.0, "radius": 2.0, "windup": 0.5}


# 敵の足元に残り、間隔を空けて当たる設置技の初期値。
static func ground_field(name: String) -> Dictionary:
	return {"name": name, "kind": "ground_field", "reach": 7.0, "radius": 2.0,
		"duration": 3.0, "interval": 1.0}


# 傷を負っている味方を一人回復する技の初期値。
static func ally_heal(name: String) -> Dictionary:
	return {"name": name, "kind": "ally_heal", "reach": 6.0, "amount": 25.0}


# 味方に状態をかける補助の技の初期値（#1383 成長⑤）。かける状態はエディターで選ぶ。
static func ally_buff(name: String) -> Dictionary:
	return {"name": name, "kind": "ally_buff", "reach": 6.0, "cooldown": 10.0, "target": {"shape": "circle"}}


# 自分のそばに一時部隊を呼ぶ技の初期値。
static func summon_wave(name: String, unit_id: String) -> Dictionary:
	return {"name": name, "kind": "summon_wave", "unit": unit_id, "count": 1,
		"alive_cap": 3, "reach": 6.0, "windup": 0.5}


# 台本に保存した兵種IDは、ゲームが読む一覧と同じもので確認する。召喚の設定がある技の配列（§1.1 ①）は全部を確かめる。
static func summon_unit_exists(unit_id: Variant, unit_defs: Dictionary) -> bool:
	if unit_id is Array:
		return not unit_id.is_empty() and unit_id.all(func(id: Variant) -> bool: return id is String and summon_unit_exists(id, unit_defs))
	if not unit_id is String:
		return false
	var def: Variant = unit_defs.get(unit_id)
	return not unit_id.is_empty() and def is Dictionary and def.get("name") is String \
		and not String(def.name).strip_edges().is_empty()


# 召喚の技が呼ぶ兵種ID（並べた順）。1つなら1件の配列。形が違えば空。
# 呼ぶ人材（写し。§2.1、段階 S3）：summon.persons の人材IDか 1〜8 件の配列。無い・形が違えば []。
static func summon_person_ids(skill: Dictionary) -> Array:
	var summon: Variant = skill.get("summon")
	if not summon is Dictionary or not summon.has("persons"):
		return []
	var value: Variant = summon.persons
	if value is String:
		return [] if value.strip_edges().is_empty() else [value]
	if not value is Array or value.is_empty() or value.size() > SUMMON_UNIT_LIST_MAX:
		return []
	for id: Variant in value:
		if not id is String or id.strip_edges().is_empty():
			return []
	return value.duplicate()


# 召喚の数：人材を呼ぶ技は並べた人数（count は書かないか、人数と同じ）、それ以外は count。
static func summon_count_of(skill: Dictionary) -> Variant:
	var persons := summon_person_ids(skill)
	if persons.is_empty():
		return skill.get("count")
	return skill.get("count", persons.size())


static func summon_unit_ids(skill: Dictionary) -> Array:
	var value: Variant = skill.get("unit")
	if value is String:
		return [] if value.strip_edges().is_empty() else [value]
	if not value is Array or value.is_empty() or value.size() > SUMMON_UNIT_LIST_MAX:
		return []
	for id: Variant in value:
		if not id is String or id.strip_edges().is_empty():
			return []
	return value.duplicate()


# 欄 summon（§1.1・§1.3・§1.4・§2.1）の誤り。正しければ空。limits の forever は S6b（#1779）から受け付ける。
static func summon_problem(skill: Dictionary) -> String:
	if not skill.has("summon"):
		return "" if skill.get("unit") is String else "兵種の配列は召喚の設定（summon）がある技だけで使えます"
	var value: Variant = skill.summon
	if not value is Dictionary:
		return "召喚の設定は表で書いてください"
	if value.has("persons"):
		var persons := summon_person_ids(skill)
		if persons.is_empty():
			return "呼ぶ人材は人材IDか、1〜%d 件の人材IDの配列です" % SUMMON_UNIT_LIST_MAX
		if skill.has("unit") or value.has("level"):
			return "人材を呼ぶ技には unit・level を書きません（強さは人材のもの）"
		if skill.has("count") and not (_whole_within(skill.count, 1, SUMMON_COUNT_MAX) and int(skill.count) == persons.size()):
			return "人材を呼ぶ技の count は書かないか、並べた人数（%d）と同じにします" % persons.size()
	elif summon_unit_ids(skill).is_empty():
		return "呼ぶ兵種は兵種IDか、1〜%d 件の兵種IDの配列です" % SUMMON_UNIT_LIST_MAX
	for key: Variant in value:
		if not SUMMON_KEYS.has(key):
			return "召喚の設定に知らない欄 %s があります" % str(key)
	var side := String(value.get("side", "ally")) if value.get("side", "ally") is String else ""
	if not SUMMON_SIDES.has(side):
		return "side は ally・enemy・neutral のどれかです"
	var squad := String(value.get("squad", "new")) if value.get("squad", "new") is String else ""
	if not SUMMON_SQUADS.has(squad):
		return "squad は new・join・new_player のどれかです"
	if squad != "new" and side != "ally":
		return "join・new_player は side が ally のときだけ使えます"
	if value.has("vanish_with_caster") and not value.vanish_with_caster is bool:
		return "vanish_with_caster は true か false です"
	if value.has("seconds") and not _whole_within(value.seconds, 0, SUMMON_SECONDS_MAX):
		return "seconds は 0〜%d の整数です" % SUMMON_SECONDS_MAX
	if value.has("level"):
		var level: Variant = value.level
		if not level is Dictionary or level.size() != 1 \
				or not (_whole_within(level.get("percent"), 1, 1000) or _whole_within(level.get("fixed"), 1, 99)):
			return "level は {\"percent\": 1〜1000} か {\"fixed\": 1〜99} です"
	var place := String(value.get("place", "caster")) if value.get("place", "caster") is String else ""
	if not SUMMON_PLACES.has(place):
		return "place は caster・target・person のどれかです"
	if value.has("place_person") != (place == "person") \
			or (value.has("place_person") and (not value.place_person is String or value.place_person.is_empty())):
		return "place_person（人材ID）は place が person のときだけ書きます"
	if value.has("follow"):
		var follow: Variant = value.follow
		if not follow is Dictionary or not ["caster", "person"].has(follow.get("to")) \
				or not _within(follow.get("radius"), 1.0, SUMMON_FOLLOW_RADIUS_MAX):
			return "follow は {\"to\": \"caster\" か \"person\", \"radius\": 1〜12} です"
		for key: Variant in follow:
			if not ["to", "radius", "person"].has(key):
				return "follow に知らない欄 %s があります" % str(key)
		if follow.has("person") != (follow.to == "person") \
				or (follow.has("person") and (not follow.person is String or follow.person.is_empty())):
			return "follow.person（人材ID）は to が person のときだけ書きます"
	if value.has("grant"):
		var problem := summon_grant_problem(value.grant)
		if not problem.is_empty():
			return problem
	if value.has("limits"):
		var limits: Variant = value.limits
		if not limits is Array or limits.size() > SUMMON_LIMIT_ROWS:
			return "limits（限度数）は %d 行までの配列です" % SUMMON_LIMIT_ROWS
		for row: Variant in limits:
			var problem := summon_limit_row_problem(row)
			if not problem.is_empty():
				return problem
	return ""


# grant（呼んだユニットに付ける技IDの配列）の誤り。正しければ空。技が作品にあるかは戦闘の係が見る（無ければ警告して飛ばす）。
static func summon_grant_problem(value: Variant) -> String:
	if not value is Array or value.size() > SUMMON_GRANT_MAX:
		return "grant は技IDの配列（%d 件まで）です" % SUMMON_GRANT_MAX
	var seen := {}
	for id: Variant in value:
		if not id is String or String(id).is_empty() or String(id).to_utf8_buffer().size() > 128 or seen.has(id):
			return "grant は重ならない技IDの配列です"
		seen[id] = true
	return ""


# ⑨ A の1行の誤り。正しければ空。
static func summon_limit_row_problem(row: Variant) -> String:
	if not row is Dictionary:
		return "限度数の行は {\"what\", \"by\", \"max\"} の表です"
	for key: Variant in row:
		if not ["what", "by", "span", "max"].has(key):
			return "限度数の行に知らない欄 %s があります" % str(key)
	if not SUMMON_LIMIT_WHATS.has(row.get("what")):
		return "限度数の what は uses・spawned・alive のどれかです"
	if not SUMMON_LIMIT_BYS.has(row.get("by")):
		return "限度数の by は skill・caster・squad・side・field のどれかです"
	var span: Variant = row.get("span", "battle")
	if span == "forever" and row.what == "alive":
		return "alive は forever と組めません"
	if span != "battle" and span != "forever":
		return "限度数の span は battle か forever です"
	var limit: Variant = row.get("max")
	if limit is Dictionary:
		for key: Variant in limit:
			if not ["stat", "percent", "add"].has(key):
				return "限度数の max に知らない欄 %s があります" % str(key)
		if not SUMMON_LIMIT_STATS.has(limit.get("stat")) or not _whole_within(limit.get("percent", 100), 1, 1000) \
				or not _whole_within(limit.get("add", 0), -99, 99):
			return "限度数の max は {\"stat\": level・hp・atk・def・speed, \"percent\": 1〜1000, \"add\": -99〜99} です"
	elif not _whole_within(limit, 0, SUMMON_LIMIT_MAX):
		return "限度数の max は 0〜%d の整数か、能力から決める表です" % SUMMON_LIMIT_MAX
	return ""


# 欄 summon を、既定（★）を埋めた形にする（戦闘の係が読む）。
static func summon_options(skill: Dictionary) -> Dictionary:
	var value: Dictionary = skill.get("summon", {})
	var persons := summon_person_ids(skill)
	var options := {"units": summon_unit_ids(skill), "count": int(summon_count_of(skill)) if persons.size() > 0 else int(skill.get("count", 1)),
		"squad": String(value.get("squad", "new")), "vanish_with_caster": bool(value.get("vanish_with_caster", true)),
		"seconds": int(value.get("seconds", 0)), "level": (value.get("level", {"percent": 20}) as Dictionary).duplicate(),
		"place": String(value.get("place", "caster")), "place_person": String(value.get("place_person", "")),
		"side": String(value.get("side", "ally")),
		"alive_cap": int(skill.get("alive_cap", summon_count_of(skill) if persons.size() > 0 else skill.get("count", 1)))}
	if not persons.is_empty():
		# 人材は1人ずつ並べた順に出す（count は使わない）。
		options.persons = persons
		options.count = 1
	if value.has("follow"):
		options.follow = (value.follow as Dictionary).duplicate()
	if value.has("grant"):
		options.grant = (value.grant as Array).duplicate()
	# ⑨ A：今の alive_cap は先頭の行「この技で同時に居られる数」として読み替える（§1.4）。
	var limits: Array = [{"what": "alive", "by": "skill", "max": options.alive_cap}]
	for row: Dictionary in value.get("limits", []):
		var copy := {"what": String(row.what), "by": String(row.by)}
		if row.get("span") == "forever":
			copy["span"] = "forever"
		copy["max"] = (row.max as Dictionary).duplicate() if row.max is Dictionary else int(row.max)
		limits.append(copy)
	options.limits = limits
	return options


# 古い戦闘機能でも、対応している技は引き続き使う。
static func native_method(kind: String, pulse_count := 1, arc := false, drop := false, orbit := false, rehit := false) -> StringName:
	match kind:
		"homing_shot":
			return &"get_homing_shots"
		"piercing_shot":
			return &"supports_piercing_rehit" if rehit else &"get_piercing_shots"
		"instant_beam":
			return &"get_instant_beams"
		"ricochet_shot":
			return &"get_ricochet_shots"
		"chain_shot":
			return &"get_chain_shots"
		"area_burst":
			if drop:
				return &"supports_arc_drop"
			if arc:
				return &"get_arc_shots"
			return &"set_area_burst_repeat" if pulse_count > 1 else &"get_area_bursts"
		"ground_field":
			return &"supports_orbiting_field" if orbit else &"get_ground_fields"
		"summon_wave":
			return &"get_summon_sources"
		"ally_heal":
			return &"get_heal_events"
		"ally_buff":
			return &"set_unit_type_ally_buff"
		"classic":
			# 弾が動く段階（#1493）で戦闘ライブラリに足す。無い間は普通の兵として出す。
			return &"supports_classic_skill"
	return &""


# 回復・召喚など、敵への命中がない技には状態を付けない。
static func accepts_on_hit(kind: String) -> bool:
	return kind in ON_HIT_KINDS


# 味方への当たり方（friendly_fire：0=当たらない 1=味方の建物だけ 2=味方の兵と建物）を持てる技。
# 狙った相手に直接当たる技（近接・鎖・跳ね返り）は対象外。
const FRIENDLY_FIRE_KINDS := ["homing_shot", "piercing_shot", "instant_beam", "area_burst", "ground_field"]


static func supports_friendly_fire(kind: String) -> bool:
	return kind in FRIENDLY_FIRE_KINDS


# 戦闘が元の攻撃の実命中を識別できる技だけでLuaを使う。
# 補助の技は「かけたときの Lua」として、かかった1人ずつに同じ形で動かす。
static func supports_hit_lua(kind: String) -> bool:
	return accepts_on_hit(kind) or kind == "ally_buff"


# 連射の時刻は弾を飛ばす四つの技で共有する。
static func supports_volley(kind: String) -> bool:
	return kind in VOLLEY_KINDS


# 一回の命中に使える、続く時間を持つ効果だけを名前の順に返す。
static func on_hit_effect_ids(effect_defs: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for id: Variant in effect_defs:
		if id is String and not id.is_empty() and _timed_effect(effect_defs[id]):
			ids.append(id)
	ids.sort()
	return ids


# 継続して地面からかかる0秒の効果は、一回の攻撃には使わない。
static func _timed_effect(definition: Variant) -> bool:
	if not definition is Dictionary:
		return false
	var duration: Variant = definition.get("duration_sec")
	return _within(duration, 0.0, INF) and is_finite(float(duration)) and float(duration) > 0.0


# 保存と出撃前の両方で、読み込んだ技の項目を確かめる。
static func valid(value: Variant, effect_defs: Variant = null) -> bool:
	if not value is Dictionary or not value.get("name") is String or value.name.strip_edges().is_empty():
		return false
	# 原作式の技（#1492）は射程などを部品の側に原作の単位で持つ。形は Classic が確かめる。
	if value.get("kind") == Classic.KIND:
		return _valid_classic(value)
	# 常に効く技（#1539）：攻撃の形を持たず、合図 hooks だけを持つ。
	if value.get("kind") == "passive":
		return _valid_passive(value, effect_defs)
	# 常にかかる状態 statuses（#1539 段階 H3）は常に効く技だけ。
	if value.has("statuses"):
		return false
	# 合図（#1539）：どの種類の技にも書ける。
	if value.has("hooks") and not Hooks.valid_entries(value.hooks, true, HitLua.SOURCE_LIMIT):
		return false
	if not _within(value.get("reach"), 0.0, 20.0) or float(value.reach) == 0.0:
		return false
	# 対象選び target は補助の技と、範囲の技・回復の技（#1792）だけで有効。補助の技は _valid_ally_buff が確かめる。
	if value.has("target") and value.get("kind") != "ally_buff" and (not value.get("kind") in TARGET_SKILL_KINDS
			or not target_problem(value.target, value, effect_defs).is_empty()):
		return false
	if value.get("kind") == "ally_buff" and not _valid_ally_buff(value, effect_defs):
		return false
	if value.has("arc_height") and (value.get("kind") != "area_burst"
			or not _within(value.arc_height, 1.0, 64.0) or not _whole_within(value.get("pulse_count", 1), 1, 1)):
		return false
	if value.has("arc_drop") and (not value.arc_drop is bool or not value.has("arc_height")):
		return false
	if value.has("friendly_fire") and (not supports_friendly_fire(String(value.get("kind", ""))) \
			or not _whole_within(value.friendly_fire, 0, 2)):
		return false
	if (value.has("orbit_radius") or value.has("orbit_period")) and (value.get("kind") != "ground_field" \
			or not _within(value.get("orbit_radius"), 0.5, 12.0) or not _within(value.get("orbit_period"), 0.2, 10.0)):
		return false
	if value.has("rehit_distance") and (value.get("kind") != "piercing_shot" \
			or not _within(value.rehit_distance, 0.05, 20.0)):
		return false
	var condition: Variant = value.get("cast_lua", "")
	if not condition is String or (value.has("cast_lua")
			and (condition.strip_edges().is_empty() or condition.to_utf8_buffer().size() > CastLua.SOURCE_LIMIT)):
		return false
	var lua: Variant = value.get("on_hit_lua", "")
	if not lua is String or (value.has("on_hit_lua") and (not supports_hit_lua(String(value.get("kind", "")))
			or lua.strip_edges().is_empty() or lua.to_utf8_buffer().size() > HitLua.SOURCE_LIMIT)):
		return false
	# 印の Lua（#1468 段階B）：時限の印の時刻が来たときに動く本文。命中時の Lua と同じ技・同じ検査。
	var timer_lua: Variant = value.get("timer_lua", "")
	if not timer_lua is String or (value.has("timer_lua") and (not supports_hit_lua(String(value.get("kind", "")))
			or timer_lua.strip_edges().is_empty() or timer_lua.to_utf8_buffer().size() > HitLua.SOURCE_LIMIT)):
		return false
	# 戻る直前の Lua（#1468 段階C）：この技の Lua の保存へ実際に戻る刻みに、戻る前の戦場で動く本文。同じ技・同じ検査。
	var rewind_lua: Variant = value.get("rewind_lua", "")
	if not rewind_lua is String or (value.has("rewind_lua") and (not supports_hit_lua(String(value.get("kind", "")))
			or rewind_lua.strip_edges().is_empty() or rewind_lua.to_utf8_buffer().size() > HitLua.SOURCE_LIMIT)):
		return false
	if value.has("exp_steal") and (not accepts_on_hit(String(value.get("kind", "")))
			or not _within(value.exp_steal, 0.0, EXP_STEAL_MAX) or float(value.exp_steal) <= 0.0):
		return false
	var status: Variant = value.get("on_hit_effect", "")
	if not status is String:
		return false
	if not status.is_empty():
		if not accepts_on_hit(String(value.get("kind", ""))):
			return false
		# 以前の毒と冷えは、共通定義を変更した作品でも技そのものを失わない。
		if not ON_HIT_EFFECTS.has(status) and (not effect_defs is Dictionary or not _timed_effect(effect_defs.get(status))):
			return false
	if value.has("projectile_volley") and (not supports_volley(String(value.get("kind", ""))) or
			not _valid_volley(value.projectile_volley, value.kind)):
		return false
	if value.get("kind") != "instant_beam" and value.has("projectile_muzzle") and (not supports_volley(String(value.get("kind", ""))) or
			not _valid_muzzle(value.projectile_muzzle)):
		return false
	if value.has("beam_particles") and (value.get("kind") != "instant_beam" or not _valid_particles(value.beam_particles)):
		return false
	if value.has("projectile_particles") and (not supports_volley(String(value.get("kind", "")))
			or not _valid_particles(value.projectile_particles)):
		return false
	if value.has("ground_particles") and (value.get("kind") != "ground_field"
			or not _valid_particles(value.ground_particles, GROUND_PARTICLE_PHASES)):
		return false
	if value.has("summon_particles") and (value.get("kind") != "summon_wave"
			or not _valid_particles(value.summon_particles, SUMMON_PARTICLE_PHASES)):
		return false
	if value.has("lunge") and (value.get("kind") != "fixed_strike" or not _valid_lunge(value)):
		return false
	if value.has("impact_splash") and (value.get("kind") != "homing_shot" or not _valid_impact_splash(value.impact_splash)):
		return false
	if value.has("impact_followup") and not _valid_impact_followup(value, "impact_followup"):
		return false
	if value.has("range_end_followup") and not _valid_impact_followup(value, "range_end_followup"):
		return false
	if value.has("flight_followup") and not _valid_impact_followup(value, "flight_followup"):
		return false
	if value.has("field_expiry_followup") and not _valid_field_expiry(value):
		return false
	if value.has("continue_homing_chain") and (value.get("kind") != "homing_shot"
			or not value.continue_homing_chain is bool):
		return false
	if value.has("mixed_followup") and not _valid_mixed_followup(value):
		return false
	for key: String in CHILD_LINKS:
		if value.has(key) and not _valid_child_followup(value, key):
			return false
	if value.has("fixed_strike_particles") and (value.get("kind") != "fixed_strike"
			or not _valid_particles(value.fixed_strike_particles, STRIKE_PARTICLE_PHASES)):
		return false
	if value.has("area_burst_particles") and (value.get("kind") != "area_burst"
			or not _valid_particles(value.area_burst_particles, AREA_PARTICLE_PHASES)):
		return false
	match value.get("kind"):
		"homing_shot":
			return _valid_projectile(value)
		"piercing_shot":
			return _valid_projectile(value) and _whole_within(value.get("max_hits", PIERCING_HITS_DEFAULT),
				1, PIERCING_HITS_MAX)
		"instant_beam":
			var muzzle: Variant = value.get("projectile_muzzle")
			return _within(value.reach, 0.05, 20.0) and _within(value.get("width"), 0.05, BEAM_WIDTH_MAX) \
				and muzzle is Dictionary and _within(muzzle.get("forward"), -BEAM_OFFSET_MAX, BEAM_OFFSET_MAX) \
				and _within(muzzle.get("side"), -BEAM_OFFSET_MAX, BEAM_OFFSET_MAX)
		"ricochet_shot":
			return _valid_projectile(value) and _whole_within(value.get("max_bounces", RICOCHET_BOUNCES_DEFAULT),
				0, RICOCHET_BOUNCES_MAX)
		"chain_shot":
			return _valid_projectile(value) and _within(value.get("hop_range"), 0.05,
				minf(20.0, float(value.distance))) and _whole_within(value.get("max_hops", CHAIN_HOPS_DEFAULT),
				0, CHAIN_HOPS_MAX)
		"area_burst":
			return _within(value.get("radius"), 0.05, 8.0) and _within(value.get("windup"), 0.01, 10.0) \
				and _whole_within(value.get("pulse_count", 1), 1, PULSE_COUNT_MAX) \
				and _within(value.get("pulse_interval", PULSE_INTERVAL_DEFAULT), 0.10, 3.00)
		"ground_field":
			return _within(value.get("radius"), 0.25, 8.0) and _within(value.get("duration"), 0.1, 20.0) \
				and _within(value.get("interval"), 0.1, minf(5.0, float(value.duration)))
		"ally_heal":
			return _within(value.get("amount"), 1.0, HEAL_AMOUNT_MAX)
		"ally_buff":
			return true
		"summon_wave":
			var count: Variant = summon_count_of(value)
			return summon_problem(value).is_empty() \
				and (not summon_unit_ids(value).is_empty() or not summon_person_ids(value).is_empty()) \
				and _whole_within(count, 1, SUMMON_COUNT_MAX) \
				and _whole_within(value.get("alive_cap", count if not summon_person_ids(value).is_empty() else null), int(count), SUMMON_ALIVE_MAX) \
				and _within(value.get("windup"), 0.01, 10.0)
		"fixed_strike":
			return _within(value.get("radius"), 0.0, 8.0) and float(value.radius) > 0.0 \
				and _within(value.get("duration"), 0.0, 10.0) \
				and _within(value.get("hit_start"), 0.0, float(value.duration)) \
				and _within(value.get("hit_end"), float(value.hit_start), float(value.duration)) \
				and value.hit_start < value.hit_end
	return false


# 原作式の技：今は発動条件の Lua だけを共通の欄として受ける。命中時の Lua などは弾が動く段階（#1493）で開く。
const CLASSIC_KEYS := ["name", "kind", "help", "entry", "parts", "cast_lua", "sortkey"]


static func _valid_classic(value: Dictionary) -> bool:
	for key: Variant in value:
		if not key in CLASSIC_KEYS:
			return false
	if value.has("help") and not value.help is String:
		return false
	# 伝達・並べ替えに使う技本体の数値（#2323）。未知欄と不正な数値は従来どおり拒否する。
	if value.has("sortkey"):
		var sortkey: Variant = value["sortkey"]
		if not (sortkey is int or sortkey is float) or not is_finite(float(sortkey)):
			return false
	var condition: Variant = value.get("cast_lua", "")
	if not condition is String or (value.has("cast_lua")
			and (condition.strip_edges().is_empty() or condition.to_utf8_buffer().size() > CastLua.SOURCE_LIMIT)):
		return false
	return Classic.shape_problem(value).is_empty()


# 常に効く技 passive（#1539 段階 H1・H3）：name・kind・hooks・statuses だけ。攻撃・補助の欄・on_hit_lua・timer_lua・rewind_lua は誤り
#   （動く時が無いため）。hooks か statuses の少なくとも一方が要る（statuses だけの passive は H3 から正しい）。
const PASSIVE_KEYS := ["name", "kind", "hooks", "statuses", "description"]
const PASSIVE_STATUS_LIMIT := 8
const PASSIVE_STACKS_MAX := 16


# 人材の常に効く技の一覧 battle_passives（BATTLE-SUMMON-SKILLS §5.3、段階 S6）：常に効く技IDの配列、重なりなし、PERSON_PASSIVE_LIMIT 件まで。
#   誤りを1つ返す。空なら正しい。skills は作品の battle_skills。
const PERSON_PASSIVE_LIMIT := 8


static func person_passives_problem(value: Variant, skills: Variant) -> String:
	if not value is Array or (value as Array).size() > PERSON_PASSIVE_LIMIT:
		return "常に効く技は %d 件までの技IDの配列で書いてください" % PERSON_PASSIVE_LIMIT
	var seen := {}
	for id: Variant in value:
		if not id is String or seen.has(id):
			return "常に効く技の技IDが空か重なっています"
		seen[id] = true
		var skill: Variant = skills.get(id) if skills is Dictionary else null
		if not skill is Dictionary or skill.get("kind") != "passive":
			return "常に効く技「%s」が作品の常に効く技にありません" % str(id)
	return ""


# 読み込み用：battle_passives から、作品にある常に効く技だけを重ならずに残す（上限まで）。捨てた ID は dropped に足す。
static func clean_person_passives(value: Variant, skills: Variant, dropped: Array = []) -> Array:
	var out: Array = []
	if not value is Array:
		return out
	for id: Variant in value:
		var skill: Variant = skills.get(id) if skills is Dictionary and id is String else null
		if skill is Dictionary and skill.get("kind") == "passive" and not out.has(id) and out.size() < PERSON_PASSIVE_LIMIT:
			out.append(id)
		else:
			dropped.append(str(id))
	return out


# 人材のほかの攻撃の技 battle_extra_skills（#1112）：1つ目の技 battle_skill の後に使う順で並べた技IDの配列。
#   原作と同じく、戦闘では 1つ目 → この順に見て、届いて使える最初の技を使う。重なり・1つ目と同じ技・常に効く技・
#   回復と補助の技（別の決まりで選ぶため）は入れない。PERSON_EXTRA_LIMIT 件まで。
#   原作式の技と新方式の技は混ぜて使えない（1つ目と同じ方式の技だけを戦闘で使う。違う方式の技は戦闘で飛ばして警告）。
const PERSON_EXTRA_LIMIT := 7
const EXTRA_SKIP_KINDS := ["passive", "ally_heal", "ally_buff"]


# 作者の検査：誤りを1つ返す。空なら正しい。main は人材の battle_skill（無ければ ""）。
static func person_extra_skills_problem(value: Variant, skills: Variant, main := "") -> String:
	if not value is Array or (value as Array).size() > PERSON_EXTRA_LIMIT:
		return "ほかの攻撃の技は %d 件までの技IDの配列で書いてください" % PERSON_EXTRA_LIMIT
	var seen := {}
	for id: Variant in value:
		if not id is String or String(id).is_empty() or seen.has(id) or id == main:
			return "ほかの攻撃の技の技IDが空か、重なっているか、1つ目の技と同じです"
		seen[id] = true
		var skill: Variant = skills.get(id) if skills is Dictionary else null
		if not skill is Dictionary:
			return "ほかの攻撃の技「%s」が作品の技にありません" % str(id)
		if String(skill.get("kind", "")) in EXTRA_SKIP_KINDS:
			return "「%s」は常に効く技・回復・補助の技なので、ほかの攻撃の技には入れられません" % str(id)
	return ""


# 読み込み用：battle_extra_skills から入れられる技だけを、重ならず上限まで残す。捨てた ID は dropped に足す。
static func clean_person_extra_skills(value: Variant, skills: Variant, main := "", dropped: Array = []) -> Array:
	var out: Array = []
	if not value is Array:
		return out
	for id: Variant in value:
		var skill: Variant = skills.get(id) if skills is Dictionary and id is String else null
		if skill is Dictionary and not String(skill.get("kind", "")) in EXTRA_SKIP_KINDS and id != main \
				and not out.has(id) and out.size() < PERSON_EXTRA_LIMIT:
			out.append(id)
		else:
			dropped.append(str(id))
	return out


# 1人分の「ほかの技」を足す・外す（章の Lua・技エディターから）。足したら / 外したら true。
static func person_learn_skill(person: Dictionary, id: String, skills: Variant) -> bool:
	var list: Array = clean_person_extra_skills(person.get("battle_extra_skills", []), skills, String(person.get("battle_skill", "")))
	if list.has(id) or id == String(person.get("battle_skill", "")) or list.size() >= PERSON_EXTRA_LIMIT:
		return false
	var skill: Variant = skills.get(id) if skills is Dictionary else null
	if not skill is Dictionary or String(skill.get("kind", "")) in EXTRA_SKIP_KINDS:
		return false
	list.append(id)
	person["battle_extra_skills"] = list
	return true


static func person_forget_skill(person: Dictionary, id: String) -> bool:
	var list: Variant = person.get("battle_extra_skills")
	if not list is Array or not (list as Array).has(id):
		return false
	var rest: Array = (list as Array).duplicate()
	rest.erase(id)
	if rest.is_empty():
		person.erase("battle_extra_skills")
	else:
		person["battle_extra_skills"] = rest
	return true


static func _valid_passive(value: Dictionary, effect_defs: Variant = null) -> bool:
	for key: Variant in value:
		if not key is String or not PASSIVE_KEYS.has(key):
			return false
	if not value.has("hooks") and not value.has("statuses"):
		return false
	# statuses があれば hooks は空でもよい。無ければ1件以上要る。
	if value.has("hooks") and not Hooks.valid_entries(value.hooks, value.has("statuses"), HitLua.SOURCE_LIMIT):
		return false
	return not value.has("statuses") or passive_statuses_problem(value.statuses, effect_defs).is_empty()


# 常に効く技の statuses（#1539 段階 H3）：[{"id": 状態ID, "stacks": 1〜16}]（1〜8件）。状態は続く時間を持つ作品の状態
#   （on_hit_effect_ids と同じ条件）。同じ状態を2回書くのは誤り。誤りを1つ返す。空なら正しい。
static func passive_statuses_problem(rows: Variant, effect_defs: Variant) -> String:
	if not rows is Array or (rows as Array).is_empty() or (rows as Array).size() > PASSIVE_STATUS_LIMIT:
		return "常にかかる状態は1〜%d件の配列で書いてください。" % PASSIVE_STATUS_LIMIT
	var seen := {}
	for row: Variant in rows:
		if not row is Dictionary:
			return "常にかかる状態の1件は {\"id\": 状態ID, \"stacks\": 重ね数} で書いてください。"
		for key: Variant in row:
			if not key in ["id", "stacks"]:
				return "常にかかる状態に知らない欄 %s があります。" % str(key)
		var id: Variant = row.get("id")
		if not id is String or not buff_status_known(id, effect_defs):
			return "常にかかる状態「%s」は、続く時間を持つ作品の状態にしてください。" % str(id)
		if seen.has(id):
			return "常にかかる状態「%s」が2回あります。" % id
		seen[id] = true
		if row.has("stacks") and not _whole_within(row.stacks, 1, PASSIVE_STACKS_MAX):
			return "常にかかる状態の重ね数は1〜%dです。" % PASSIVE_STACKS_MAX
	return ""


# 補助の技（ally_buff）だけの欄。攻撃用の状態・誤射・経験値の奪取は持てない。
static func _valid_ally_buff(value: Dictionary, effect_defs: Variant) -> bool:
	if value.has("on_hit_effect") or value.has("friendly_fire") or value.has("exp_steal"):
		return false
	if not _within(value.get("cooldown"), BUFF_COOLDOWN_MIN, BUFF_COOLDOWN_MAX):
		return false
	if value.has("first_delay") and not _within(value.first_delay, 0.0, BUFF_DELAY_MAX):
		return false
	if value.has("stacks") and not _whole_within(value.stacks, 1, BUFF_STACKS_MAX):
		return false
	if value.has("cast_when") and not value.cast_when in BUFF_CAST_WHEN:
		return false
	var status: Variant = value.get("status", "")
	if not status is String or (not status.is_empty() and not buff_status_known(status, effect_defs)):
		return false
	if status.is_empty() and not value.has("on_hit_lua"):
		return false
	return not value.has("target") or target_problem(value.target, value, effect_defs).is_empty()


# 補助の技がかける・絞り込みに使う状態は、続く時間を持つ作品の状態だけ。
static func buff_status_known(status: String, effect_defs: Variant) -> bool:
	return not status.is_empty() and effect_defs is Dictionary and _timed_effect(effect_defs.get(status))


# 技の種類ごとの target の既定（#1792）。範囲の技は「着弾した地点の周りの敵（建物も）」＝今までの範囲の当たりと同じ意味。
#   補助・回復の技（と Lua の select_units）は「自分の周りの味方」。書いた欄はこの既定より優先する。
static func target_defaults(kind: String) -> Dictionary:
	if kind == "area_burst":
		return {"base": "impact", "side": "enemy", "roles": ["leader", "troop", "building"]}
	return {"base": "self", "side": "ally"}


# 戦闘へ渡す target：既定を埋めた写し（範囲の技・回復の技、#1792）。
static func filled_target(skill: Dictionary) -> Dictionary:
	var made := target_defaults(String(skill.get("kind", "")))
	var target: Variant = skill.get("target", {})
	if target is Dictionary:
		made.merge((target as Dictionary).duplicate(true), true)
	return made


# 対象選びのブロック（§1.2）の誤りを1つ返す。空なら正しい。エディターの表示にも使う。
#   skill.kind で書ける欄が変わる（#1792）：範囲の技は基準 impact が使え、陣営は enemy だけ。回復の技は ally だけ。
static func target_problem(target: Variant, skill: Dictionary, effect_defs: Variant) -> String:
	if not target is Dictionary:
		return "対象の指定は表で書いてください。"
	for key: Variant in target:
		if not key is String or not TARGET_KEYS.has(key):
			return "対象の指定に知らない欄 %s があります。" % str(key)
	var kind := String(skill.get("kind", ""))
	var defaults := target_defaults(kind)
	var base: Variant = target.get("base", defaults.base)
	if base in TARGET_BASES_RESERVED:
		return "基準 %s は攻撃の読み替え用に予約されています（今の攻撃の相手探しが base: target に当たります）。" % base
	if base == "impact":
		if kind != "area_burst":
			return "基準 impact（着弾した地点）は範囲（area_burst）の技だけで使えます。"
	elif not base in TARGET_BASES:
		return "基準は impact・self・person・mark のどれかです。" if kind == "area_burst" else "基準は self・person・mark のどれかです。"
	if (base == "person") != target.has("base_person") or (base == "mark") != target.has("base_mark"):
		return "基準 person には base_person、mark には base_mark を書きます（他の基準には書きません）。"
	for key: String in ["base_person", "base_mark", "area", "in_area"]:
		if target.has(key) and not _name_text(target[key]):
			return "%s には名前を書いてください。" % key
	var shape: Variant = target.get("shape", "circle")
	if not shape in TARGET_SHAPES:
		return "形は circle・fan・line・area・all のどれかです。"
	if (shape == "area") != target.has("area"):
		return "形 area のときだけ区域名 area を書きます。"
	if target.has("radius") and not _within(target.radius, 0.05, 64.0):
		return "半径は 0.05〜64 です。"
	if target.has("angle") and not _within(target.angle, 1.0, 360.0):
		return "角度は 1〜360 度です。"
	if shape == "line" and not (target.has("length") and target.has("width")):
		return "形 line には長さ length と幅 width が要ります。"
	if target.has("length") and not _within(target.length, 0.05, 64.0):
		return "長さは 0.05〜64 です。"
	if target.has("width") and not _within(target.width, 0.05, 16.0):
		return "幅は 0.05〜16 です。"
	if not target.get("side", "ally") in TARGET_SIDES:
		return "陣営は ally・enemy・both のどれかです。"
	var side: Variant = target.get("side", defaults.side)
	if kind == "area_burst":
		if side != "enemy":
			return "範囲の技の対象の陣営は enemy だけです（味方への当たり方は friendly_fire で決めます）。"
		for key: String in ["include_self", "skip_affected"]:
			if target.has(key):
				return "範囲の技の対象の指定には %s を書けません。" % key
	elif kind == "ally_heal":
		if side != "ally":
			return "回復の技の対象の陣営は ally だけです。"
		if target.has("skip_affected"):
			return "回復の技の対象の指定には skip_affected を書けません（補助の技だけの欄です）。"
		if target.get("roles") is Array and "building" in target.roles:
			return "回復の技は建物を回復できません（roles に building は書けません）。"
	if target.has("roles"):
		var roles: Variant = target.roles
		if not roles is Array or roles.is_empty() or roles.any(func(role: Variant) -> bool: return not role in TARGET_ROLES):
			return "役割は leader・troop・building の配列です。"
	for key: String in ["include_self", "skip_affected"]:
		if target.has(key) and not target[key] is bool:
			return "%s は true か false です。" % key
	for key: String in ["persons", "unit_types"]:
		if target.has(key) and (not target[key] is Array or not target[key].all(func(item: Variant) -> bool: return _name_text(item))):
			return "%s は名前の配列です。" % key
	for key: String in ["with_status", "without_status"]:
		if target.has(key) and (not target[key] is String or not buff_status_known(target[key], effect_defs)):
			return "%s は作品にある続く時間のある状態です。" % key
	if target.has("hp_below") and not _within(target.hp_below, 0.0, 100.0):
		return "体力の割合は 0〜100 です。"
	var pick: Variant = target.get("pick", "all")
	if not pick in TARGET_PICKS:
		return "選び方は all・nearest・hp_low・hurt・random・lua のどれかです。"
	if pick == "lua" and kind in ["area_burst", "ally_heal"]:
		return "範囲・回復の技の対象の指定では pick = \"lua\" は使えません（補助の技だけ）。"
	if target.has("count") and not _whole_within(target.count, 1, TARGET_COUNT_MAX):
		return "人数は 1〜%d です。" % TARGET_COUNT_MAX
	if (pick == "lua") != target.has("pick_lua"):
		return "選び方 lua のときだけ本文 pick_lua を書きます。"
	if target.has("pick_lua"):
		var body: Variant = target.pick_lua
		if not body is String or body.strip_edges().is_empty() or body.to_utf8_buffer().size() > CastLua.SOURCE_LIMIT:
			return "Luaで選ぶ本文が空か長すぎます。"
	return ""


static func _name_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


# 着弾する親の種類と、実際の予約に使える有限の秒を確かめる。
static func _valid_impact_followup(skill: Dictionary, key: String) -> bool:
	var config: Variant = skill.get(key)
	return skill.get("kind") == "homing_shot" and config is Dictionary \
		and not child_option_ids(config).is_empty() and config.get("mode", "ordered") in CHILD_MODES \
		and (not config.has("mode") or config.has("skills")) \
		and (_within(config.get("interval"), 0.1, 10.0) if key == "flight_followup"
			else _within(config.get("delay"), 0.0, 10.0)) \
		and config.get("trigger", "hit") in ["hit", "range_end"] \
		and (key == "impact_followup" or not config.has("trigger"))


const CHILD_OPTION_LIMIT := 8
const HOMING_CHAIN_PROFILES := 16
const HOMING_CHAIN_OPTIONS := 128
const HOMING_CHAIN_DEPTH := 4
const CHILD_MODES := ["ordered", "random", "together"]
const CHILD_LINKS := ["flight_child_followup", "impact_child_followup", "range_end_child_followup"]
const CHILD_BRANCHES := ["impact", "range_end"]
const FIELD_OPTION_BRANCHES := ["impact", "range_end", "flight"]
const FIELD_OPTION_LINKS := ["impact_followup", "range_end_followup", "flight_followup"]


static func child_option_ids(config: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	var raw: Variant = config.get("skills", [config.get("skill", "")])
	if not raw is Array or raw.is_empty() or raw.size() > CHILD_OPTION_LIMIT:
		return ids
	for id: Variant in raw:
		if not id is String or id.is_empty() or id != id.strip_edges() or id in ids:
			return []
		ids.append(id)
	return ids


static func _valid_child_followup(skill: Dictionary, key: String) -> bool:
	var config: Variant = skill.get(key)
	return skill.get("kind") == "homing_shot" and config is Dictionary \
		and not child_option_ids(config).is_empty() and config.get("mode", "ordered") in CHILD_MODES \
		and (not config.has("mode") or config.has("skills")) \
		and (not config.has("interval") if key != CHILD_LINKS[0] else _within(config.get("interval"), 0.1, 10.0)) \
		and _within(config.get("power"), 0.05, 2.0)


static func _valid_field_expiry(skill: Dictionary) -> bool:
	var config: Variant = skill.get("field_expiry_followup")
	return skill.get("kind") == "ground_field" and config is Dictionary and config.get("skills") is Array \
		and not child_option_ids(config).is_empty() and _valid_mixed_settings("range_end", config)


static func _valid_mixed_followup(skill: Dictionary) -> bool:
	var groups: Variant = skill.get("mixed_followup")
	if skill.get("kind") != "homing_shot" or not groups is Dictionary or groups.is_empty():
		return false
	for key: Variant in groups:
		var group: Variant = groups[key]
		if key not in FIELD_OPTION_BRANCHES or not group is Dictionary or not group.get("skills") is Array \
				or child_option_ids(group).is_empty() or not _valid_mixed_settings(key, group):
			return false
	return true


static func _valid_mixed_settings(key: String, group: Dictionary) -> bool:
	return group.get("mode") in CHILD_MODES and _within(group.get("power"), 0.05, 2.0) \
		and (_within(group.get("interval"), 0.1, 10.0) if key == "flight" else not group.has("interval"))


static func usable_as_mixed(skill: Variant, effects: Dictionary) -> bool:
	return skill is Dictionary and skill.get("kind") in ["ground_field", "homing_shot"] \
		and not skill.has("orbit_radius") and valid(skill, effects)


static func valid_resolved_mixed(groups: Variant, effects: Dictionary) -> bool:
	if not groups is Dictionary or groups.is_empty():
		return false
	for key: Variant in groups:
		var group: Variant = groups[key]
		if key not in FIELD_OPTION_BRANCHES or not group is Dictionary or not _valid_mixed_settings(key, group):
			return false
		var entries: Variant = group.get("entries")
		if not entries is Array or entries.is_empty() or entries.size() > CHILD_OPTION_LIMIT:
			return false
		for entry: Variant in entries:
			if not usable_as_mixed(entry, effects):
				return false
	return true


static func usable_as_child(skill: Dictionary, effects: Dictionary) -> bool:
	return skill.get("kind") == "homing_shot" and valid(skill, effects)


# 技の一覧を持つ作品では、参照元と行き先が分かる理由を返す。
static func impact_followup_problem(skill: Dictionary, skills: Dictionary, effects: Dictionary, check_chain := true) -> String:
	for key: String in ["impact_followup", "range_end_followup", "flight_followup"]:
		if not skill.has(key):
			continue
		if not _valid_impact_followup(skill, key):
			if key == "flight_followup":
				return "飛行中に出す設置技と、0.1秒から10秒までの間隔を指定してください。"
			return "追尾弾で次に出す設置技と、0秒から10秒までの遅れを指定してください。"
		for id: String in child_option_ids(skill[key]):
			var field: Variant = skills.get(id)
			if not field is Dictionary:
				return "派生先の設置技「%s」が見つかりません。" % id
			if field.get("kind") != "ground_field" or field.has("orbit_radius") or not valid(field, effects):
				return "派生先の「%s」は有効な設置技である必要があります。" % id
	if skill.has("range_end_followup") and skill.get("impact_followup", {}).get("trigger", "hit") == "range_end":
		return "射程切れの設置技が二重に指定されています。"
	for key: String in CHILD_LINKS:
		if not skill.has(key):
			continue
		if not _valid_child_followup(skill, key):
			return "派生先の追尾弾と5%から200%の威力を指定してください。飛行中は0.1秒から10秒の間隔が必要です。"
		for id in child_option_ids(skill[key]):
			var child: Variant = skills.get(id)
			if not child is Dictionary or not usable_as_child(child, effects):
				return "派生先の追尾弾「%s」が見つからないか無効です。" % id
			if is_same(skill, child):
				return "子弾には別の追尾弾を指定してください。"
	if skill.has("mixed_followup"):
		if not _valid_mixed_followup(skill):
			return "混在する派生先の一覧、選び方、威力と間隔を確かめてください。"
		for group: Dictionary in skill.mixed_followup.values():
			for id: String in child_option_ids(group):
				var entry: Variant = skills.get(id)
				if not usable_as_mixed(entry, effects) or is_same(skill, entry):
					return "派生先「%s」には別の有効な追尾弾か設置技を指定してください。" % id
	if skill.has("field_expiry_followup"):
		if not _valid_field_expiry(skill):
			return "消えたときに出す技と選び方を確かめてください。"
		for id: String in child_option_ids(skill.field_expiry_followup):
			var entry: Variant = skills.get(id)
			if not usable_as_mixed(entry, effects) or is_same(skill, entry):
				return "消えたときの候補「%s」に別の設置技か追尾弾を指定してください。" % id
	if check_chain and (skill.has("field_expiry_followup") or not _chain_candidate_ids(skill, skills, true).is_empty()):
		return _plan_homing_chain(skill, skills, effects).problem
	return ""


# 作品の参照と戦闘に渡す値を分け、出撃後は選択先の技に依存させない。
static func resolve_impact_followup(skill: Dictionary, skills: Dictionary, effects: Dictionary) -> Dictionary:
	if not skill.has("field_expiry_followup") and _chain_candidate_ids(skill, skills, true).is_empty():
		return _resolve_shallow_followup(skill, skills, effects)
	var plan := _plan_homing_chain(skill, skills, effects)
	if not String(plan.problem).is_empty():
		return {}
	var resolved := _resolve_shallow_followup(skill, skills, effects, plan.indices)
	if not plan.profiles.is_empty():
		resolved.chain_profiles = plan.profiles
	if plan.has("ground_root"):
		resolved.ground_root = plan.ground_root
	return resolved


static func _resolve_shallow_followup(skill: Dictionary, skills: Dictionary, effects: Dictionary, indices := {}) -> Dictionary:
	if not impact_followup_problem(skill, skills, effects, false).is_empty():
		return {}
	var resolved := {}
	var field_choices := {}
	for index in FIELD_OPTION_LINKS.size():
		var link: Dictionary = skill.get(FIELD_OPTION_LINKS[index], {})
		if link.is_empty():
			continue
		var is_flight := index == 2
		var old_expiry: bool = index == 0 and link.get("trigger") == "range_end"
		var key: String = FIELD_OPTION_BRANCHES[1 if old_expiry else index]
		var seconds := float(link.interval if is_flight else link.delay)
		if link.has("skills"):
			var entries: Array[Dictionary] = []
			for id: String in child_option_ids(link):
				entries.append(_profiled_child(skills[id], id, indices))
			field_choices[key] = {"fields": entries, "time": seconds, "mode": link.get("mode", "ordered")}
		elif index == 0:
			resolved.merge({"delay": seconds, "field": _profiled_child(skills[link.skill], link.skill, indices)})
			if old_expiry:
				resolved.trigger = "range_end"
		else:
			resolved[key] = {"interval" if is_flight else "delay": seconds, "field": _profiled_child(skills[link.skill], link.skill, indices)}
	if not field_choices.is_empty():
		resolved.field_choices = field_choices
	if skill.has("flight_child_followup"):
		var link: Dictionary = skill.flight_child_followup
		resolved.child = {"interval": float(link.interval), "power": float(link.power)}
		if link.has("skills"):
			resolved.child.mode = link.get("mode", "ordered")
			var options: Array[Dictionary] = []
			for id in child_option_ids(link):
				options.append(_profiled_child(skills[id], id, indices))
			resolved.child.projectiles = options
		else:
			resolved.child.projectile = _profiled_child(skills[link.skill], link.skill, indices)
	for index in CHILD_BRANCHES.size():
		var link: Dictionary = skill.get(CHILD_LINKS[index + 1], {})
		if link.is_empty():
			continue
		if not resolved.has("child_ends"):
			resolved.child_ends = {}
		var projectiles: Array[Dictionary] = []
		for id: String in child_option_ids(link):
			projectiles.append(_profiled_child(skills[id], id, indices))
		resolved.child_ends[CHILD_BRANCHES[index]] = {
			"mode": link.get("mode", "ordered"), "power": float(link.power), "projectiles": projectiles}

	if skill.has("mixed_followup"):
		var mixed := {}
		for key: String in skill.mixed_followup:
			var group: Dictionary = skill.mixed_followup[key].duplicate()
			group.entries = []
			for id: String in group.skills:
				group.entries.append(_profiled_child(skills[id], id, indices))
			group.erase("skills")
			mixed[key] = group
		resolved.mixed = mixed
	if skill.has("field_expiry_followup"):
		var config: Dictionary = skill.field_expiry_followup
		var candidates: Array[Dictionary] = []
		for id: String in child_option_ids(config):
			candidates.append(_profiled_child(skills[id], id, indices))
		resolved.field_expiry = _chain_group(candidates, config.mode, 0.0, config.power)
	return resolved


static func _profiled_child(skill: Dictionary, id: String, indices: Dictionary) -> Dictionary:
	var copy := skill.duplicate(true)
	if indices.has(id):
		copy.homing_chain_profile = indices[id]
	return copy


static func _chain_candidate_ids(skill: Dictionary, skills: Dictionary, root := false) -> Array[String]:
	var ids: Array[String] = []
	if skill.get("kind") == "ground_field":
		var expiry: Variant = skill.get("field_expiry_followup", {})
		return child_option_ids(expiry) if expiry is Dictionary else ids
	var mixed: Variant = skill.get("mixed_followup", {})
	if not mixed is Dictionary:
		return ids
	for channel in FIELD_OPTION_BRANCHES.size():
		var key: String = FIELD_OPTION_BRANCHES[channel]
		var links: Array = []
		if mixed.has(key):
			links.append(mixed[key])
		else:
			for field_key: String in FIELD_OPTION_LINKS:
				var field_link: Variant = skill.get(field_key)
				if not field_link is Dictionary:
					continue
				var effective_key: String = "range_end" if field_key == "impact_followup" and field_link.get("trigger") == "range_end" \
					else FIELD_OPTION_BRANCHES[FIELD_OPTION_LINKS.find(field_key)]
				if effective_key == key:
					links.append(field_link)
			var child_index := 0 if channel == 2 else channel + 1
			links.append(skill.get(CHILD_LINKS[child_index], {}))
		for link: Variant in links:
			if not link is Dictionary:
				continue
			for id: String in child_option_ids(link):
				var entry: Variant = skills.get(id)
				if not entry is Dictionary or id in ids:
					continue
				if (entry.get("kind") == "ground_field" and entry.has("field_expiry_followup")) \
						or (entry.get("kind") == "homing_shot" and (not root or skill.get("continue_homing_chain", false))):
					ids.append(id)
	return ids


static func _plan_homing_chain(skill: Dictionary, skills: Dictionary, effects: Dictionary) -> Dictionary:
	var plan := {"problem": impact_followup_problem(skill, skills, effects, false),
		"indices": {}, "visiting": {}, "heights": {}, "profiles": [], "count": 0}
	if not String(plan.problem).is_empty():
		return plan
	for id: String in _chain_candidate_ids(skill, skills, true):
		_chain_visit(id, skills, effects, plan, 1)
		if not String(plan.problem).is_empty():
			return plan
	if skill.has("field_expiry_followup"):
		plan.ground_root = plan.profiles.size()
		_store_chain_profile(_chain_profile(_resolve_shallow_followup(skill, skills, effects, plan.indices)), plan)
	return plan


static func _chain_visit(id: String, skills: Dictionary, effects: Dictionary, plan: Dictionary, depth: int) -> void:
	if plan.visiting.has(id):
		plan.problem = "子弾の派生が「%s」に戻っています。循環を外してください。" % id
		return
	var skill: Dictionary = skills[id]
	var problem := impact_followup_problem(skill, skills, effects, false)
	if not problem.is_empty():
		plan.problem = "%s  %s" % [skill.name, problem]
		return
	if plan.heights.has(id):
		if depth + int(plan.heights[id]) > HOMING_CHAIN_DEPTH:
			plan.problem = "子弾を出す連鎖は4段までです。"
		return
	var shallow := _resolve_shallow_followup(skill, skills, effects)
	if shallow.is_empty():
		plan.heights[id] = 0
		return
	if depth >= HOMING_CHAIN_DEPTH:
		plan.problem = "子弾を出す連鎖は4段までです。"
		return
	plan.visiting[id] = true
	var height := 1
	for next: String in _chain_candidate_ids(skill, skills):
		_chain_visit(next, skills, effects, plan, depth + 1)
		if not String(plan.problem).is_empty():
			return
		height = maxi(height, int(plan.heights[next]) + 1)
	plan.visiting.erase(id)
	var profile := _chain_profile(_resolve_shallow_followup(skill, skills, effects, plan.indices))
	plan.indices[id] = plan.profiles.size()
	_store_chain_profile(profile, plan)
	plan.heights[id] = height


static func _store_chain_profile(profile: Dictionary, plan: Dictionary) -> void:
	for groups: Array in profile.values():
		for group: Dictionary in groups:
			plan.count += group.options.size()
	if plan.profiles.size() >= HOMING_CHAIN_PROFILES or plan.count > HOMING_CHAIN_OPTIONS:
		plan.problem = "連鎖に登録できる派生元は16種類、候補は合計128件までです。"
		return
	plan.profiles.append(profile)


static func _chain_profile(followup: Dictionary) -> Dictionary:
	if followup.has("field_expiry"):
		return {"range_end": [followup.field_expiry]}
	var result := {}
	for key: String in FIELD_OPTION_BRANCHES:
		var groups: Array[Dictionary] = []
		var mixed: Dictionary = followup.get("mixed", {}).get(key, {})
		if not mixed.is_empty():
			groups.append(_chain_group(mixed.entries, mixed.mode, mixed.get("interval", 0.0), mixed.power))
		else:
			var fields: Dictionary = followup.get("field_choices", {}).get(key, {})
			if not fields.is_empty():
				var seconds := float(fields.time)
				groups.append(_chain_group(fields.fields, fields.mode, seconds if key == "flight" else 0.0,
					1.0, 0.0 if key == "flight" else seconds))
			else:
				var legacy := {}
				if followup.has("field") and key == ("range_end" if followup.get("trigger", "hit") == "range_end" else "impact"):
					legacy = followup
				elif key != "impact":
					legacy = followup.get(key, {})
				if legacy.has("field"):
					groups.append(_chain_group([legacy.field], "ordered", legacy.get("interval", 0.0), 1.0, legacy.get("delay", 0.0)))
			var child: Dictionary = followup.get("child", {}) if key == "flight" else followup.get("child_ends", {}).get(key, {})
			if not child.is_empty():
				groups.append(_chain_group(child.get("projectiles", [child.get("projectile")]),
					child.get("mode", "ordered"), child.get("interval", 0.0), child.power))
		if not groups.is_empty():
			result[key] = groups
	return result


static func _chain_group(entries: Array, mode: String, interval: float, power: float, delay := 0.0) -> Dictionary:
	var options: Array[Dictionary] = []
	for skill: Dictionary in entries:
		options.append({"skill": skill, "power": power, "delay": delay if skill.kind == "ground_field" else 0.0})
	return {"options": options, "mode": mode, "interval": interval}


static func valid_chain_profiles(profiles: Variant, effects: Dictionary, ground_root := -1) -> bool:
	if not profiles is Array or profiles.is_empty() or profiles.size() > HOMING_CHAIN_PROFILES:
		return false
	var count := 0
	var depths: Array[int] = []
	for index in profiles.size():
		var profile: Variant = profiles[index]
		var depth := 1
		if not profile is Dictionary or profile.is_empty():
			return false
		for key: Variant in profile:
			var groups: Variant = profile[key]
			if key not in FIELD_OPTION_BRANCHES or not groups is Array or groups.is_empty() or groups.size() > 2:
				return false
			for group: Variant in groups:
				if not group is Dictionary or group.get("mode") not in CHILD_MODES \
						or not _within(group.get("interval"), 0.1 if key == "flight" else 0.0, 10.0 if key == "flight" else 0.0):
					return false
				var options: Variant = group.get("options")
				if not options is Array or options.is_empty() or options.size() > CHILD_OPTION_LIMIT:
					return false
				count += options.size()
				for option: Variant in options:
					if not option is Dictionary or not usable_as_mixed(option.get("skill"), effects) \
							or not _within(option.get("power"), 0.05, 2.0) \
							or not _within(option.get("delay"), 0.0, 0.0 if key == "flight" else 10.0):
						return false
					var next: Variant = option.skill.get("homing_chain_profile", -1)
					if not _within(next, -1, index - 1) or float(next) != floorf(float(next)) \
							or (option.skill.kind == "ground_field" and int(next) >= 0 and not option.skill.has("field_expiry_followup")):
						return false
					if int(next) >= 0:
						depth = maxi(depth, 1 + depths[int(next)])
		if depth > HOMING_CHAIN_DEPTH or (depth == HOMING_CHAIN_DEPTH and index != ground_root):
			return false
		depths.append(depth)
	return count <= HOMING_CHAIN_OPTIONS


static func _apply_chain_profiles(definition: Dictionary, profiles: Array) -> void:
	var compiled: Array[Dictionary] = []
	var metadata: Array[Dictionary] = []
	for profile: Dictionary in profiles:
		var native := {}
		for key: String in FIELD_OPTION_BRANCHES:
			var groups: Array = profile.get(key, [])
			if groups.is_empty():
				continue
			native[key] = []
			for group: Dictionary in groups:
				var options: Array[Dictionary] = []
				for option: Dictionary in group.options:
					var skill: Dictionary = option.skill
					var applied := apply({}, skill)
					if skill.kind == "ground_field":
						options.append({"field": _profiled_field_definition(applied.ground_field, skill), "delay": option.delay})
					else:
						options.append({"projectile": _child_motion(skill), "power": option.power})
					metadata.append({"name": skill.name, "kind": skill.kind, "effect": applied.get("on_hit_effect", ""),
						"lua": applied.get("on_hit_lua", ""), "particles": applied.get("ground_particles", {}),
						"splash_radius": skill.get("impact_splash", {}).get("radius", 0.0)})
				native[key].append({"options": options, "interval": group.interval, "mode": group.mode})
		compiled.append(native)
	definition.homing_chain_profiles = compiled
	definition.homing_chain_metadata = metadata


# 並びは共通で選び、使う数値・効果・粒子は既存の2種類の受け渡しを使う。
static func expand_mixed_followups(followup: Dictionary) -> Dictionary:
	if not followup.has("mixed") or not ClassDB.class_has_method("BattleNative", "supports_mixed_homing"):
		return followup
	var expanded := followup.duplicate()
	var fields: Dictionary = followup.get("field_choices", {}).duplicate()
	var endpoints: Dictionary = followup.get("child_ends", {}).duplicate()
	var native := {}
	for key: String in followup.mixed:
		var group: Dictionary = followup.mixed[key]
		var periodic := key == "flight"
		var seconds := float(group.get("interval", 0.0))
		var field_options: Array[Dictionary] = []
		var projectiles: Array[Dictionary] = []
		var order: Array[int] = []
		for entry: Dictionary in group.entries:
			if entry.kind == "ground_field":
				field_options.append(entry)
				order.append(field_options.size())
			else:
				projectiles.append(entry)
				order.append(-projectiles.size())
		native[key] = {"order": order, "mode": group.mode, "interval": seconds}
		if field_options.is_empty():
			fields.erase(key)
		else:
			fields[key] = {"fields": field_options, "time": seconds, "mode": group.mode}
		var child := {"projectiles": projectiles, "mode": group.mode, "power": group.power}
		if periodic:
			expanded.erase("child")
			if not projectiles.is_empty():
				child.interval = seconds
				expanded.child = child
		elif projectiles.is_empty():
			endpoints.erase(key)
		else:
			endpoints[key] = child
	if fields.is_empty():
		expanded.erase("field_choices")
	else:
		expanded.field_choices = fields
	if endpoints.is_empty():
		expanded.erase("child_ends")
	else:
		expanded.child_ends = endpoints
	expanded.mixed_native = native
	return expanded


# 実戦と標的が動く下見で、同じ設置技とタイミングをネイティブへ渡す。
static func apply_homing_followups(definition: Dictionary, followup: Dictionary) -> void:
	if followup.is_empty():
		return
	followup = expand_mixed_followups(followup)
	if followup.has("chain_profiles") and ClassDB.class_has_method("BattleNative", "supports_homing_chain"):
		_apply_chain_profiles(definition, followup.chain_profiles)
		if definition.has("ground_field") and followup.has("ground_root") \
				and ClassDB.class_has_method("BattleNative", "supports_ground_expiry_followup"):
			definition.ground_field.next_profile = followup.ground_root
	if followup.has("mixed_native"):
		definition.homing_mixed = followup.mixed_native
	if followup.has("field") and (followup.get("trigger", "hit") != "range_end"
			or ClassDB.class_has_method("BattleNative", "supports_range_end_followup")):
		_apply_followup_field(definition, followup.field, "impact", "ground_particles")
		definition.impact_field_delay = followup.delay
		definition.impact_field_trigger = followup.get("trigger", "hit")
	if followup.has("range_end") and ClassDB.class_has_method("BattleNative", "set_unit_type_range_end_field_effect"):
		_apply_followup_field(definition, followup.range_end.field, "range_end", "range_end_particles")
		definition.range_end_field_delay = followup.range_end.delay
	if followup.has("flight") and ClassDB.class_has_method("BattleNative", "set_unit_type_flight_field_effect"):
		_apply_followup_field(definition, followup.flight.field, "flight", "flight_particles")
		definition.flight_field_interval = followup.flight.interval
	if followup.has("field_choices") and ClassDB.class_has_method("BattleNative", "get_ground_field_slots"):
		var groups := {}
		for branch: String in FIELD_OPTION_BRANCHES:
			var group: Dictionary = followup.field_choices.get(branch, {})
			if group.is_empty():
				continue
			var compiled := {"time": group.time, "mode": group.mode, "fields": [], "effects": [],
				"lua": [], "particles": [], "names": []}
			for field: Dictionary in group.fields:
				var applied := apply({}, field)
				compiled.fields.append(_profiled_field_definition(applied.ground_field, field))
				compiled.effects.append(applied.get("on_hit_effect", ""))
				compiled.lua.append(applied.get("on_hit_lua", ""))
				compiled.particles.append(applied.get("ground_particles", {}))
				compiled.names.append(field.get("name", "設置技"))
			groups[branch] = compiled
		definition.field_options = groups
	if followup.has("child") and ClassDB.class_has_method("BattleNative", "get_homing_shot_children"):
		var entry: Dictionary = followup.child
		if entry.has("projectiles"):
			if ClassDB.class_has_method("BattleNative", "get_homing_child_slots"):
				var options: Array[Dictionary] = []
				var effects: Array[String] = []
				var lua: Array[String] = []
				for skill: Dictionary in entry.projectiles:
					options.append(_child_motion(skill))
					effects.append("" if skill.has("on_hit_lua") else String(skill.get("on_hit_effect", "")))
					lua.append(String(skill.get("on_hit_lua", "")))
				definition.homing_children = {"projectiles": options, "mode": entry.mode,
					"interval": entry.interval, "power": entry.power}
				definition.homing_child_option_effects = effects
				definition.homing_child_option_lua = lua
				if definition.has("homing_mixed"):
					var names: Array[String] = []
					for candidate: Dictionary in entry.projectiles:
						names.append(String(candidate.get("name", "子弾")))
					definition.homing_mixed_flight_names = names
		elif entry.has("projectile"):
			var skill: Dictionary = entry.projectile
			var settings := _child_motion(skill)
			settings.merge({"interval": entry.interval, "power": entry.power}, true)
			definition.homing_child = settings
			definition.homing_child_effect = "" if skill.has("on_hit_lua") else skill.get("on_hit_effect", "")
			definition.homing_child_lua = skill.get("on_hit_lua", "")

	if followup.has("child_ends") and ClassDB.class_has_method("BattleNative", "supports_terminal_homing_children"):
		var groups := {}
		var effects := {}
		var lua := {}
		var names := {}
		for channel in CHILD_BRANCHES.size():
			var key: String = CHILD_BRANCHES[channel]
			var group: Dictionary = followup.child_ends.get(key, {})
			if group.is_empty():
				continue
			var projectiles: Array[Dictionary] = []
			for skill: Dictionary in group.projectiles:
				var slot := (channel + 1) * CHILD_OPTION_LIMIT + projectiles.size()
				projectiles.append(_child_motion(skill))
				if skill.has("on_hit_lua"):
					lua[slot] = String(skill.on_hit_lua)
				elif skill.has("on_hit_effect"):
					effects[slot] = String(skill.on_hit_effect)
				names[slot] = String(skill.get("name", "子弾"))
			groups[key] = {"projectiles": projectiles, "mode": group.mode, "power": group.power}
		definition.homing_terminal_children = groups
		definition.homing_terminal_child_effects = effects
		definition.homing_terminal_child_lua = lua
		definition.homing_terminal_child_names = names


static func resolved_child_projectile(followup: Dictionary, slot: int) -> Dictionary:
	var group: Dictionary = followup.get("child", {})
	if slot >= CHILD_OPTION_LIMIT:
		var channel := (slot / CHILD_OPTION_LIMIT) - 1
		if channel >= CHILD_BRANCHES.size():
			return {}
		group = followup.get("child_ends", {}).get(CHILD_BRANCHES[channel], {})
		slot %= CHILD_OPTION_LIMIT
	var options: Array = group.get("projectiles", [])
	return options[slot] if slot >= 0 and slot < options.size() else group.get("projectile", {})


static func _child_motion(skill: Dictionary) -> Dictionary:
	var settings := {"speed": skill.speed, "distance": skill.distance}
	if skill.has("homing_chain_profile"):
		settings.next_profile = int(skill.homing_chain_profile)
	if skill.has("impact_splash"):
		settings.splash_radius = skill.impact_splash.radius
		settings.splash_factor = float(skill.impact_splash.power) / 100.0
	return settings


static func _profiled_field_definition(definition: Dictionary, skill: Dictionary) -> Dictionary:
	if skill.has("homing_chain_profile") and ClassDB.class_has_method("BattleNative", "supports_ground_expiry_followup"):
		definition.next_profile = int(skill.homing_chain_profile)
	return definition


static func _apply_followup_field(definition: Dictionary, field: Dictionary, prefix: String, particles: String) -> void:
	var applied := apply({}, field)
	definition[prefix + "_field"] = _profiled_field_definition(applied.ground_field, field)
	definition[prefix + "_field_effect"] = applied.get("on_hit_effect", "")
	definition[prefix + "_field_lua"] = applied.get("on_hit_lua", "")
	if applied.has("ground_particles"):
		definition[particles] = applied.ground_particles


# 演出の衝突形状は場面の絶対位置を使うので、戦場の発射点・足元に置く粒子には持ち込まない。
# 技に保存した粒子のどの欄に、差し替えが必要な画像があるかを調べる。
static func damaged_particle_images(skill: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for field: String in PARTICLE_FIELDS:
		var presets: Variant = skill.get(field)
		if not presets is Dictionary:
			continue
		for phase: String in PARTICLE_FIELDS[field]:
			var preset: Variant = presets.get(phase)
			if not preset is Dictionary or not preset.get("emitter") is Dictionary or not preset.emitter.has("sprite"):
				continue
			var problem := ParticlePresets.Cuts.ParticleSprites.repairable_image_problem(preset.emitter.sprite)
			if not problem.is_empty():
				result.append({"field": field, "phase": phase, "caption": PARTICLE_FIELDS[field][phase], "problem": problem})
	return result


static func particle_problem(preset: Variant) -> String:
	var problem := ParticlePresets.validate(preset)
	if not problem.is_empty():
		return problem
	if not preset.emitter.get("colliders", []).is_empty():
		return "演出用の衝突形状を持つプリセットは技に使えません。"
	return ""


static func _valid_particles(presets: Variant, phases := PARTICLE_PHASES) -> bool:
	if not presets is Dictionary:
		return false
	for phase: Variant in presets:
		if not phases.has(phase) or not particle_problem(presets[phase]).is_empty():
			return false
	return true


# 踏み込む時間帯は、固定点の命中判定が始まるまでに収める。
static func _valid_lunge(skill: Dictionary) -> bool:
	var motion: Variant = skill.lunge
	var hit_start: Variant = skill.get("hit_start")
	return motion is Dictionary and _within(hit_start, 0.0, 10.0) \
		and _within(motion.get("distance"), 0.0, LUNGE_DISTANCE_MAX) \
		and _within(motion.get("start"), 0.0, float(hit_start)) \
		and _within(motion.get("end"), float(motion.start), float(hit_start)) \
		and float(motion.end) > float(motion.start)


# 着弾だけで出す追加効果の設定を確認する。威力は直接攻撃に対する割合。
static func _valid_impact_splash(value: Variant) -> bool:
	return value is Dictionary and _within(value.get("radius"), SPLASH_RADIUS_MIN, SPLASH_RADIUS_MAX) \
		and _within(value.get("power"), 1.0, SPLASH_POWER_MAX)


# 貫通弾と跳弾は、照準に向かう直線の左右へ分かれて進める。
static func supports_volley_fan(kind: String) -> bool:
	return kind in ["piercing_shot", "ricochet_shot"]


# ランダム散布は一発でも使える。扇状は二発以上で方向が分かれる。
static func volley_has_spread(data: Dictionary) -> bool:
	return float(data.get("fan_degrees", 0.0)) > 0.0 and (data.get("fan_random", false) or int(data.get("shot_count", 1)) > 1)


# どれかの段階で移動命令に従う場合に、実戦と同じ下見を使う。
static func volley_can_move(data: Dictionary) -> bool:
	var base := float(data.get("move_percent", 0.0))
	return base > 0.0 or float(data.get("windup_move_percent", base)) > 0.0 \
		or float(data.get("recovery_move_percent", base)) > 0.0


static func _valid_volley(value: Variant, kind: String) -> bool:
	return value is Dictionary and _within(value.get("windup"), 0.0, 10.0) \
		and _whole_within(value.get("shot_count"), 1, VOLLEY_SHOT_COUNT_MAX) \
		and _within(value.get("shot_interval"), 0.0, 5.0) and _within(value.get("recovery"), 0.0, 10.0) \
		and _within(value.get("fan_degrees", 0.0), 0.0, VOLLEY_FAN_MAX_DEGREES) \
		and _within(value.get("move_percent", 0.0), 0.0, 100.0) \
		and _within(value.get("windup_move_percent", 0.0), 0.0, 100.0) \
		and _within(value.get("recovery_move_percent", 0.0), 0.0, 100.0) \
		and _within(value.get("launch_step", 0.0), -VOLLEY_LAUNCH_STEP_MAX, VOLLEY_LAUNCH_STEP_MAX) \
		and value.get("fan_random", false) is bool \
		and ((value.get("fan_degrees", 0.0) == 0.0 and not value.get("fan_random", false)) or supports_volley_fan(kind))


# 発射の光を出す骨のIDと、骨の向きに沿ったピクセル単位のずれを保つ。
static func _valid_muzzle(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var bone: Variant = value.get("bone")
	return bone is String and not bone.strip_edges().is_empty() and bone.length() <= 64 \
		and _within(value.get("offset_x"), -MUZZLE_OFFSET_MAX, MUZZLE_OFFSET_MAX) \
		and _within(value.get("offset_y"), -MUZZLE_OFFSET_MAX, MUZZLE_OFFSET_MAX)


# 弾の速さと飛ぶ距離は、追尾弾と貫通弾で同じ範囲にする。
static func _valid_projectile(value: Dictionary) -> bool:
	return _within(value.get("speed"), 0.1, 120.0) and _within(value.get("distance"), 0.1, 120.0)


# JSON の整数と小数の両方を受け取る。
static func _within(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and float(value) >= low and float(value) <= high


# 整数を保存したJSONは、小数型として読み込まれる場合もある。
static func _whole_within(value: Variant, low: int, high: int) -> bool:
	return _within(value, low, high) and float(value) == floorf(float(value))


# 兵種の攻撃に出撃する隊長の技を上書きし、召喚先のIDを登録済みの番号にする。
static func apply(unit: Dictionary, skill: Dictionary, type_index := {}) -> Dictionary:
	var copy := unit.duplicate()
	copy.erase("hooks")
	# 常に効く技は攻撃の形を変えない（兵種の普通の攻撃のまま、合図だけを足す）。
	if skill.get("kind") == "passive":
		if skill.has("hooks") and not (skill.hooks as Array).is_empty():
			copy["hooks"] = (skill.hooks as Array).duplicate(true)
		copy.erase("passive_statuses")
		if skill.has("statuses"):
			copy["passive_statuses"] = (skill.statuses as Array).duplicate(true)
		return copy
	if skill.has("hooks"):
		copy["hooks"] = (skill.hooks as Array).duplicate(true)
	var summoned_type: Variant = type_index.get(summon_unit_ids(skill).front() if skill.kind == "summon_wave" \
		and not summon_unit_ids(skill).is_empty() else "", -1)
	# 人材を呼ぶ技（§2.1）：C++ の発動に兵種の番号が要るが、出す物は戦闘の係が決めるので使われない。最初の型の番号を入れる。
	if skill.kind == "summon_wave" and not summon_person_ids(skill).is_empty() and not type_index.is_empty():
		summoned_type = 0
	if skill.kind == "summon_wave" and (not summoned_type is int or summoned_type < 0):
		return copy
	copy["range"] = Classic.reach_tiles(skill) if skill.kind == Classic.KIND else float(skill.reach)
	copy.erase("cast_lua")
	if skill.has("cast_lua"):
		copy["cast_lua"] = skill.cast_lua
	copy.erase("homing_shot")
	copy.erase("impact_splash")
	copy.erase("piercing_shot")
	copy.erase("instant_beam")
	copy.erase("beam_particles")
	copy.erase("projectile_particles")
	copy.erase("ground_particles")
	copy.erase("summon_particles")
	copy.erase("summon_options")
	copy.erase("fixed_strike_particles")
	copy.erase("area_burst_particles")
	copy.erase("record_projectile_launch")
	copy.erase("ricochet_shot")
	copy.erase("chain_shot")
	copy.erase("friendly_fire")
	if skill.has("friendly_fire") and supports_friendly_fire(String(skill.kind)):
		copy["friendly_fire"] = clampi(int(skill.friendly_fire), 0, 2)
	copy.erase("projectile_volley")
	copy.erase("projectile_muzzle")
	if supports_volley(skill.kind) and not skill.get("projectile_particles", {}).is_empty():
		copy["projectile_particles"] = skill.projectile_particles.duplicate(true)
		if skill.projectile_particles.has("launch"):
			copy["record_projectile_launch"] = true
	if supports_volley(skill.kind) and skill.has("projectile_volley"):
		copy["projectile_volley"] = skill.projectile_volley.duplicate()
	if supports_volley(skill.kind) and skill.has("projectile_muzzle"):
		copy["projectile_muzzle"] = skill.projectile_muzzle.duplicate()
	copy.erase("ally_heal")
	copy.erase("ally_buff")
	copy.erase("target")
	copy.erase("exp_steal")
	if accepts_on_hit(skill.kind) and skill.has("exp_steal"):
		copy["exp_steal"] = float(skill.exp_steal)
	copy.erase("on_hit_effect")
	copy.erase("on_hit_lua")
	copy.erase("timer_lua")
	if supports_hit_lua(skill.kind) and skill.has("timer_lua"):
		copy["timer_lua"] = skill.timer_lua
	copy.erase("rewind_lua")
	if supports_hit_lua(skill.kind) and skill.has("rewind_lua"):
		copy["rewind_lua"] = skill.rewind_lua
	# Luaを使う間は固定の状態を型に登録しない。作品側には元の選択が残る。
	if supports_hit_lua(skill.kind) and skill.has("on_hit_lua"):
		copy["on_hit_lua"] = skill.on_hit_lua
	elif accepts_on_hit(skill.kind) and not String(skill.get("on_hit_effect", "")).is_empty():
		copy["on_hit_effect"] = skill.on_hit_effect
	copy.erase("fixed_strike")
	copy.erase("area_burst")
	copy.erase("ground_field")
	copy.erase("summon_wave")
	copy["ranged"] = skill.kind != "fixed_strike"
	# 原作式の技（#2124）：最初の技の入口が func sword か forward なら近接型（原作のユニット +0x1A4 = 0）。
	#   近接型は敵へ寄って追い、射撃型は escape_range で下がる（動き方 classic）。今までは全部が射撃型になり、
	#   近接の兵が敵の手前で下がり続けて戦わなかった。
	if skill.kind == Classic.KIND and Classic.melee_entry(skill):
		copy["ranged"] = false
	match skill.kind:
		"homing_shot":
			copy["homing_shot"] = {"speed": skill.speed, "distance": skill.distance}
			if skill.has("impact_splash"):
				copy["impact_splash"] = {"radius": skill.impact_splash.radius, "factor": float(skill.impact_splash.power) / 100.0}
		"piercing_shot":
			copy["piercing_shot"] = {"speed": skill.speed, "distance": skill.distance,
				"max_hits": int(skill.get("max_hits", PIERCING_HITS_DEFAULT))}
			if skill.has("rehit_distance"):
				copy.piercing_shot["rehit_distance"] = skill.rehit_distance
		"instant_beam":
			copy["instant_beam"] = {"width": skill.width, "forward": skill.projectile_muzzle.forward,
				"side": skill.projectile_muzzle.side}
			if not skill.get("beam_particles", {}).is_empty():
				copy["beam_particles"] = skill.beam_particles.duplicate(true)
		"ricochet_shot":
			copy["ricochet_shot"] = {"speed": skill.speed, "distance": skill.distance,
				"max_bounces": int(skill.get("max_bounces", RICOCHET_BOUNCES_DEFAULT))}
		"chain_shot":
			copy["chain_shot"] = {"speed": skill.speed, "distance": skill.distance,
				"hop_range": skill.hop_range, "max_hops": int(skill.get("max_hops", CHAIN_HOPS_DEFAULT))}
		"area_burst":
			var circle := {"radius": skill.radius, "windup": skill.windup}
			if skill.has("arc_height"):
				circle["arc_height"] = skill.arc_height
				if skill.get("arc_drop", false):
					circle["arc_drop"] = true
			var pulse_count := int(skill.get("pulse_count", 1))
			if pulse_count > 1:
				circle["pulse_count"] = pulse_count
				circle["pulse_interval"] = float(skill.get("pulse_interval", PULSE_INTERVAL_DEFAULT))
			copy["area_burst"] = circle
			if skill.has("target"):
				copy["target"] = filled_target(skill)
			if not skill.get("area_burst_particles", {}).is_empty():
				copy["area_burst_particles"] = skill.area_burst_particles.duplicate(true)
		"ground_field":
			if not skill.get("ground_particles", {}).is_empty():
				copy["ground_particles"] = skill.ground_particles.duplicate(true)
			copy["ground_field"] = {"radius": skill.radius, "duration": skill.duration,
				"interval": skill.interval}
			if skill.has("orbit_radius"):
				copy.ground_field["orbit_radius"] = skill.orbit_radius
				copy.ground_field["orbit_period"] = skill.orbit_period
		"ally_heal":
			copy["ally_heal"] = {"amount": float(skill.amount)}
			if skill.has("target"):
				copy["target"] = filled_target(skill)
		"ally_buff":
			var status := String(skill.get("status", ""))
			copy["ally_buff"] = {"skill": String(skill.name), "status": status, "stacks": int(skill.get("stacks", 1)),
				"cast_when_missing": String(skill.get("cast_when", "missing" if not status.is_empty() else "any")) == "missing",
				"first_delay": float(skill.get("first_delay", 0.0))}
			copy["target"] = skill.get("target", {"shape": "circle"}).duplicate(true)
			copy["cooldown"] = float(skill.cooldown)
		"summon_wave":
			if not skill.get("summon_particles", {}).is_empty():
				copy["summon_particles"] = skill.summon_particles.duplicate(true)
			var wave_count := int(summon_count_of(skill))
			copy["summon_wave"] = {"unit_type": summoned_type, "count": wave_count,
				"alive_cap": int(skill.get("alive_cap", wave_count)), "windup": float(skill.windup)}
			copy.erase("summon_options")
			# 召喚の設定がある技（§1.2）：C++ は溜めの後に知らせだけを出し、出すのは戦闘の係（battle_summons.gd）。
			if skill.has("summon"):
				copy.summon_wave.deferred = true
				# 同時の数は戦闘の係が ⑨ A の行で見る。C++ には使い手ごとの上限 24 だけを残す（§1.4）。
				copy.summon_wave.alive_cap = SUMMON_ALIVE_MAX
				copy["summon_options"] = summon_options(skill)
		"fixed_strike":
			if not skill.get("fixed_strike_particles", {}).is_empty():
				copy["fixed_strike_particles"] = skill.fixed_strike_particles.duplicate(true)
			copy["fixed_strike"] = {"duration": skill.duration, "hit_start": skill.hit_start,
				"hit_end": skill.hit_end, "radius": skill.radius}
			if skill.has("lunge"):
				copy.fixed_strike.lunge = skill.lunge.duplicate()
	return copy
