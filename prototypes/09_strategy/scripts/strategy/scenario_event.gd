# 台本の再生、クリック待ち、条件、戦闘の結果を一つの遷移として扱う。
extends RefCounted

const BLANK_CHARS := [0x20, 0x09, 0x0A, 0x0D, 0x0B, 0x0C, 0xA0, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200A, 0x200B, 0x200C, 0x200D, 0x2028, 0x2029, 0x202F, 0x205F, 0x2060, 0x3000, 0xFEFF]
const Core := preload("core.gd")
const Equipment := preload("scenario_equipment.gd")
const Cuts := preload("cutscene_sample.gd")
const NODE_KINDS := {"shot": "演出", "dialogue": "会話", "choice": "選択肢", "branch": "Lua条件",
	"lua_effect": "Lua変更", "battle": "戦闘", "end": "結末"}
const LUA_SOURCE_LIMIT := 65536
const BATTLE_OBJECTIVE_LENGTH := 64
const EVALUATE := r"""
local source, faction, chosen, result, base_owners, person_bases, current_year, current_month, current_season, withdrew, timed_out, effect, faction_relations, timed_truce_months, balances, hire_rules, active_factions, person_factions, contract_months, road_status, battlefield_variants, base_incomes, garrison_capacities, garrison_counts, fortification_values, person_units, person_economy_facts, person_battle_skills, person_battle_stats, battle_bonus_fields, person_levels, base_visibility, chapter_hidden, chapter_values, battle_signals, retreat_route_status, battle_people, more_facts = ...
-- 後から足す値は more_facts の表にまとめる（#1112）。表の中の表の中の表は渡すと落ちるので、技の持ち方は
--   「人材ID .. "\t" .. 技ID」をキーにした1段の表 person_skill_sets にする。
local choice_results, person_skill_sets = more_facts.choice_results, more_facts.person_skill_sets
local env = {
    faction_id = function() return faction end,
    choice_value = function() return chosen end,
    choice_result = function(name) return choice_results[name] end,
    battle_result = function() return result end,
    battle_withdrew = function() return withdrew end,
    battle_timed_out = function() return timed_out end,
    battle_signal = function(id) return type(id) == "string" and battle_signals[id] == true end,
    battle_person_state = function(id)
        if type(id) ~= "string" or id == "" then return "absent" end
        local state = battle_people[id]
        if state == "alive" or state == "defeated" or state == "withdrawn" then return state end
        return "absent"
    end,
    base_owner = function(id) return base_owners[id] end,
    base_is_visible = function(id) return base_visibility[id] end,
    chapter_value = function(id) return chapter_values[id] end,
    base_income = function(id) return base_incomes[id] end,
    base_fortification = function(id) return fortification_values[id] end,
    garrison_capacity = function(id) return garrison_capacities[id] end,
    garrison_count = function(id) return garrison_counts[id] end,
    battlefield_variant = function(id) return battlefield_variants[id] end,
    person_base = function(id) return person_bases[id] end,
    person_unit = function(id) return person_units[id] end,
    person_battle_skill = function(id) return person_battle_skills[id] end,
    person_has_skill = function(id, skill)
        return type(id) == "string" and type(skill) == "string" and person_skill_sets[id .. "\t" .. skill] == true
    end,
    person_level = function(id) return person_levels[id] end,
    person_battle_bonus = function(id, stat)
        local stats = person_battle_stats[id]
        if stats == nil or battle_bonus_fields[stat] == nil then return nil end
        return stats[stat] or 0
    end,
    person_money = function(id) return person_economy_facts.money[id] end,
    person_merits = function(id) return person_economy_facts.merits[id] end,
    person_trust = function(id) return person_economy_facts.trust[id] end,
    road_is_open = function(from, to)
        local routes = road_status[from]
        if routes then return routes[to] end
    end,
    retreat_route_exists = function(from, to)
        if type(from) ~= "string" or type(to) ~= "string" then return false end
        local routes = retreat_route_status[from]
        return routes ~= nil and routes[to] == true
    end,
    person_faction = function(id) return person_factions[id] end,
    mercenary_contract_months = function(id) return contract_months[id] end,
    year = function() return current_year end,
    month = function() return current_month end,
    season_id = function() return current_season end,
    faction_relation = function(first, second)
        local relations = faction_relations[first]
        if not relations or not faction_relations[second] then return nil end
        if first == second then return "same" end
        return relations[second] or "hostile"
    end,
    faction_is_active = function(id) return active_factions[id] end,
    faction_money = function(id) return balances[id] end,
    faction_hire_rule = function(id, unit)
        if balances[id] == nil then return nil end
        local rules = hire_rules[id]
        return rules and rules[unit] or "standard"
    end,
    truce_months_remaining = function(from, to)
        if not faction_relations[from] or not faction_relations[to] then return nil end
        local stops = timed_truce_months[from]
        return stops and stops[to] or 0
    end
}
local roads = {}
local road_access = {}
local retreat_route_changes = {}
local towns = {}
local battlefields = {}
local faction_changes = {}
local fortress_changes = {}
local relations = {}
local timed_truces = {}
local economy = {}
local person_economy = {}
local person_forms = {}
local person_skill_changes = {}
local person_level_changes = {}
local chapter_value_changes = {}
local person_battle_bonuses = {}
local base_economy = {}
local garrisons = {}
local fortifications = {}
local contracts = {}
if effect then
    env.set_person_level = function(id, amount)
        if type(id) ~= "string" or type(amount) ~= "number" then
            error("人材IDとレベルを指定してください", 2)
        end
        person_level_changes[#person_level_changes + 1] = {id, amount}
        if person_levels[id] ~= nil then person_levels[id] = amount end
    end
    env.set_person_battle_bonus = function(id, stat, amount)
        if type(id) ~= "string" or type(stat) ~= "string" or type(amount) ~= "number" then
            error("人材ID、能力名、数値の補正を指定してください", 2)
        end
        person_battle_bonuses[#person_battle_bonuses + 1] = {id, stat, amount}
        local stats = person_battle_stats[id]
        if stats ~= nil and battle_bonus_fields[stat] ~= nil then
            stats[stat] = amount
        end
    end
    env.set_person_combat_form = function(id, unit, skill)
        if type(id) ~= "string" or type(unit) ~= "string" or (skill ~= nil and type(skill) ~= "string") then
            error("人材ID、兵種ID、必要なら戦闘の技IDを指定してください", 2)
        end
        person_forms[#person_forms + 1] = {id, unit, skill ~= nil, skill or ""}
        if person_units[id] ~= nil then
            person_units[id] = unit
            if skill ~= nil then
                -- 前の1つ目の技は持っていない扱いにする（#2834 B）。ただし本体は昇格を先、覚えるを後に当てるので、
                -- この Lua で前の技を覚えさせていれば、ほかの技として残る。
                -- shortcut: 前の場面（別の lua_effect）で覚えさせた分はここでは見えない。直後の条件の表では正しく残る。
                local old = person_battle_skills[id]
                local kept = false
                for _, row in ipairs(person_skill_changes) do
                    if row[1] == id and row[2] == old then kept = row[3] end
                end
                if old ~= nil and old ~= "" and old ~= skill and not kept then person_skill_sets[id .. "\t" .. old] = nil end
                person_battle_skills[id] = skill
                if skill ~= "" then person_skill_sets[id .. "\t" .. skill] = true end
            end
        end
    end
    local function change_skill(id, skill, learn, name)
        if type(id) ~= "string" or type(skill) ~= "string" or skill == "" then
            error(name .. " には人材IDと技IDを指定してください", 3)
        end
        person_skill_changes[#person_skill_changes + 1] = {id, skill, learn}
        if person_battle_skills[id] ~= nil then
            if learn then
                person_skill_sets[id .. "\t" .. skill] = true
            elseif person_battle_skills[id] ~= skill then
                person_skill_sets[id .. "\t" .. skill] = nil
            end
        end
    end
    env.learn_person_skill = function(id, skill) change_skill(id, skill, true, "learn_person_skill") end
    env.forget_person_skill = function(id, skill) change_skill(id, skill, false, "forget_person_skill") end
    env.set_mercenary_contract = function(person, employer, months)
        if type(person) ~= "string" or type(employer) ~= "string" or type(months) ~= "number" then
            error("set_mercenary_contract には人材ID、雇い主の勢力ID、月数を指定してください", 2)
        end
        contracts[#contracts + 1] = {person, employer, months}
    end
    local function change_money(kind, id, amount)
        if type(id) ~= "string" or type(amount) ~= "number" then
            error("勢力IDと整数の資金を指定してください", 3)
        end
        economy[#economy + 1] = {kind, id, amount}
    end
    local function change_person_value(field, kind, id, amount)
        if type(id) ~= "string" or type(amount) ~= "number" or amount % 1 ~= 0 then
            error("人材IDと整数の値を指定してください", 3)
        end
        person_economy[#person_economy + 1] = {kind, id, amount, field}
        local values = person_economy_facts[field]
        local before = values[id]
        if before ~= nil then
            local after = kind == "add" and before + amount or amount
            if field ~= "money" and after < 0 then after = 0 end
            values[id] = after
        end
    end
    env.set_person_money = function(id, amount) change_person_value("money", "set", id, amount) end
    env.add_person_money = function(id, amount) change_person_value("money", "add", id, amount) end
    env.add_person_merits = function(id, amount) change_person_value("merits", "add", id, amount) end
    env.add_person_trust = function(id, amount) change_person_value("trust", "add", id, amount) end
    local function change_income(kind, id, amount)
        if type(id) ~= "string" or type(amount) ~= "number" or amount % 1 ~= 0 then
            error("拠点の収入は拠点IDと整数の金額で指定してください", 3)
        end
        base_economy[#base_economy + 1] = {kind, id, amount}
    end
    env.set_base_income = function(id, amount) change_income("set_income", id, amount) end
    env.add_base_income = function(id, amount) change_income("add_income", id, amount) end
    env.set_base_fortification = function(id, percent)
        if type(id) ~= "string" or type(percent) ~= "number" or percent % 1 ~= 0 then
            error("set_base_fortification には拠点IDと整数の耐久割合を指定してください", 2)
        end
        fortifications[#fortifications + 1] = {id, percent}
    end
    env.set_garrison_capacity = function(id, limit)
        if type(id) ~= "string" or type(limit) ~= "number" or limit % 1 ~= 0 then
            error("set_garrison_capacity には拠点IDと整数の駐留上限を指定してください", 2)
        end
        garrisons[#garrisons + 1] = {id, limit}
    end
    env.set_faction_money = function(id, amount) change_money("set_money", id, amount) end
    env.add_faction_money = function(id, amount) change_money("add_money", id, amount) end
    env.set_faction_hire_rule = function(id, unit, mode)
        if type(id) ~= "string" or type(unit) ~= "string" or type(mode) ~= "string" then
            error("勢力ID、兵種ID、雇用条件を文字で指定してください", 2)
        end
        economy[#economy + 1] = {"hire", id, unit, mode}
    end
    env.set_timed_truce = function(from, to, months, one_way)
        if type(from) ~= "string" or type(to) ~= "string" or type(months) ~= "number" or
            (one_way ~= nil and type(one_way) ~= "boolean") then
            error("set_timed_truce には勢力IDを二つ、月数、必要なら片方向を指定してください", 2)
        end
        timed_truces[#timed_truces + 1] = {from, to, months, one_way == true}
    end
    env.set_faction_relation = function(first, second, relation)
        if type(first) ~= "string" or type(second) ~= "string" or type(relation) ~= "string" then
            error("set_faction_relation には勢力IDを二つと関係の名前を指定してください", 2)
        end
        relations[#relations + 1] = {first, second, relation}
    end
    env.open_road = function(from, to)
        if type(from) ~= "string" or type(to) ~= "string" then
            error("open_road には道の両端の拠点IDを文字で指定してください", 2)
        end
        roads[#roads + 1] = {from, to}
        road_access[#road_access + 1] = {from, to, true}
    end
    env.add_road = function(from, to)
        if type(from) ~= "string" or type(to) ~= "string" then
            error("add_road には道の両端の拠点IDを文字で指定してください", 2)
        end
        road_access[#road_access + 1] = {from, to, "create"}
    end
    env.set_road_open = function(from, to, open)
        if type(from) ~= "string" or type(to) ~= "string" or type(open) ~= "boolean" then
            error("set_road_open には道の両端の拠点IDと true または false を指定してください", 2)
        end
        road_access[#road_access + 1] = {from, to, open}
    end
    env.set_retreat_route = function(from, to, enabled)
        if type(from) ~= "string" or type(to) ~= "string" or type(enabled) ~= "boolean" then
            error("set_retreat_route には出発・到着の拠点IDと true または false を指定してください", 2)
        end
        retreat_route_changes[#retreat_route_changes + 1] = {from, to, enabled}
        local routes = retreat_route_status[from] or {}
        routes[to] = enabled
        retreat_route_status[from] = routes
    end
    env.set_battlefield = function(base, variant)
        if type(base) ~= "string" or type(variant) ~= "string" then
            error("set_battlefield には拠点IDと戦場IDを文字で指定してください", 2)
        end
        battlefields[#battlefields + 1] = {base, variant}
    end
    env.redevelop_town = function(id, name, appearance)
        if type(id) ~= "string" or type(name) ~= "string" or type(appearance) ~= "string" then
            error("redevelop_town には拠点ID、表示名、外観を文字で指定してください", 2)
        end
        towns[#towns + 1] = {id, name, appearance}
    end
    env.merge_factions = function(survivor, absorbed)
        if type(survivor) ~= "string" or type(absorbed) ~= "string" then
            error("merge_factions には存続する勢力と併合される勢力のIDを指定してください", 2)
        end
        faction_changes[#faction_changes + 1] = {"union", survivor, absorbed}
    end
    env.activate_faction = function(faction_id, capital_id)
        if type(faction_id) ~= "string" or type(capital_id) ~= "string" then
            error("activate_faction には勢力と本拠地のIDを文字で指定してください", 2)
        end
        faction_changes[#faction_changes + 1] = {"activate", faction_id, capital_id}
    end
    env.set_faction_leader = function(faction_id, person_id)
        if type(faction_id) ~= "string" or type(person_id) ~= "string" then
            error("set_faction_leader には勢力と人材のIDを文字で指定してください", 2)
        end
        faction_changes[#faction_changes + 1] = {"leader", faction_id, person_id}
    end
    local function transfer(kind, id, from, to)
        if type(id) ~= "string" or type(from) ~= "string" or type(to) ~= "string" then
            error("移管する対象、移管元、移管先のIDを文字で指定してください", 3)
        end
        faction_changes[#faction_changes + 1] = {kind, id, from, to}
    end
    env.transfer_base = function(id, from, to) transfer("base", id, from, to) end
    env.transfer_person = function(id, from, to) transfer("person", id, from, to) end
    env.reveal_fortress = function(castle, approach)
        if type(castle) ~= "string" or type(approach) ~= "string" then
            error("reveal_fortress には城と攻め口のIDを文字で指定してください", 2)
        end
        fortress_changes[#fortress_changes + 1] = {"reveal", castle, approach}
        if base_visibility[castle] ~= nil and not chapter_hidden[castle] then base_visibility[castle] = true end
    end
    env.set_chapter_value = function(id, value)
        local kind = type(value)
        if type(id) ~= "string" or (kind ~= "string" and kind ~= "boolean" and kind ~= "number") then
            error("set_chapter_value には記録の名前と真偽値・整数・文字列を指定してください", 2)
        end
        chapter_value_changes[#chapter_value_changes + 1] = {"set", id, value}
        chapter_values[id] = value
    end
    env.clear_chapter_value = function(id)
        if type(id) ~= "string" then error("clear_chapter_value には記録の名前を指定してください", 2) end
        chapter_value_changes[#chapter_value_changes + 1] = {"clear", id}
        chapter_values[id] = nil
    end
    env.set_base_visible = function(id, visible)
        if type(id) ~= "string" or type(visible) ~= "boolean" then
            error("set_base_visible には拠点IDと true または false を指定してください", 2)
        end
        if base_visibility[id] == nil then error("拠点が見つかりません: " .. id, 2) end
        fortress_changes[#fortress_changes + 1] = {visible and "show" or "hide", id, ""}
        chapter_hidden[id] = not visible
        base_visibility[id] = visible
    end
    env.move_person = function(id, from, to)
        if type(id) ~= "string" or type(from) ~= "string" or type(to) ~= "string" then
            error("move_person には人材・配置元・配置先のIDを文字で指定してください", 2)
        end
        fortress_changes[#fortress_changes + 1] = {"move", id, from, to}
    end
end
local script, problem = load(source, effect and "@scenario_effect" or "@scenario_condition", "t", env)
if not script then return problem end
local limit = debug.sethook
limit(function() error("Luaの命令数が多すぎます") end, "", 10000)
local ok, condition = pcall(script)
limit()
if not ok then return tostring(condition) end
if effect then
    return {
        roads = roads, road_access = road_access, retreat_route_changes = retreat_route_changes, towns = towns, battlefields = battlefields,
        faction_changes = faction_changes, fortress_changes = fortress_changes,
        relations = relations, timed_truces = timed_truces, economy = economy, person_economy = person_economy,
        person_forms = person_forms, person_skill_changes = person_skill_changes, person_battle_bonuses = person_battle_bonuses,
        person_level_changes = person_level_changes, chapter_value_changes = chapter_value_changes, base_economy = base_economy,
        garrisons = garrisons, fortifications = fortifications, contracts = contracts
    }
end
if type(condition) ~= "boolean" then return "条件は true または false を返してください" end
return condition
"""

