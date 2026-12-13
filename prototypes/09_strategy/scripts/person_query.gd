# 人材を探す・読む純粋な関数（#1537 段階Q2。戦略・戦闘で共通。Godot のノードを使わない）。
#   filter(persons, spec, context)：表の欄で絞った人材 ID の配列（誤りなら String）。where・sort・limit は Lua 側（無視する）。
#   sort_ids(ids, key, by_id, context)：sort の文字（"level" "-level" "name" "id" "cost" "-cost"）で安定に並べる。
#   read(person, key, context)：値を読む（書き換えても元は変わらない写しを返す）。知らない欄かは known_field で先に確かめる。
#   snapshot(core)：戦闘へ渡す人材の写し（person_order の順）。
#   persons は並びの決まった人材の辞書の配列。人材の欄は core.persons のもの（戦闘の写しは欄が少なくてもよい）。
#   context：{"in_battle": {id: true}, "leaders": {id: true}, "max_troops": Callable(person) -> int, "round": 手番の通し番号}
extends RefCounted

const Lib := preload("res://scripts/lua_list_lib.gd")

const RESULT_LIMIT := 4096
# find_persons の表の欄（where・sort・limit は Lua 側で扱う）。
const FILTER_KEYS := ["ids", "faction", "base", "unit_type", "troop", "level_min", "level_max", "alive", "employed",
	"in_battle", "has_skill", "faction_leader", "acted"]
const LUA_SIDE_KEYS := ["where", "sort", "limit"]
const SORT_KEYS := ["level", "-level", "name", "id", "cost", "-cost"]
const GET_KEYS := ["id", "name", "faction", "base", "leader", "troop", "troops", "max_troops", "level", "exp",
	"battle_skill", "skills", "cost", "alive", "employed", "acted", "faction_leader", "merits", "trust", "money",
	"contract_months", "battle_bonuses", "in_battle"]
const SNAPSHOT_KEYS := ["id", "name", "faction", "base", "leader", "troop", "level", "battle_skill", "skills", "cost",
	"alive", "employed", "faction_leader", "acted", "battle_bonuses"]

# find_persons・person_get の Lua の本文（戦略・戦闘で共通。#1721 段階Q4 で戦略の Lua から移した）。
#   `local api, query_filter, query_sort, query_get, sort_order, warn = ...` で受け取り、api に2つの関数を足す。
#   query_filter(表) → ID の配列か誤りの文、query_sort(ID の配列, 文字) → 配列か誤りの文、
#   query_get(id, 欄) → {"ok", 値} か {"err", 文}、warn(文) → 警告（同じ文は呼ぶ側で1回にする）。
#   処理の順：表の欄で絞る（GDScript）→ where → sort → limit。結果は最大 RESULT_LIMIT 件。
const FIND_SOURCE := r"""
local api, query_filter, query_sort, query_get, sort_order, warn = ...
local type, next, error = type, next, error
local RESULT_LIMIT = 4096

function api.find_persons(spec)
    if type(spec) ~= "table" then error("find_persons には表 {...} を渡してください", 2) end
    local where, sort, limit = spec.where, spec.sort, spec.limit
    local plain = {}
    for k, v in next, spec do
        if k ~= "where" and k ~= "sort" and k ~= "limit" then plain[k] = v end
    end
    local ids = query_filter(plain)
    if type(ids) ~= "table" then error(ids, 2) end
    local n = #ids
    if where ~= nil then
        if type(where) ~= "function" then error("find_persons の where は関数で指定してください", 2) end
        local kept, m = {}, 0
        for i = 1, n do
            local id = ids[i]
            if where(id) then
                m = m + 1
                kept[m] = id
            end
        end
        ids, n = kept, m
    end
    if sort ~= nil and n > 0 then
        if type(sort) == "string" then
            ids = query_sort(ids, sort)
            if type(ids) ~= "table" then error(ids, 2) end
        elseif type(sort) == "function" then
            local keys = {}
            for i = 1, n do keys[i] = sort(ids[i]) end
            local ranks = sort_order(keys, false)
            if type(ranks) ~= "table" then error(ranks, 2) end
            if ranks[n] == nil or ranks[n + 1] ~= nil then
                error("find_persons の sort の関数は数か文字を返してください", 2)
            end
            local sorted = {}
            for i = 1, n do sorted[i] = ids[ranks[i]] end
            ids = sorted
        else
            error("find_persons の sort は文字か関数で指定してください", 2)
        end
    elseif sort ~= nil then
        -- 0件でも sort の値の違いは誤りにする
        if type(sort) == "string" then
            local checked = query_sort(ids, sort)
            if type(checked) ~= "table" then error(checked, 2) end
        elseif type(sort) ~= "function" then
            error("find_persons の sort は文字か関数で指定してください", 2)
        end
    end
    if limit ~= nil then
        if type(limit) ~= "number" or limit % 1 ~= 0 or limit < 1 or limit > RESULT_LIMIT then
            error("find_persons の limit は1〜4096の整数で指定してください", 2)
        end
        if limit < n then
            local head = {}
            for i = 1, limit do head[i] = ids[i] end
            ids, n = head, limit
        end
    end
    if n > RESULT_LIMIT then
        warn("find_persons の結果が4096件を越えたので、先頭の4096件だけにしました。")
        local head = {}
        for i = 1, RESULT_LIMIT do head[i] = ids[i] end
        ids = head
    end
    return ids
end

function api.person_get(id, key)
    if type(id) ~= "string" then error("person_get の id は人材 ID（文字）で指定してください", 2) end
    local r = query_get(id, key)
    if r[1] ~= "ok" then error(r[2], 2) end
    return r[2]
end
"""


