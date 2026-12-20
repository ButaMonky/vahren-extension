# 戦闘の AI の台本（#2438 段階1、docs/codex/tasks/BATTLE-AI-SCRIPT.md）を画面なしで確かめる。
#   ・on_start は1回だけ。ai.every は戦闘の秒の間隔どおり。ai.memo は呼び出しをまたいで残る。
#   ・on_unit_down は倒れた人ごとに呼ばれる。
#   ・ai.move で部隊がその地点へ向かい（軍の作戦に上書きされない）、着いたら on_arrive の後に組み込みの作戦（軍の作戦）に戻る。
#   ・読み取り（部隊の一覧・隊長・部下・人材・兵種・移動力・難易度・人の操作か・乱数・select_units）と状態の要求が使える。
#   ・誤り（構文・実行中の誤り・命令数の超え）でも戦闘は止まらず、文で知らせ、誤りの呼び出しの要求は使わない。
#   ・途中保存の往復で ai.memo・ai.every の次の時刻が戻り、on_resume が呼ばれる。on_start はやり直さない。
#   ・path（user://・作品フォルダーの相対パス）で台本を読める。
#   ・すでに動いた戦闘に途中保存を2回重ねて読んでも、ai.every は二重にならず、ai.memo は保存した時の値。
#   ・ai.move の持ち時間：通れない地点へ向かう部隊は、見積もりの時間を過ぎたら組み込みの作戦に戻り on_move_timeout。
#   ・ai.is_attacker（攻め手 true・守り手 false・区別なし nil）、ai.battle_event（戦闘のイベントの要求が届き、止まる）、ai.say。
#   ・台本から見えない部品（os・debug・require・load など）・every と部隊の命令の上限・ai.cancel・保存できない ai.memo。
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
	_check_restore_twice()
	_check_move_timeout()
	_check_sandbox()
	_check_limits()
	_check_memo_unsaveable()
	_check_attacker_and_event()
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


# options：scripts（戦闘データの ai_scripts）、squads（部隊の並び）、difficulty、extra（戦闘データに足す欄）、
#   plateau（Rect2i。この四角のマスを高さ 0x60 の台地にする。周りは高さ 4 なので崖になり、歩いては登れない）。
#   既定の部隊：0＝味方 A（4, 6）、1＝味方 B（4, 18）、2＝敵（34, 12）。原作の動き（classic）と軍の作戦を使う。
func _fixture(options: Dictionary) -> Sim:
	var map := Map.new()
	var map_dict := Map.blank_dict(40, 24)
	if options.has("plateau"):
		var rect: Rect2i = options.plateau
		var rows: Array = map_dict.height
		for y in range(rect.position.y, rect.end.y):
			var row: String = rows[y]
			rows[y] = row.left(rect.position.x * 2) + "60".repeat(rect.size.x) + row.substr(rect.end.x * 2)
	map.setup(map_dict, data.terrains, data.rules, data.objects)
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
	# 1回の呼び出しで2件目の battle_event は誤り：その呼び出しの要求は捨てる。
	var twice_source := "function on_start(ai) ai.battle_event('a') ai.battle_event('b') end"
	var twice := _fixture({"scripts": {"0": {"source": twice_source}}})
	twice.auto_finish_battle_events = false
	_steps(twice, 3)
	_check(twice.battle_event_waiting().is_empty() and not twice.ai_scripts.problems.is_empty(),
		"2件目の battle_event は誤りで、要求は捨てる（%s）" % [twice.ai_scripts.problems])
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