var current_id := ""
var problem := ""
var context := {}
var world_state: Callable
var apply_world_changes: Callable
var open_roads: Callable
var _nodes := {}


# 一行の旧会話も、表示や編集では同じ形で扱う。
static func dialogue_lines(node: Dictionary) -> Array:
	if node.get("lines") is Array and not node.lines.is_empty():
		return node.lines
	return [{"speaker": node.get("speaker", ""), "text": node.get("text", "")}]


static func dialogue_person(line: Dictionary, project: Dictionary) -> Dictionary:
	var id: Variant = line.get("person", "")
	var people: Variant = project.get("persons", [])
	if id is String and not id.is_empty() and people is Array:
		for person: Variant in people:
			if person is Dictionary and person.get("id") == id:
				return person
	return {}


# #1248：半角・全角の空白、タブ、改行、見えない空白だけの文字は「空」とみなす。元の文字列は書き換えない。
static func is_blank_label(text: Variant) -> bool:
	# #1249：数値など文字でない値は String() で変換できず止まるので、空とはみなさない（形式の誤りは validate が知らせる）。
	if not text is String and not text is StringName:
		return false
	for ch in String(text):
		if ch.unicode_at(0) not in BLANK_CHARS:
			return false
	return true


# #1223：プレイヤーに見せる文字が空（空白だけも含む）の選択肢を [場面ID, 何行目(1から)] で返す。
# 下書きとして保存・読み込みはできるように validate では止めず、検査・下見・遊ぶ画面で使う。
static func empty_choice_rows(document: Variant) -> Array:
	var rows: Array = []
	if not document is Dictionary or not document.get("nodes") is Array:
		return rows
	for node: Variant in document.nodes:
		if not node is Dictionary or node.get("kind") != "choice" or not node.get("options") is Array:
			continue
		for i in node.options.size():
			var option: Variant = node.options[i]
			if option is Dictionary and is_blank_label(option.get("label", "")):
				rows.append([String(node.get("id", "")), i + 1])
	return rows