# Lua の表は 1 から始まる番号の辞書で来ることがある。配列として読めれば配列を、読めなければ null を返す。
static func as_list(value: Variant) -> Variant:
	if value is Array:
		return value
	if value is Dictionary:
		var out: Array = []
		for i in range(1, value.size() + 1):
			if not value.has(i) and not value.has(float(i)):
				return null
			out.append(value[i] if value.has(i) else value[float(i)])
		return out
	return null


static func _strings(value: Variant) -> Variant:
	if value is String:
		return [value]
	var list: Variant = as_list(value)
	if list == null:
		return null
	for v: Variant in list:
		if not v is String:
			return null
	return list


static func _whole(value: Variant) -> bool:
	return (value is int) or (value is float and is_finite(value) and value == floorf(value))


static func known_field(key: Variant) -> bool:
	return key is String and GET_KEYS.has(key)


static func filter(persons: Array, spec: Dictionary, context: Dictionary) -> Variant:
	var sets := {}      # 欄 → 当てはまる文字の辞書
	var ranges := {}
	var flags := {}
	var alive_mode: Variant = true
	var skill := ""
	var has_skill := false
	var keys: Array = spec.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	for key: Variant in keys:
		var value: Variant = spec[key]
		if not key is String or (not FILTER_KEYS.has(key) and not LUA_SIDE_KEYS.has(key)):
			return "find_persons に知らない欄 %s があります" % str(key)
		if LUA_SIDE_KEYS.has(key):
			continue
		match key:
			"ids", "faction", "base", "unit_type", "troop":
				var list: Variant = _strings(value)
				if list == null:
					return "find_persons の %s は文字（または文字の配列）で指定してください" % key
				var set := {}
				for s: String in list:
					set[s] = true
				sets[key] = set
			"level_min", "level_max":
				if not _whole(value):
					return "find_persons の %s は整数で指定してください" % key
				ranges[key] = int(value)
			"alive":
				if not (value is bool or (value is String and value == "any")):
					return "find_persons の alive は true・false・\"any\" のどれかで指定してください"
				alive_mode = value
			"has_skill":
				if not value is String:
					return "find_persons の has_skill は技の ID（文字）で指定してください"
				skill = value
				has_skill = true
			_:
				if not value is bool:
					return "find_persons の %s は true か false で指定してください" % key
				flags[key] = value
	var in_battle: Dictionary = context.get("in_battle", {})
	var leaders: Dictionary = context.get("leaders", {})
	var out: Array = []
	for p: Dictionary in persons:
		var id: String = String(p.get("id", ""))
		if sets.has("ids") and not sets["ids"].has(id):
			continue
		if sets.has("faction") and not sets["faction"].has(String(p.get("faction", ""))):
			continue
		if sets.has("base") and not sets["base"].has(String(p.get("base", ""))):
			continue
		if sets.has("unit_type") and not sets["unit_type"].has(String(p.get("leader", ""))):
			continue
		if sets.has("troop") and not sets["troop"].has(String(p.get("troop", ""))):
			continue
		var level := int(p.get("level", 1))
		if ranges.has("level_min") and level < ranges["level_min"]:
			continue
		if ranges.has("level_max") and level > ranges["level_max"]:
			continue
		var alive := bool(p.get("alive", true))
		if alive_mode is bool and alive != alive_mode:
			continue
		if flags.has("employed") and _employed(p) != flags["employed"]:
			continue
		if flags.has("in_battle") and in_battle.has(id) != flags["in_battle"]:
			continue
		if flags.has("faction_leader") and _is_leader(p, leaders) != flags["faction_leader"]:
			continue
		if flags.has("acted") and bool(p.get("acted", false)) != flags["acted"]:
			continue
		if has_skill and not _has_skill(p, skill):
			continue
		out.append(id)
	return out