# 刻みを進めた同じ sim に、前の途中保存を2回重ねて読む：Lua を作り直すので ai.every は二重にならず、memo は保存時の値。
func _check_restore_twice() -> void:
	var source := """
function on_start(ai)
    ai.memo.n = 0
    ai.every(1, function(ai)
        ai.memo.n = ai.memo.n + 1
        ai.log("n", ai.memo.n, battle_tick())
    end)
end
function on_resume(ai) ai.log("resume", ai.memo.n) end
"""
	var sim := _fixture({"scripts": {"0": {"source": source}}})
	if not _check(sim.prepare_checkpoint(), "途中保存を準備（重ねて読む）"):
		return
	_steps(sim, 45)
	var saved := sim.capture_checkpoint()
	_steps(sim, 60)
	var ok := sim.restore_checkpoint(saved) and sim.restore_checkpoint(saved)
	if not _check(ok and sim.tick == 45, "動いた戦闘に同じ途中保存を2回読める（%s）" % sim.checkpoint_problem):
		return
	sim.ai_scripts.logs.clear()
	_steps(sim, 50)
	_check(_logged(sim, "resume") == ["resume 1"], "on_resume は1回、memo は保存した時の値（%s）" % [_logged(sim, "resume")])
	_check(_logged(sim, "n") == ["n 2 60", "n 3 90"], "ai.every は二重に呼ばれない（%s）" % [_logged(sim, "n")])
	_check(sim.ai_scripts.problems.is_empty(), "重ねて読んでも誤りが無い（%s）" % [sim.ai_scripts.problems])


# ai.move の持ち時間：崖に囲まれた台地（歩いて入れない）へ動かした部隊 A は、見積もりの時間
#   （直線の距離 ÷ 一番遅い人の速さ 1.2 × 3 ＋ 5 秒）を過ぎたら組み込みの作戦に戻り on_move_timeout。
#   部隊 B は持ち時間 1 秒を書いて遠くへ動かし、30 刻みで時間切れ。持ち時間の誤った値は誤り。
func _check_move_timeout() -> void:
	var source := """
function on_start(ai)
    local mine = ai.squads()
    ai.log("move", tostring(ai.move(mine[1], 14.5, 5.5)), tostring(ai.move(mine[2], 36.5, 20.5, 1)))
end
function on_arrive(ai, s) ai.log("arrive", s) end
function on_move_timeout(ai, s) ai.log("timeout", s, battle_tick(), tostring(ai.moving(s))) end
"""
	var sim := _fixture({"scripts": {"0": {"source": source}}, "plateau": Rect2i(12, 1, 6, 9)})
	var a: int = sim.stage_squad_ids[0]
	var b: int = sim.stage_squad_ids[1]
	var distance: float = sim.pos[sim.squad_leader[a]].distance_to(Vector2(14.5, 5.5))
	var expected := int(ceil((distance / 1.2 * 3.0 + 5.0) * RATE))
	_steps(sim, RATE + 1)
	_check(_logged(sim, "move") == ["move true true"], "持ち時間つきの ai.move を受け付ける（%s）" % [_logged(sim, "move")])
	_check(_logged(sim, "timeout") == ["timeout %d 30 false" % b] and not sim.ai_scripts.moves.has(b),
		"持ち時間 1 秒の部隊は 30 刻みで時間切れ、on_move_timeout の中では moving が false（%s）" % [_logged(sim, "timeout")])
	_steps(sim, expected - RATE - 10)
	_check(sim.ai_scripts.moves.has(a) and _logged(sim, "timeout").size() == 1, "見積もりの時間の前は、台地へ向かう部隊はまだ台本の命令")
	var timeout_tick := -1
	for i in 40:
		sim.step()
		if _logged(sim, "timeout").size() > 1:
			timeout_tick = sim.tick
			break
	_check(absi(timeout_tick - expected) <= 1 and _logged(sim, "timeout")[-1].begins_with("timeout %d " % a),
		"通れない地点への ai.move は見積もりの時間（%d 刻み）で時間切れ（%d 刻み、%s）" % [expected, timeout_tick, _logged(sim, "timeout")])
	_check(_logged(sim, "arrive").is_empty() and not sim.ai_scripts.moves.has(a), "時間切れは on_arrive ではなく on_move_timeout だけ")
	var back := false
	for i in RATE * 10:
		sim.step()
		if sim.squad_order[a] == 2:
			back = true
			break
	_check(back, "時間切れの後、軍の作戦の命令（敵を狙う）に戻る")
	var bad := _fixture({"scripts": {"0": {"source": "function on_start(ai) ai.move(ai.squads()[1], 10, 10, -1) end"}}})
	_steps(bad, 1)
	_check("\n".join(bad.ai_scripts.problems).contains("持ち時間") and bad.ai_scripts.moves.is_empty(), "持ち時間が負の数なら誤り（%s）" % [bad.ai_scripts.problems])