static func validate(document: Variant, allow_missing_choice_destinations := false,
		allow_damaged_particle_images := false) -> String:
	if not document is Dictionary or not document.get("start") is String or not document.get("nodes") is Array:
		return "イベントの開始点と場面を指定してください。"
	var trigger: Variant = document.get("trigger_lua", "")
	if not trigger is String or trigger.to_utf8_buffer().size() > LUA_SOURCE_LIMIT:
		return "イベントのきっかけのLuaを確認してください（64 KiBまで）。"
	if not Core.valid_automatic_event_priority(document.get("trigger_priority", 0)):
		return "イベントのきっかけの優先度は -1000〜1000 の整数で指定してください。"
	var ids := {}
	for node in document.nodes:
		if not node is Dictionary or not node.get("id") is String or node.id.is_empty() or ids.has(node.id):
			return "場面のIDが空か重複しています。"
		if not NODE_KINDS.has(node.get("kind")):
			return "場面「%s」の種類を確認してください。" % node.id
		ids[node.id] = true
	if not ids.has(document.start):
		return "開始する場面が見つかりません。"
	for node: Dictionary in document.nodes:
		var links: Array = []
		match node.kind:
			"shot":
				var invalid := Cuts.validate(node.get("shot"), allow_damaged_particle_images)
				if not invalid.is_empty():
					return invalid
				links.append(node.get("next"))
			"dialogue":
				if node.has("lines"):
					if not node.lines is Array or node.lines.is_empty():
						return "会話の台詞を1行以上指定してください。"
					for line: Variant in node.lines:
						if not line is Dictionary or not line.get("speaker") is String \
								or not line.get("text") is String or not line.get("person", "") is String:
							return "会話の話し手、人材ID、台詞を確認してください。"
						if not line.get("expression", "") is String or line.get("portrait_side", "left") not in ["left", "right"]:
							return "会話の表情と顔の絵の位置を確認してください。"
						if not line.get("voice", "") is String:
							return "会話の音声ファイルを確認してください。"
				elif not node.get("text") is String or not node.get("speaker", "") is String:
					return "会話の名前と文章を確認してください。"
				links.append(node.get("next"))
			"choice":
				if not node.get("text") is String or not node.get("options") is Array or node.options.is_empty():
					return "選択肢を1つ以上指定してください。"
				for option in node.options:
					if not option is Dictionary or not option.get("value") is String or not option.get("label") is String:
						return "選択肢の文字と値を確認してください。"
					links.append(option.get("next"))
			"branch":
				if not node.get("lua") is String or node.lua.to_utf8_buffer().size() > LUA_SOURCE_LIMIT:
					return "条件のLuaを確認してください（64 KiBまで）。"
				links = [node.get("yes"), node.get("no")]
			"lua_effect":
				if not node.get("lua") is String or node.lua.to_utf8_buffer().size() > LUA_SOURCE_LIMIT:
					return "変更のLuaを確認してください（64 KiBまで）。"
				links.append(node.get("next"))
			"battle":
				if not node.get("base") is String or node.base.is_empty():
					return "戦闘の拠点を指定してください。"
				var objective: Variant = node.get("objective", "")
				if not objective is String or objective.length() > BATTLE_OBJECTIVE_LENGTH or "\n" in objective or "\r" in objective:
					return "場面「%s」の目標は1行、%d文字以内で入力してください。" % [node.id, BATTLE_OBJECTIVE_LENGTH]
				links = [node.get("win"), node.get("lose")]
				if node.has("retreat"):
					links.append(node.retreat)
				if node.has("timeout"):
					links.append(node.timeout)
			"end":
				if not node.get("text", "") is String:
					return "結末の文章を確認してください。"
				if not node.get("next_event", "") is String:
					return "結末「%s」の次の章を確認してください。" % node.id
		for link: Variant in links:
			# 制作で開き直すときだけ、選択肢の行き先IDを残して選び直せるようにする。
			if not link is String or (not ids.has(link) and not (allow_missing_choice_destinations \
					and node.kind == "choice" and not link.strip_edges().is_empty())):
				return "場面「%s」からつながる場面が見つかりません。" % node.id
	return ""


