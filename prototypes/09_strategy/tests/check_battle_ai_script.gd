# 戦闘の AI の台本（#2438 段階1、docs/codex/tasks/BATTLE-AI-SCRIPT.md）を画面なしで確かめる。
#   ・on_start は1回だけ。ai.every は戦闘の秒の間隔どおり。ai.memo は呼び出しをまたいで残る。
#   ・on_unit_down は倒れた人ごとに呼ばれる。
#   ・ai.move で部隊がその地点へ向かい（軍の作戦に上書きされない）、着いたら on_arrive の後に組み込みの作戦（軍の作戦）に戻る。
#   ・読み取り（部隊の一覧・隊長・部下・人材・兵種・移動力・難易度・人の操作か・乱数・select_units）と状態の要求が使える。
#   ・誤り（構文・実行中の誤り・命令数の超え）でも戦闘は止まらず、文で知らせ、誤りの呼び出しの要求は使わない。
#   ・途中保存の往復で ai.memo・ai.every の次の時刻が戻り、on_resume が呼ばれる。on_start はやり直さない。
#   ・path（user://・作品フォルダーの相対パス）で台本を読める。
# 台本はこの試験のための自作の見本（作品の中身ではない）。
# 使い方：godot --headless --path . --script res://tests/check_battle_ai_script.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const CombatSkill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const SEED := 2438
const RATE := 30

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if not ClassDB.class_exists("LuaAPI") or not ClassDB.class_has_method("BattleNative", "set_squad_move_style"):
		print("Lua か戦闘ライブラリがありません")
		quit(1)
		return
	data = Loader.load_all()
	_check_timing()
	_check_unit_down()
	_check_move()
	_check_reads()
	_check_errors()
	_check_checkpoint()
	_check_path()
	print("戦闘の AI の台本　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _types() -> Dictionary:
	var chip: Dictionary = data.units.soldier.chip
	return {
		"ai_captain": {"name": "隊長", "hp": 3000, "atk": 4, "def": 0, "speed": 1.2, "move": "foot", "range": 0.3,
			"ranged": false, "radius": 0.4, "cooldown": 1.0, "chip": chip},
		"ai_soldier": {"name": "兵", "hp": 2000, "atk": 4, "def": 0, "speed": 1.3, "move": "foot", "range": 0.3,
			"ranged": false, "radius": 0.35, "cooldown": 1.0, "chip": chip},
		"ai_weak": {"name": "弱い兵", "hp": 10, "atk": 0, "def": 0, "speed": 1.0, "move": "foot", "range": 0.3,
			"ranged": false, "radius": 0.35, "cooldown": 1.0, "chip": chip},
	}


# options：scripts（戦闘データの ai_scripts）、squads（部隊の並び）、difficulty、extra（戦闘データに足す欄）。
#   既定の部隊：0＝味方 A（4, 6）、1＝味方 B（4, 18）、2＝敵（34, 12）。原作の動き（classic）と軍の作戦を使う。
func _fixture(options: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads: Array = options.get("squads", [
		{"team": 0, "leader": "ai_captain", "x": 4, "y": 6, "facing": [1, 0], "troops": [{"type": "ai_soldier", "count": 3}]},
		{"team": 0, "leader": "ai_captain", "x": 4, "y": 18, "facing": [1, 0], "troops": [{"type": "ai_soldier", "count": 3}]},
		{"team": 1, "leader": "ai_captain", "x": 34, "y": 12, "facing": [-1, 0], "troops": [{"type": "ai_soldier", "count": 3}]},
	])
	var stage := {"squads": squads, "move_style": "classic", "vt": {"army_tactics": true}, "_owners": ["ai_hero", "", ""]}
	if options.has("scripts"):
		stage["ai_scripts"] = options.scripts
	if options.has("difficulty"):
		stage["difficulty"] = options.difficulty
	stage.merge(options.get("extra", {}), true)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, _types(), rules, SEED, [], EffectData.effects_v2(data.effects), data.move_types)
	return sim


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# ai.log の行のうち、text を含むものの「] 」から後ろ（台本が書いた文）だけを並べる。
func _logged(sim: Sim, text: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in sim.ai_scripts.logs:
		var body := line.get_slice("] ", 1)
		if body.begins_with(text):
			out.append(body)
	return out


func _check_timing() -> void:
	var source := """
function on_start(ai)
    ai.memo.count = 0
    ai.log("start", battle_tick())
    ai.every(1, function(ai)
        ai.memo.count = ai.memo.count + 1
        ai.log("every", battle_tick(), ai.memo.count)
    end)
end
"""
	var sim := _fixture({"scripts": {"0": {"source": source, "label": "時刻の見本"}}})
	_check(sim.ai_scripts.active() and sim.ai_scripts.problems.is_empty(), "台本を読み込める（%s）" % [sim.ai_scripts.problems])
	_steps(sim, RATE * 3 + 5)
	_check(_logged(sim, "start") == ["start 0"], "on_start は開戦の前に1回だけ（%s）" % [_logged(sim, "start")])
	var every := _logged(sim, "every")
	_check(every == ["every 30 1", "every 60 2", "every 90 3"], "ai.every(1) は 30 刻み（1秒）ごと、ai.memo は残る（%s）" % [every])


func _check_unit_down() -> void:
	var source := """
function on_unit_down(ai, u)
    ai.memo.downs = (ai.memo.downs or 0) + 1
    ai.log("down", u, unit_alive(u), ai.memo.downs)
end
"""
	var squads := [
		{"team": 0, "leader": "ai_captain", "x": 10, "y": 12, "facing": [1, 0], "troops": [{"type": "ai_soldier", "count": 4}]},
		{"team": 1, "leader": "ai_captain", "x": 13, "y": 12, "facing": [-1, 0], "troops": [{"type": "ai_weak", "count": 4}]},
	]
	var sim := _fixture({"scripts": {"1": {"source": source}}, "squads": squads})
	var deaths := {}
	for i in RATE * 20:
		sim.step()
		for u in sim.n:
			if sim.alive[u] == 0:
				deaths[u] = true
	var downs := _logged(sim, "down")
	_check(not deaths.is_empty() and downs.size() == deaths.size(), "倒れた人ごとに on_unit_down（倒れた %d、呼ばれた %d）" % [deaths.size(), downs.size()])
	var ok := true
	for line: String in downs:
		var parts := line.split(" ")
		ok = ok and parts.size() == 4 and deaths.has(int(parts[1])) and parts[2] == "false"
	_check(ok and (downs.is_empty() or downs[-1].ends_with(" %d" % downs.size())), "u は倒れた人の番号、memo の数えは続く（%s）" % [downs])


func _check_move() -> void:
	# 1.5 秒後（軍の作戦が最初の命令を出して、兵が自分の枠へ歩き出した後）に、部隊 A を敵と反対の地点へ動かす。
	var source := """
function on_start(ai)
    local mine = ai.squads()
    ai.memo.a, ai.memo.b = mine[1], mine[2]
    ai.memo.timer = ai.every(1.5, function(ai)
        ai.log("move", tostring(ai.move(ai.memo.a, 12.5, 2.5)), tostring(ai.moving(ai.memo.a)))
        ai.cancel(ai.memo.timer)
    end)
end
function on_arrive(ai, s)
    ai.log("arrive", s, battle_tick())
    if s == ai.memo.a then
        ai.log("gather", tostring(ai.move_to_unit(ai.memo.b, ai.leader(ai.memo.a))))
    end
end
"""
	var sim := _fixture({"scripts": {"0": {"source": source}}})
	var a: int = sim.stage_squad_ids[0]
	var b: int = sim.stage_squad_ids[1]
	_steps(sim, 46)
	_check(_logged(sim, "move") == ["move true true"], "ai.move を受け付ける（%s）" % [_logged(sim, "move")])
	var goal := Vector2(12.5, 2.5)
	var overridden := false
	var arrive_tick := -1
	for i in RATE * 30:
		sim.step()
		if sim.ai_scripts.moves.has(a) and (sim.squad_order[a] != 1 or sim.squad_goal[a].distance_to(goal) > 1.0):
			overridden = true
		if arrive_tick < 0 and not _logged(sim, "arrive").is_empty():
			arrive_tick = sim.tick
			break
	_check(not overridden, "着くまで軍の作戦に上書きされない（命令は移動、行き先は台本の地点）")
	_check(arrive_tick > 0 and _logged(sim, "arrive")[0].begins_with("arrive %d " % a), "着いたら on_arrive(ai, 部隊)（%s）" % [_logged(sim, "arrive")])
	var leader: int = sim.squad_leader[a]
	_check(sim.pos[leader].distance_to(goal) < 1.0, "隊長は台本の地点に着いた（%.2f マス）" % sim.pos[leader].distance_to(goal))
	# 兵も前の枠へ歩き続けず、台本の地点の近くにいる（C++ の order_move が軍の作戦の進み方を捨てる）。
	var far := 0
	for unit: int in sim.squad_members[a]:
		if sim.alive[unit] != 0 and sim.pos[unit].distance_to(goal) > 4.0:
			far += 1
	_check(far == 0, "部下も台本の地点の近くへ来た（遠い兵 %d）" % far)
	_check(not sim.ai_scripts.moves.has(a), "着いた部隊は台本の移動の見張りから外れる")
	_check(_logged(sim, "gather") == ["gather true"] and sim.ai_scripts.moves.has(b), "move_to_unit で部隊 B を A の隊長の所へ動かせる")
	# 組み込みの作戦（軍の作戦）に戻る：次の見直しで敵を狙う命令（攻撃）を受け、行き先が敵の方へ移る。
	var back := false
	for i in RATE * 10:
		sim.step()
		if sim.squad_order[a] == 2 and sim.squad_goal[a].x > 20.0:
			back = true
			break
	_check(back, "着いた後、軍の作戦の命令（敵を狙う）に戻る")


func _check_reads() -> void:
	var timed := CombatSkill.on_hit_effect_ids(EffectData.effects_v2(data.effects))
	var status: String = timed[0] if not timed.is_empty() else ""
	var source := """
function on_start(ai)
    local mine, foes = ai.squads(), ai.enemy_squads()
    local s = mine[1]
    local leader = ai.leader(s)
    local troops = ai.troops(s)
    ai.log("squads", #mine, #foes, ai.team, ai.difficulty, tostring(ai.is_player()))
    ai.log("leader", tostring(unit_is_leader(leader)), tostring(unit_person(leader)), unit_type(leader),
        tostring(unit_stat(leader, "move") ~= nil), #troops, tostring(unit_is_leader(troops[1])), ai.squad_of(troops[1]) == s)
    local r = ai.rand(10)
    ai.log("rand", tostring(r >= 0 and r < 10 and math.type(r) == "integer"))
    local near = select_units{base = "unit", base_unit = leader, side = "enemy", shape = "circle", radius = 60}
    local marks = select_units{base = "person", base_person = "ai_hero", side = "ally", shape = "circle", radius = 60}
    ai.log("select", #near, #marks)
    if "%s" ~= "" then status_apply(troops[1], "%s") end
    ai.log("status", "done")
    ai.memo.troop = troops[1]
end
""" % [status, status]
	var sim := _fixture({"scripts": {"0": {"source": source}}, "difficulty": 2})
	_steps(sim, 2)
	_check(_logged(sim, "squads") == ["squads 2 1 0 2.0 false"], "部隊の一覧・陣営・難易度・人の操作か（%s）" % [_logged(sim, "squads")])
	_check(_logged(sim, "leader") == ["leader true ai_hero ai_captain true 3 false true"],
		"隊長か・人材 ID・兵種・移動力・部下・ユニットの部隊（%s）" % [_logged(sim, "leader")])
	_check(_logged(sim, "rand") == ["rand true"], "ai.rand(n) は 0〜n−1 の整数")
	_check(_logged(sim, "select") == ["select 4 8"], "select_units（base = unit・person。味方・敵はこの軍から）（%s）" % [_logged(sim, "select")])
	var troop: int = sim.squad_members[sim.stage_squad_ids[0]][1]
	_check(status.is_empty() or sim.native.get_unit_effects(troop).size() > 0, "status_apply の要求が戦闘にかかる")
	_check(sim.ai_scripts.problems.is_empty(), "誤りが無い（%s）" % [sim.ai_scripts.problems])
	# 人の操作の軍では部隊を動かせない（組み込みの作戦も台本も動かさない）。
	var player_source := """
function on_start(ai)
    ai.log("player", tostring(ai.is_player()), tostring(ai.move(ai.squads()[1], 10, 10)))
end
"""
	var player := _fixture({"scripts": {"0": {"source": player_source}}})
	player.set_auto(0, false)
	_steps(player, 2)
	_check(_logged(player, "player") == ["player true false"], "人の操作の軍は is_player が true、ai.move は false（%s）" % [_logged(player, "player")])


func _check_errors() -> void:
	# 構文の誤り：読み込みで知らせ、その軍の台本は動かさない。戦闘は進む。
	var broken := _fixture({"scripts": {"0": {"source": "function on_start(ai"}}})
	_steps(broken, RATE)
	_check(broken.tick == RATE and not broken.ai_scripts.active() and broken.ai_scripts.problems.size() == 1,
		"構文の誤りは知らせて、戦闘は進む（%s）" % [broken.ai_scripts.problems])
	# 実行中の誤り・命令数の超え・知らない部品：その呼び出しの要求は捨て、ほかの呼び出しは続く。
	var source := """
function on_start(ai)
    ai.move(ai.squads()[1], 10.5, 2.5)
    local x = nil + 1
end
ai.every(1, function(ai) while true do end end)
ai.every(2, function(ai) ai.log("alive", battle_tick()) end)
ai.every(3, function(ai) io.open("x") end)
"""
	var sim := _fixture({"scripts": {"0": {"source": source}}})
	_steps(sim, RATE * 4 + 1)
	var problems := "\n".join(sim.ai_scripts.problems)
	_check(sim.tick == RATE * 4 + 1 and sim.winner == -1, "誤りの台本でも戦闘は止まらない")
	_check(problems.contains("arithmetic") or problems.contains("nil"), "実行中の誤りを文で知らせる（%s）" % problems)
	_check(problems.contains("命令数が多すぎます"), "命令数の超えを文で知らせる")
	_check(problems.contains("io"), "台本から使えない部品（io）は誤り")
	_check(sim.ai_scripts.moves.is_empty(), "誤りで止まった呼び出しの部隊の命令は使わない")
	_check(_logged(sim, "alive") == ["alive 60", "alive 120"], "誤りのあとも別の every は動く（%s）" % [_logged(sim, "alive")])
	_check(sim.ai_scripts.problems.size() == 3, "同じ誤りは1回だけ知らせる（%d 件）" % sim.ai_scripts.problems.size())


func _check_checkpoint() -> void:
	var source := """
function on_start(ai)
    ai.memo.n = 0
    ai.memo.box = {name = "x", list = {true, 2.5, "y"}, [7] = 3}
    ai.log("start")
    -- 戦闘の乱数で選ぶ select_units（読み込みのやり直しでは乱数を使わずに選び、誤りにしない）。
    ai.memo.picked = #select_units{base = "person", base_person = "ai_hero", side = "enemy", shape = "all", pick = "random", count = 1}
    ai.every(1, function(ai)
        ai.memo.n = ai.memo.n + 1
        ai.log("n", ai.memo.n, battle_tick(), math.type(ai.memo.n))
    end)
end
function on_resume(ai)
    ai.log("resume", ai.memo.n, ai.memo.box.name, ai.memo.box.list[2], ai.memo.box[7], math.type(ai.memo.box[7]))
    ai.log("picked", ai.memo.picked)
end
"""
	var options := {"scripts": {"1": {"source": source}}}
	var sim := _fixture(options)
	var restored := _fixture(options)
	if not _check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備（%s）" % sim.checkpoint_problem):
		return
	_steps(sim, 75)
	var saved := sim.capture_checkpoint()
	if not _check(not saved.is_empty() and restored.restore_checkpoint(saved), "台本のある戦闘を途中保存・読み込みできる（%s %s）" % [
			sim.checkpoint_problem, restored.checkpoint_problem]):
		return
	_steps(restored, 20)
	_check(_logged(restored, "start").is_empty(), "読み込んだ後に on_start の命令・ai.log は出ない")
	_check(_logged(restored, "resume") == ["resume 2 x 2.5 3 integer"], "on_resume で ai.memo（表・整数・小数・文字）が戻る（%s）" % [_logged(restored, "resume")])
	_check(_logged(restored, "n") == ["n 3 90 integer"], "ai.every の次の時刻（90 刻み）が戻る（%s）" % [_logged(restored, "n")])
	_check(_logged(restored, "picked") == ["picked 1"], "pick = \"random\" の select_units の結果（memo）も戻る（%s）" % [_logged(restored, "picked")])
	_check(restored.ai_scripts.problems.is_empty(), "読み込みで誤りが無い（pick = \"random\" のやり直しも誤りにしない）（%s）" % [restored.ai_scripts.problems])
	# 移動中の部隊も戻り、着いたら組み込みの作戦に戻る。
	var mover := """
function on_start(ai) ai.move(ai.squads()[1], 12.5, 2.5) end
function on_arrive(ai, s) ai.log("arrive", s) end
"""
	var moving := _fixture({"scripts": {"0": {"source": mover}}})
	var back := _fixture({"scripts": {"0": {"source": mover}}})
	if not _check(moving.prepare_checkpoint() and back.prepare_checkpoint(), "途中保存を準備（移動）"):
		return
	_steps(moving, 30)
	var moving_saved := moving.capture_checkpoint()
	if not _check(back.restore_checkpoint(moving_saved), "移動中の途中保存を読める"):
		return
	var a: int = back.stage_squad_ids[0]
	_check(back.ai_scripts.moves.has(a), "移動中の部隊を見張り直す")
	_steps(back, RATE * 30)
	_check(_logged(back, "arrive") == ["arrive %d" % a] and not back.ai_scripts.moves.has(a), "読み込んだ後も着いたら戻す（%s）" % [_logged(back, "arrive")])


func _check_path() -> void:
	var dir := "user://ai_script_test"
	DirAccess.make_dir_recursive_absolute(dir)
	var file := FileAccess.open(dir.path_join("side.lua"), FileAccess.WRITE)
	file.store_string("\ufefffunction on_start(ai) ai.log(\"file\", ai.team) end\n")
	file.close()
	var absolute := _fixture({"scripts": {"0": {"path": dir.path_join("side.lua")}}})
	_steps(absolute, 1)
	_check(_logged(absolute, "file") == ["file 0"], "path（user://）の台本を読める（%s）" % [absolute.ai_scripts.problems])
	var relative := _fixture({"scripts": {"1": {"path": "side.lua"}}, "extra": {"_ai_script_root": dir}})
	_steps(relative, 1)
	_check(_logged(relative, "file") == ["file 1"], "作品フォルダーからの相対パスで読める")
	var bad := _fixture({"scripts": {"0": {"path": "../side.lua"}, "1": {"path": dir.path_join("none.lua")}, "2": {"source": "x = 1"}}})
	_check(bad.ai_scripts.problems.size() == 3 and not bad.ai_scripts.active(), "相対パスの ..・無いファイル・陣営 2 は誤り（%s）" % [bad.ai_scripts.problems])
	DirAccess.remove_absolute(dir.path_join("side.lua"))
	DirAccess.remove_absolute(dir)