# 台本から見えない部品：一覧に無いものは nil に見える。
func _check_sandbox() -> void:
	var source := """
function on_start(ai)
    ai.log("hidden", type(os), type(debug), type(require), type(load), type(getmetatable), type(string),
        type(math.random), type(io), type(setmetatable), type(rawget), type(dofile), type(_G))
end
"""
	var sim := _fixture({"scripts": {"0": {"source": source}}})
	_steps(sim, 1)
	_check(_logged(sim, "hidden") == ["hidden" + " nil".repeat(12)], "os・debug・require・load・getmetatable・string・math.random などは nil（%s）" % [_logged(sim, "hidden")])


# every の上限（動いているもの 32 件）・ai.cancel・部隊の命令の上限（1回の呼び出しで 64 件）。
func _check_limits() -> void:
	var every_source := """
local ids = {}
for i = 1, 32 do ids[i] = ai.every(1, function(ai) ai.memo.hits = (ai.memo.hits or 0) + 1 end) end
ai.log("cancel", tostring(ai.cancel(ids[1])), tostring(ai.cancel(ids[1])), tostring(ai.cancel(9999)))
ai.every(2, function(ai) ai.log("hits", ai.memo.hits) end)
function on_start(ai) ai.every(5, function(ai) end) end
"""
	var sim := _fixture({"scripts": {"0": {"source": every_source}}})
	_steps(sim, RATE * 2 + 1)
	var problems := "\n".join(sim.ai_scripts.problems)
	_check(_logged(sim, "cancel") == ["cancel true false false"], "ai.cancel は止めたら true、止めた後・知らない番号は false（%s）" % [_logged(sim, "cancel")])
	_check(problems.contains("32件まで") and sim.ai_scripts.problems.size() == 1, "動いている ai.every が 32 件を超えると誤り（%s）" % problems)
	_check(_logged(sim, "hits") == ["hits 62"], "止めた every は呼ばれず、残り 31 件は動く（%s）" % [_logged(sim, "hits")])
	var move_source := """
function on_start(ai)
    local s = ai.squads()[1]
    for i = 1, 65 do ai.move(s, 10, 10) end
end
ai.every(1, function(ai)
    local s = ai.squads()[1]
    for i = 1, 64 do ai.move(s, 10, 10) end
    ai.log("moves", tostring(ai.moving(s)))
end)
"""
	var mover := _fixture({"scripts": {"0": {"source": move_source}}})
	_steps(mover, 1)
	_check("\n".join(mover.ai_scripts.problems).contains("64件まで") and mover.ai_scripts.moves.is_empty(),
		"部隊の命令が1回の呼び出しで 64 件を超えると誤り、命令は使わない（%s）" % [mover.ai_scripts.problems])
	_steps(mover, RATE)
	_check(_logged(mover, "moves") == ["moves true"] and mover.ai_scripts.moves.has(mover.stage_squad_ids[0]),
		"64 件ちょうどなら受け付ける（%s）" % [_logged(mover, "moves")])


# 保存できない ai.memo の値（関数・自分を含む表）：途中保存はでき、誤りを知らせ、その値だけ入れない。
func _check_memo_unsaveable() -> void:
	var source := """
function on_start(ai)
    ai.memo.ok = 1
    ai.memo.f = function() end
    local t = {}
    t.self = t
    ai.memo.loop = t
end
function on_resume(ai)
    ai.log("memo", ai.memo.ok, type(ai.memo.f), type(ai.memo.loop), type(ai.memo.loop and ai.memo.loop.self))
end
"""
	var options := {"scripts": {"0": {"source": source}}}
	var sim := _fixture(options)
	var restored := _fixture(options)
	if not _check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備（保存できない memo）"):
		return
	_steps(sim, 5)
	var saved := sim.capture_checkpoint()
	_check(not saved.is_empty() and "\n".join(sim.ai_scripts.problems).contains("保存されません"),
		"保存できない値があっても途中保存はでき、誤りを知らせる（%s）" % [sim.ai_scripts.problems])
	if not _check(restored.restore_checkpoint(saved), "保存できない memo の途中保存を読める"):
		return
	_steps(restored, 1)
	_check(_logged(restored, "memo") == ["memo 1 nil table nil"], "保存できる値だけ戻り、関数と自分を含む所は入らない（%s）" % [_logged(restored, "memo")])