func start(document: Dictionary, facts: Dictionary = {}) -> bool:
	problem = validate(document)
	_nodes.clear()
	current_id = ""
	context = facts.duplicate(true)
	if not problem.is_empty():
		return false
	for node: Dictionary in document.nodes:
		_nodes[node.id] = node
	return _go(document.start)


func resume(document: Dictionary, state: Dictionary) -> bool:
	problem = validate(document)
	_nodes.clear()
	current_id = ""
	context = state.get("context", {}).duplicate(true)
	if not problem.is_empty():
		return false
	for node: Dictionary in document.nodes:
		_nodes[node.id] = node
	var previous: Variant = state.get("node")
	if not previous is String or not _nodes.has(previous):
		problem = "前に止めた場面を読み込めませんでした。"
		return false
	return _go(previous)


func current() -> Dictionary:
	return _nodes.get(current_id, {})


# 結末で決めた次章には、選択肢と直前の戦闘結果も渡す。
func chapter_exit(document: Dictionary) -> Dictionary:
	var node := current()
	if not problem.is_empty() or node.get("kind") != "end":
		return {}
	if node.has("next_event"):
		return {"event": node.next_event, "facts": context.duplicate(true)}
	return {"event": document.get("next_event", ""), "facts": {}}


func next() -> bool:
	var node := current()
	if not problem.is_empty() or node.get("kind", "") not in ["shot", "dialogue"]:
		return false
	return _go(node.next)