static func _employed(p: Dictionary) -> bool:
	return bool(p["employed"]) if p.has("employed") else String(p.get("faction", "")) != ""


static func _is_leader(p: Dictionary, leaders: Dictionary) -> bool:
	return bool(p["faction_leader"]) if p.has("faction_leader") else leaders.has(String(p.get("id", "")))


static func _has_skill(p: Dictionary, skill: String) -> bool:
	if skill.is_empty():
		return false
	if String(p.get("battle_skill", "")) == skill:
		return true
	for key: String in ["skills", "battle_passives"]:
		var list: Variant = p.get(key, [])
		if list is Array and list.has(skill):
			return true
	return false


# sort の文字で ids を安定に並べる。by_id は ID → 人材。知らない文字は String の誤り。ID が by_id に無ければ誤り。
static func sort_ids(ids: Array, key: String, by_id: Dictionary) -> Variant:
	if not SORT_KEYS.has(key):
		return "find_persons の sort は \"level\" \"-level\" \"name\" \"id\" \"cost\" \"-cost\" か関数で指定してください"
	var descending := key.begins_with("-")
	var field := key.trim_prefix("-")
	var keys: Array = []
	for id: String in ids:
		var p: Dictionary = by_id.get(id, {})
		match field:
			"level": keys.append(int(p.get("level", 1)))
			"name": keys.append(String(p.get("name", "")))
			"id": keys.append(id)
			_: keys.append(int(p.get("cost", 0)))
	var ranks: Variant = Lib.sort_order(keys, descending)
	if not ranks is Array:
		return str(ranks)
	var out: Array = []
	for r: int in ranks:
		out.append(ids[r - 1])
	return out


# 値を読む。表・配列は写しを返す。知らない欄は null（先に known_field で確かめる）。
static func read(person: Dictionary, key: String, context: Dictionary) -> Variant:
	var id := String(person.get("id", ""))
	match key:
		"id": return id
		"name": return String(person.get("name", ""))
		"faction": return String(person.get("faction", ""))
		"base": return String(person.get("base", ""))
		"leader": return String(person.get("leader", ""))
		"troop": return String(person.get("troop", ""))
		"troops": return int(person.get("troops", 0))
		"max_troops":
			var f: Variant = context.get("max_troops")
			return int(f.call(person)) if f is Callable and f.is_valid() else 0
		"level": return int(person.get("level", 1))
		"exp": return int(person.get("exp", 0))
		"battle_skill": return String(person.get("battle_skill", ""))
		"skills":
			var skills: Variant = person.get("skills", [])
			return (skills as Array).duplicate(true) if skills is Array else []
		"cost": return int(person.get("cost", 0))
		"alive": return bool(person.get("alive", true))
		"employed": return _employed(person)
		"acted": return bool(person.get("acted", false))
		"faction_leader": return _is_leader(person, context.get("leaders", {}))
		"merits": return int(person.get("merits", 0))
		"trust": return int(person.get("trust", 0))
		"money": return int(person.get("money", 0))
		"contract_months":
			var contract: Variant = person.get("mercenary_contract")
			if contract is Dictionary and contract.get("employer") == person.get("faction", ""):
				var expires: Variant = contract.get("expires_round")
				if expires is int or expires is float:
					return maxi(0, int(expires) - int(context.get("round", 0)))
			return 0
		"battle_bonuses":
			var bonuses: Variant = person.get("battle_bonuses", {})
			return (bonuses as Dictionary).duplicate(true) if bonuses is Dictionary else {}
		"in_battle": return (context.get("in_battle", {}) as Dictionary).has(id)
	return null