# ai.is_attacker・ai.battle_event・ai.say。
func _check_attacker_and_event() -> void:
	var source := """
function on_start(ai)
    ai.log("role", tostring(ai.is_attacker()))
    ai.battle_event("ai_talk")
    ai.say(ai.leader(ai.squads()[1]), "行くぞ")
end
"""
	var scripts := {"0": {"source": source}, "1": {"source": source}}
	# 区別なし（ステージ制など）：nil。
	var plain := _fixture({"scripts": scripts})
	_steps(plain, 2)
	_check(_logged(plain, "role").size() == 2 and _logged(plain, "role")[0] == "role nil",
		"攻め手・守り手の区別が無い戦闘では ai.is_attacker は nil（%s）" % [_logged(plain, "role")])
	# 攻め手は陣営 1 の戦闘：陣営 0 は守り手。
	var siege := _fixture({"scripts": scripts, "extra": {"_attack_team": 1}})
	_steps(siege, 2)
	var roles := _logged(siege, "role")
	_check(roles.size() == 2 and "role false" in roles and "role true" in roles, "攻め手 true・守り手 false（%s）" % [roles])
	var offence := _fixture({"scripts": {"0": {"source": source}}, "extra": {"_attack_team": 0}})
	_steps(offence, 2)
	_check(_logged(offence, "role") == ["role true"], "攻め手の陣営 0 は true（%s）" % [_logged(offence, "role")])
	# battle_event：要求が届き、終えるまで戦闘が止まる。1回の呼び出しで2件目は誤り。
	var sim := _fixture({"scripts": {"0": {"source": source}}})
	sim.auto_finish_battle_events = false
	var seen: Array[String] = []
	sim.battle_event_requested.connect(func(request: Dictionary) -> void: seen.append(String(request.name)))
	_steps(sim, 3)
	var waiting := sim.battle_event_waiting()
	_check(seen == ["ai_talk"] and String(waiting.get("name", "")) == "ai_talk", "ai.battle_event の要求が届く（%s）" % [seen])
	_check(int(waiting.get("unit", -1)) >= 0 and String(waiting.get("skill", "")) in sim.type_ids, "要求のユニット・技は途中保存で使える値")
	var stopped := sim.tick
	_steps(sim, 5)
	_check(sim.tick == stopped, "イベントを待つ間は戦闘が進まない")
	_check(sim.finish_battle_event(int(waiting.seq)), "イベントを終えられる")
	_steps(sim, 3)
	_check(sim.tick > stopped, "終えたら戦闘が進む")
	# ai.say：表示側が台詞を読む設定のときだけ view_events に出る。
	var talk := _fixture({"scripts": {"0": {"source": source}}})
	talk.play_classic_sounds = true
	talk.auto_finish_battle_events = true
	_steps(talk, 2)
	var lines := 0
	for event: Dictionary in talk.view_events:
		if event.get("type") == "line" and String(event.get("text")) == "行くぞ":
			lines += 1
	_check(lines == 1, "ai.say が台詞の知らせになる（%d）" % lines)
	_check(sim.ai_scripts.problems.is_empty(), "誤りが無い（%s）" % [sim.ai_scripts.problems])
	# 1回の呼び出しで2件目の battle_event は誤り：その呼び出しの要求は捨てる。
	var twice_source := "function on_start(ai) ai.battle_event('a') ai.battle_event('b') end"
	var twice := _fixture({"scripts": {"0": {"source": twice_source}}})
	twice.auto_finish_battle_events = false
	_steps(twice, 3)
	_check(twice.battle_event_waiting().is_empty() and not twice.ai_scripts.problems.is_empty(),
		"2件目の battle_event は誤りで、要求は捨てる（%s）" % [twice.ai_scripts.problems])