func choose(index: int) -> bool:
	var node := current()
	if not problem.is_empty() or node.get("kind", "") != "choice" or index < 0 or index >= node.options.size():
		return false
	var option: Dictionary = node.options[index]
	context["choice"] = option.value
	return _go(option.next)


# 時間切れと手動撤退の専用の行き先を使う。未指定なら勝敗の場面へ進む。
func resolve_battle(won: bool, withdrew := false, timed_out := false, signals: Array = [], people: Dictionary = {}) -> bool:
	var node := current()
	if not problem.is_empty() or node.get("kind", "") != "battle":
		return false
	var manual := withdrew and not timed_out
	var won_battle := won and not manual
	context["battle"] = "win" if won_battle else "lose"
	if signals.is_empty():
		context.erase("battle_signals")
	else:
		context["battle_signals"] = signals.duplicate()
	if people.is_empty():
		context.erase("battle_people")
	else:
		context["battle_people"] = people.duplicate()
	if manual:
		context["battle_withdrawn"] = true
	else:
		context.erase("battle_withdrawn")
	if timed_out:
		context["battle_timed_out"] = true
	else:
		context.erase("battle_timed_out")
	if timed_out and node.has("timeout"):
		return _go(node.timeout)
	if manual and node.has("retreat"):
		return _go(node.retreat)
	return _go(node.win if won_battle else node.lose)