# 戦闘へ渡す写し。core.person_order の順で全人材。欄は SNAPSHOT_KEYS（深い写し）。
static func snapshot(core: Variant) -> Array:
	var leaders := {}
	for f: Dictionary in core.factions:
		var leader := String(f.get("leader_person", ""))
		if not leader.is_empty():
			leaders[leader] = true
	var out: Array = []
	for id: String in core.person_order:
		var p: Dictionary = core.persons[id]
		var row := {}
		for key: String in SNAPSHOT_KEYS:
			row[key] = read(p, key, {"leaders": leaders})
		out.append(row)
	return out


# 人材を呼ぶ技（写し。BATTLE-SUMMON-SKILLS §2.2、段階 S3）の型を作るために足す欄。
#   equipment は装備の ID ではなく、作品の装備の表で引いた後の定義の配列（戦闘は装備の表を持たないため）。
const COPY_KEYS := ["growth", "growth_pct", "growth_max", "equipment", "leader_motion", "battle_passives"]


# この戦闘に人材を呼ぶ技か summon_person を書いた Lua があるか（無ければ写しの欄を足さない。§2.2）。
#   技の summon.persons と、技・状態の本文に summon_person の文字があるかで見る。
static func needs_copies(skills: Variant, effects: Variant = {}) -> bool:
	for table: Variant in [skills, effects]:
		if not table is Dictionary:
			continue
		for id: Variant in table:
			var entry: Variant = table[id]
			if entry is Dictionary and entry.get("summon") is Dictionary and entry.summon.has("persons"):
				return true
			if JSON.stringify(entry).contains("summon_person"):
				return true
	return false


# 写しの行に COPY_KEYS の欄を足す（行は snapshot の順と同じ）。gear は人材 ID → 装備の定義の配列。
static func add_copy_fields(rows: Array, core: Variant, gear: Dictionary) -> void:
	for row: Dictionary in rows:
		var p: Variant = core.persons.get(row.id)
		if not p is Dictionary:
			continue
		for key: String in ["growth", "growth_pct", "growth_max"]:
			if p.get(key) is Dictionary and not (p[key] as Dictionary).is_empty():
				row[key] = (p[key] as Dictionary).duplicate(true)
		var equipped: Variant = gear.get(row.id, [])
		if equipped is Array and not equipped.is_empty():
			row["equipment"] = (equipped as Array).duplicate(true)
		if p.get("leader_motion") is String and not String(p.leader_motion).is_empty():
			row["leader_motion"] = p.leader_motion
		if p.get("battle_passives") is Array and not (p.battle_passives as Array).is_empty():
			row["battle_passives"] = (p.battle_passives as Array).duplicate()


# 戦闘で受け取った写しを確かめる（#1721 段階Q4）。正しければ行の深い写しの配列、壊れていれば誤りの文。
#   各行は辞書で id は空でない文字、ID は重ならない。SNAPSHOT_KEYS の欄はあれば型が合うこと（無い欄・知らない欄は許す）。
static func check_snapshot(value: Variant) -> Variant:
	if not value is Array:
		return "写しが配列ではありません"
	var seen := {}
	var rows: Array = []
	for row: Variant in value:
		if not row is Dictionary:
			return "写しの行が表ではありません"
		var id: Variant = row.get("id")
		if not id is String or id.is_empty():
			return "写しの行に人材 ID がありません"
		if seen.has(id):
			return "写しの人材 ID %s が重なっています" % id
		seen[id] = true
		for key: String in SNAPSHOT_KEYS + COPY_KEYS:
			if row.has(key) and not _snapshot_type_ok(key, row[key]):
				return "写しの %s の %s の型が違います" % [id, key]
		rows.append((row as Dictionary).duplicate(true))
	return rows


static func _snapshot_type_ok(key: String, value: Variant) -> bool:
	match key:
		"level", "cost":
			return _whole(value)
		"alive", "employed", "faction_leader", "acted":
			return value is bool
		"skills":
			return _strings(value) != null and not value is String
		"battle_bonuses", "growth", "growth_pct", "growth_max":
			return value is Dictionary
		"equipment":
			return value is Array and (value as Array).all(func(item: Variant) -> bool: return item is Dictionary)
		"battle_passives":
			return value is Array and (value as Array).all(func(item: Variant) -> bool: return item is String)
	return value is String