func _go(id: String) -> bool:
	var visited := {}
	var changes := {
		"roads": [], "road_access": [], "retreat_route_changes": [], "towns": [], "battlefields": [],
		"faction_changes": [], "fortress_changes": [], "relations": [], "timed_truces": [],
		"economy": [], "person_economy": [], "person_forms": [], "person_skill_changes": [], "person_battle_bonuses": [], "person_level_changes": [], "chapter_value_changes": [], "base_economy": [], "garrisons": [], "fortifications": [], "contracts": [],
	}
	var effect_id := ""
	var projected := {}
	while true:
		if visited.has(id):
			problem = "クリックを待たない場面どうしが輪になっています。"
			return false
		visited[id] = true
		current_id = id
		var node := current()
		if node.kind not in ["branch", "lua_effect"]:
			# 自動で進む場面をすべて通過した時点でまとめて反映する。
			if not changes.retreat_route_changes.is_empty() or not changes.road_access.is_empty() or not changes.towns.is_empty() or not changes.battlefields.is_empty() or not changes.faction_changes.is_empty() \
					or not changes.fortress_changes.is_empty() or not changes.relations.is_empty() \
					or not changes.timed_truces.is_empty() or not changes.economy.is_empty() or not changes.base_economy.is_empty() \
					or not changes.person_economy.is_empty() or not changes.person_forms.is_empty() or not changes.garrisons.is_empty() \
					or not changes.person_skill_changes.is_empty() \
					or not changes.fortifications.is_empty() or not changes.contracts.is_empty() \
					or not changes.person_battle_bonuses.is_empty() or not changes.person_level_changes.is_empty() \
					or not changes.chapter_value_changes.is_empty():
				problem = _apply_changes(changes)
				if not problem.is_empty():
					current_id = effect_id
			return problem.is_empty()
		var facts := context.duplicate()
		if world_state.is_valid():
			var world: Dictionary = world_state.call()
			facts["world"] = world if projected.is_empty() else world.merged(projected, true)
			if not changes.road_access.is_empty():
				var routes := _project_road_status(world, facts.world.get("base_visibility", {}), changes.road_access)
				facts.world = facts.world.merged({"road_status": routes}, true)
		if node.kind == "lua_effect":
			if effect_id.is_empty():
				effect_id = id
			var effect = _evaluate_lua(node.lua, facts, true)
			if effect is String:
				problem = "Lua変更「%s」: %s" % [id, effect]
				return false
			changes.roads.append_array(effect.roads)
			changes.road_access.append_array(effect.road_access)
			changes.retreat_route_changes.append_array(effect.retreat_route_changes)
			if world_state.is_valid() and not effect.retreat_route_changes.is_empty():
				var status: Dictionary = facts.world.get("retreat_route_status", {}).duplicate(true)
				for row: Array in effect.retreat_route_changes:
					status.get_or_add(row[0], {})[row[1]] = row[2]
				projected.retreat_route_status = status
			changes.towns.append_array(effect.towns)
			changes.battlefields.append_array(effect.battlefields)
			changes.faction_changes.append_array(effect.faction_changes)
			changes.fortress_changes.append_array(effect.fortress_changes)
			if world_state.is_valid() and not effect.fortress_changes.is_empty():
				var visibility: Dictionary = facts.world.get("base_visibility", {}).duplicate()
				var hidden: Dictionary = facts.world.get("chapter_hidden", {}).duplicate()
				for row: Array in effect.fortress_changes:
					if row[0] == "reveal" and not hidden.get(row[1], false):
						visibility[row[1]] = true
					elif row[0] in ["show", "hide"]:
						visibility[row[1]] = row[0] == "show"
						hidden[row[1]] = row[0] == "hide"
				projected.base_visibility = visibility
				projected.chapter_hidden = hidden
			changes.relations.append_array(effect.relations)
			changes.timed_truces.append_array(effect.timed_truces)
			changes.economy.append_array(effect.economy)
			if not effect.person_economy.is_empty():
				changes.person_economy.append_array(effect.person_economy)
				if world_state.is_valid():
					projected.person_economy_facts = facts.world.get("person_economy_facts", {}).duplicate(true)
					problem = Core.project_person_economy(projected.person_economy_facts, effect.person_economy)
					if not problem.is_empty():
						current_id = effect_id
						return false
			if not effect.chapter_value_changes.is_empty():
				changes.chapter_value_changes.append_array(effect.chapter_value_changes)
				if world_state.is_valid():
					projected.chapter_values = facts.world.get("chapter_values", {}).duplicate()
					problem = Core.project_chapter_values(projected.chapter_values, effect.chapter_value_changes)
					if not problem.is_empty():
						current_id = effect_id
						return false
			if not effect.person_level_changes.is_empty():
				changes.person_level_changes.append_array(effect.person_level_changes)
				if world_state.is_valid():
					projected.person_levels = facts.world.get("person_levels", {}).duplicate()
					problem = Core.project_person_levels(projected.person_levels, effect.person_level_changes)
					if not problem.is_empty():
						current_id = effect_id
						return false
			if not effect.person_battle_bonuses.is_empty():
				changes.person_battle_bonuses.append_array(effect.person_battle_bonuses)
				if world_state.is_valid():
					projected.person_battle_bonuses = facts.world.get("person_battle_bonuses", {}).duplicate(true)
					problem = Core.project_person_battle_bonuses(projected.person_battle_bonuses, effect.person_battle_bonuses)
					if not problem.is_empty():
						current_id = effect_id
						return false
			changes.person_forms.append_array(effect.person_forms)
			if world_state.is_valid() and not effect.person_forms.is_empty():
				var units: Dictionary = facts.world.get("person_units", {}).duplicate()
				var skills: Dictionary = facts.world.get("person_battle_skills", {}).duplicate()
				for row: Array in effect.person_forms:
					if units.has(row[0]):
						units[row[0]] = row[1]
						if row[2]:
							skills[row[0]] = row[3]
				projected.person_units = units
				projected.person_battle_skills = skills
			changes.person_skill_changes.append_array(effect.person_skill_changes)
			if world_state.is_valid() and (not effect.person_skill_changes.is_empty() or not effect.person_forms.is_empty()):
				# 次の条件の person_has_skill が、この場面で覚えた・忘れた・昇格で替えた技を読めるようにする。
				var sets: Dictionary = facts.world.get("person_skill_sets", {}).duplicate()
				# 昇格で1つ目の技を替えた後の値で読む。前の1つ目の技は持っていない扱いにする（#2834 B）。
				var mains: Dictionary = facts.world.get("person_battle_skills", {}).duplicate()
				for row: Array in effect.person_forms:
					if mains.has(row[0]) and row[2]:
						var old := String(mains[row[0]])
						if not old.is_empty() and old != row[3]:
							sets.erase(row[0] + "\t" + old)
						if not String(row[3]).is_empty():
							sets[row[0] + "\t" + row[3]] = true
						mains[row[0]] = row[3]
				# 本体はこの場面の昇格をすべて当ててから、覚える・忘れるを順に当てる。前の区間で覚えさせた技も、ここで当て直す。
				for row: Array in changes.person_skill_changes:
					if mains.has(row[0]):
						if row[2]:
							sets[row[0] + "\t" + row[1]] = true
						elif String(mains.get(row[0], "")) != row[1]:
							sets.erase(row[0] + "\t" + row[1])
				projected.person_skill_sets = sets
			changes.base_economy.append_array(effect.base_economy)
			changes.garrisons.append_array(effect.garrisons)
			changes.fortifications.append_array(effect.fortifications)
			changes.contracts.append_array(effect.contracts)
			id = node.next
		else:
			var decision = evaluate_condition(node.lua, facts)
			if not decision is bool:
				problem = str(decision)
				return false
			id = node.yes if decision else node.no
	return false


# 道だけの台本には、従来の開通の窓口も使える。
func _apply_changes(changes: Dictionary) -> String:
	if apply_world_changes.is_valid():
		return apply_world_changes.call(changes)
	if changes.retreat_route_changes.is_empty() and changes.towns.is_empty() and changes.battlefields.is_empty() and changes.faction_changes.is_empty() \
			and changes.fortress_changes.is_empty() and changes.relations.is_empty() \
			and changes.timed_truces.is_empty() and changes.economy.is_empty() and changes.base_economy.is_empty() and changes.garrisons.is_empty() and changes.fortifications.is_empty() \
			and changes.person_economy.is_empty() and changes.person_forms.is_empty() and changes.person_skill_changes.is_empty() and changes.contracts.is_empty() and changes.road_access.size() == changes.roads.size() \
			and changes.person_battle_bonuses.is_empty() and changes.person_level_changes.is_empty() \
			and changes.chapter_value_changes.is_empty() and open_roads.is_valid():
		return open_roads.call(changes.roads)
	return "戦略の変更を反映する先が見つかりません。"


# Luaに渡す値だけを取り出し、拠点や人材の辞書自体は渡さない。
static func world_facts(bases: Array, persons: Array, date: Dictionary, factions: Array = [], relations: Array = [], timed_truces: Array = [], road_status: Dictionary = {}, chapter_values: Dictionary = {}, retreat_route_status: Dictionary = {}) -> Dictionary:
	var owners := {}
	var base_incomes := {}
	var garrison_capacities := {}
	var garrison_counts := {}
	var fortification_values := {}
	var battlefield_variants := {}
	var base_visibility := {}
	var special_road_bases := {}
	var chapter_hidden := {}
	var locations := {}
	var person_units := {}
	var person_battle_skills := {}
	var person_skill_sets := {}
	var person_factions := {}
	var contract_months := {}
	var current := int(date.get("round", 0))
	for base: Dictionary in bases:
		owners[base.id] = base.get("owner", "")
		base_visibility[base.id] = Core._base_is_visible(base)
		if base.get(Core.HIDDEN_FORTRESS, false):
			special_road_bases[base.id] = true
		chapter_hidden[base.id] = bool(base.get(Core.CHAPTER_HIDDEN, false))
		base_incomes[base.id] = int(base.get("income", 0))
		garrison_capacities[base.id] = int(base.get("garrison_capacity", 0))
		garrison_counts[base.id] = 0
		fortification_values[base.id] = int(base.get("fortification_percent", 100))
		battlefield_variants[base.id] = base.get("chapter_battlefield", "")
	for person: Dictionary in persons:
		locations[person.id] = person.get("base", "")
		person_units[person.id] = person.get("leader", "")
		person_battle_skills[person.id] = person.get("battle_skill", "")
		# 持っている技（1つ目とほかの攻撃の技、#1112）。キーは「人材ID\t技ID」の1段の表（Lua へ渡すため）。
		if not String(person.get("battle_skill", "")).is_empty():
			person_skill_sets[person.id + "\t" + person.battle_skill] = true
		var extras: Variant = person.get("battle_extra_skills", [])
		for id: Variant in (extras if extras is Array else []):
			if id is String:
				person_skill_sets[person.id + "\t" + id] = true
		person_factions[person.id] = person.get("faction", "")
		var site: String = locations[person.id]
		var member: String = person_factions[person.id]
		if not member.is_empty() and owners.get(site, "") == member:
			garrison_counts[site] += 1
		contract_months[person.id] = 0
		var contract: Variant = person.get("mercenary_contract")
		if contract is Dictionary and contract.get("employer") == person_factions[person.id]:
			var expires: Variant = contract.get("expires_round")
			if expires is int or expires is float:
				contract_months[person.id] = maxi(0, int(expires) - current)
	var ties := {}
	var balances := {}
	var hire_rules := {}
	var active_factions := {}
	for faction: Dictionary in factions:
		ties[faction.id] = {}
		active_factions[faction.id] = bool(faction.get("alive", not faction.get("dormant", false)))
		balances[faction.id] = int(faction.get("money", 0))
		hire_rules[faction.id] = faction.get("hire_rules", {}).duplicate()
	for row: Array in relations:
		if ties.has(row[0]) and ties.has(row[1]):
			ties[row[0]][row[1]] = row[2]
			ties[row[1]][row[0]] = row[2]
	var stops := {}
	for row: Array in timed_truces:
		if int(row[2]) > current:
			var targets: Dictionary = stops.get_or_add(row[0], {})
			targets[row[1]] = int(row[2]) - current
	return {"base_owners": owners, "person_bases": locations, "year": date.get("year"), "faction_relations": ties,
		"month": date.get("month"), "season": date.get("season"), "timed_truce_months": stops,
		"balances": balances, "hire_rules": hire_rules, "active_factions": active_factions,
		"person_factions": person_factions, "contract_months": contract_months, "road_status": road_status, "retreat_route_status": retreat_route_status,
		"battlefield_variants": battlefield_variants, "base_incomes": base_incomes,
		"base_visibility": base_visibility, "chapter_hidden": chapter_hidden, "chapter_values": chapter_values,
		"special_road_bases": special_road_bases,
		"garrison_capacities": garrison_capacities, "garrison_counts": garrison_counts,
		"fortification_values": fortification_values, "person_units": person_units,
		"person_economy_facts": Core.person_economy_facts(persons), "person_battle_skills": person_battle_skills,
		"person_skill_sets": person_skill_sets,
		"person_battle_bonuses": Core.person_battle_bonuses_facts(persons), "person_levels": Core.person_level_facts(persons)}


# 変更をまとめて反映する前にも、直後の条件から通常道を読めるようにする。
static func _project_road_status(world: Dictionary, visibility: Dictionary, changes: Array) -> Dictionary:
	var status: Dictionary = world.get("road_status", {}).duplicate(true)
	var special: Dictionary = world.get("special_road_bases", {})
	for row: Array in changes:
		if special.has(row[0]) or special.has(row[1]):
			continue
		var from: Dictionary = status.get_or_add(row[0], {})
		if row[2] is String and row[2] == "create" and from.has(row[1]):
			continue
		var available: bool = (row[2] is String or row[2]) and visibility.get(row[0], false) and visibility.get(row[1], false)
		from[row[1]] = available
		status.get_or_add(row[1], {})[row[0]] = available
	return status


# 宣言済みと章で新設した道を渡す。公開した城への一方通行は方向ごとに読む。
static func road_facts(declared: Array, active: Dictionary) -> Dictionary:
	var status := {}
	for pair: Array in declared:
		var first: Dictionary = status.get_or_add(pair[0], {})
		var second: Dictionary = status.get_or_add(pair[1], {})
		first[pair[1]] = pair[1] in active.get(pair[0], [])
		second[pair[0]] = pair[0] in active.get(pair[1], [])
	return status


# 本番の分岐と作者の下見は同じ関数・制限で実行する。
static func evaluate_condition(source: String, facts: Dictionary) -> Variant:
	return _evaluate_lua(source, facts)


static func _evaluate_lua(source: String, facts: Dictionary, effect := false) -> Variant:
	if source.to_utf8_buffer().size() > LUA_SOURCE_LIMIT:
		return "Luaの本文を確認してください（64 KiBまで）。"
	var lua = ClassDB.instantiate("LuaAPI") if ClassDB.class_exists("LuaAPI") else null
	if lua == null:
		return "Lua を起動できませんでした。"
	lua.memory_limit = 4 * 1024 * 1024
	lua.bind_libraries(["base", "debug"])
	var world: Dictionary = facts.get("world", {})
	var signals := {}
	var recorded: Variant = facts.get("battle_signals", [])
	if recorded is Array:
		for id: Variant in recorded:
			if id is String:
				signals[id] = true
	var people: Variant = facts.get("battle_people", {})
	var results: Variant = facts.get("choice_results", {})
	var arguments := [source, String(facts.get("faction", "")),
		String(facts.get("choice", "")), String(facts.get("battle", "")),
		world.get("base_owners", {}), world.get("person_bases", {}),
		world.get("year"), world.get("month"), world.get("season"), bool(facts.get("battle_withdrawn", false)),
		bool(facts.get("battle_timed_out", false)), effect, world.get("faction_relations", {}), world.get("timed_truce_months", {}),
		world.get("balances", {}), world.get("hire_rules", {}), world.get("active_factions", {}),
		world.get("person_factions", {}), world.get("contract_months", {}), world.get("road_status", {}),
		world.get("battlefield_variants", {}), world.get("base_incomes", {}),
		world.get("garrison_capacities", {}), world.get("garrison_counts", {}),
		world.get("fortification_values", {}), world.get("person_units", {}), world.get("person_economy_facts", {"money": {}, "merits": {}, "trust": {}}),
		world.get("person_battle_skills", {}), world.get("person_battle_bonuses", {}), Equipment.BONUSES,
		world.get("person_levels", {}), world.get("base_visibility", {}), world.get("chapter_hidden", {}), world.get("chapter_values", {}), signals,
		world.get("retreat_route_status", {}), people if people is Dictionary else {},
		{"choice_results": results if results is Dictionary else {}, "person_skill_sets": world.get("person_skill_sets", {}).duplicate()}]
	var result = lua.do_string(EVALUATE, arguments)
	if effect and result is Dictionary:
		# Luaの空の表は辞書、要素のある並びは配列で返る。
		return {"roads": result.roads if result.roads is Array else [],
			"road_access": result.road_access if result.road_access is Array else [],
			"retreat_route_changes": result.retreat_route_changes if result.retreat_route_changes is Array else [],
			"towns": result.towns if result.towns is Array else [],
			"battlefields": result.battlefields if result.battlefields is Array else [],
			"faction_changes": result.faction_changes if result.faction_changes is Array else [],
			"fortress_changes": result.fortress_changes if result.fortress_changes is Array else [],
			"relations": result.relations if result.relations is Array else [],
			"timed_truces": result.timed_truces if result.timed_truces is Array else [],
			"economy": result.economy if result.economy is Array else [],
			"person_economy": result.person_economy if result.person_economy is Array else [],
			"person_forms": result.person_forms if result.person_forms is Array else [],
			"person_skill_changes": result.person_skill_changes if result.person_skill_changes is Array else [],
			"person_level_changes": result.person_level_changes if result.person_level_changes is Array else [],
			"chapter_value_changes": result.chapter_value_changes if result.chapter_value_changes is Array else [],
			"person_battle_bonuses": result.person_battle_bonuses if result.person_battle_bonuses is Array else [],
			"base_economy": result.base_economy if result.base_economy is Array else [],
			"garrisons": result.garrisons if result.garrisons is Array else [],
			"fortifications": result.fortifications if result.fortifications is Array else [],
			"contracts": result.contracts if result.contracts is Array else []}
	if result is bool or result is String:
		return result
	return str(result.message) if result is Object and result.get("message") != null else "条件を評価できませんでした。"
