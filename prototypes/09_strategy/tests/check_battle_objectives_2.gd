# 勝ち条件の第2段・第3段の判定（物を壊す・取る、区域を占領する）を画面なしで確かめる。
#   docs/codex/tasks/BATTLE-OBJECTIVES-2.md §7 ① の 1〜12。小さな戦場を作り、部隊を動かして成立の刻みを見る。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Objectives := preload("res://scripts/battle_objectives.gd")
const ActiveBattle := preload("res://scripts/strategy/active_battle_save.gd")
const SEED := 1436
const GATE := Vector2i(6, 10)
const TREE := Vector2i(8, 1)
const ALTAR := Vector2i(10, 6)
const KEEP := Rect2i(14, 1, 4, 4)   # 区域「本丸」（14,1）〜（17,4）

var _ok := 0
var _ng := 0
var _data := {}


func _initialize() -> void:
	_data = Loader.load_all()
	_check_shapes()
	_check_omitted()
	_check_destroy_structure()
	_check_destroy_scenery()
	_check_take_point()
	_check_hold()
	_check_hold_pause()
	_check_fixed_not_counted()
	_check_simultaneous()
	_check_warnings()
	_check_checkpoint()
	_check_rewind()
	_check_switch_map()
	print("勝ち条件 第2・3段の試験　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _check(condition: bool, label: String) -> bool:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("失敗：", label)
	return condition


# 小さな戦場（20×12）。部隊：0 攻め側の動く者、1 攻め側の弓（options.archer のときだけ近くに置く）、
#   2 守り側の硬い的（遠くで待機）、3 守り側の動く者。物：門（守り側の耐久物）、木（景観物）、石（耐久なし）、
#   見張り台（攻め側の耐久物、options.post のとき本丸の中）。地点「祭壇」、区域「本丸」。
func _fixture(objectives: Array, options := {}) -> Sim:
	var doc := Map.blank_dict(20, 12)
	doc.objects = [
		{"id": "ob_gate", "x": GATE.x, "y": GATE.y, "team": 1, "event_name": "門"},
		{"id": "ob_tree", "x": TREE.x, "y": TREE.y, "event_name": "木"},
		{"id": "ob_stone", "x": 1, "y": 10, "event_name": "石"},
	]
	if options.get("post", false):
		doc.objects.append({"id": "ob_post", "x": 15, "y": 2, "team": 0, "event_name": "見張り台"})
	if options.get("burn", false):
		doc.zones = [{"effect": "burn", "shape": "circle", "center": [TREE.x + 0.5, TREE.y + 0.5], "radius": 0.1}]
	doc.points = {"祭壇": [ALTAR.x, ALTAR.y]}
	doc.areas = {"本丸": [[KEEP.position.x, KEEP.position.y], [KEEP.end.x - 1, KEEP.end.y - 1]]}
	var definitions: Dictionary = _data.objects.duplicate()
	definitions.ob_gate = {"hp": 60, "armor": 0, "passable": false, "siege_target": true}
	definitions.ob_tree = {"hp": 20, "scenery": true, "burnable": true, "passable": true}
	definitions.ob_stone = {"passable": true}
	definitions.ob_post = {"hp": 100000, "armor": 0, "passable": true}
	var mover := {"hp": 1000, "atk": 0, "move": "foot", "range": 0, "ranged": true, "radius": 0.25, "speed": 2.0}
	var archer := {"hp": 100, "atk": 20, "move": "foot", "range": 5, "radius": 0.25, "speed": 0.0,
		"ranged": true, "cooldown": 0.3, "homing_shot": {"speed": 1.5, "distance": 8.0}}
	var defs := {"mover": mover, "archer": archer, "tank": mover.merged({"speed": 0.0, "hp": 100000}, true)}
	var archer_at: Vector2 = Vector2(2.5, 10.5) if options.get("archer", false) else Vector2(0.5, 0.5)
	var stage := {"map": "maps/st_field.json", "_owners": ["hero", "", "", "guard"], "squads": [
		{"team": 0, "leader": "mover", "troops": [], "x": 2.5, "y": 2.5, "facing": [1, 0], "mark": "先頭"},
		{"team": 0, "leader": "archer" if options.get("archer", false) else "tank", "troops": [],
			"x": archer_at.x, "y": archer_at.y, "facing": [1, 0], "hold": true},
		{"team": 1, "leader": "tank", "troops": [], "x": 18.5, "y": 10.5, "facing": [-1, 0], "hold": true},
		{"team": 1, "leader": "mover", "troops": [], "x": 2.5, "y": 6.5, "facing": [1, 0]}],
		Objectives.RULE_FIELD: objectives}
	var rules: Dictionary = _data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	if options.has("rewind"):
		rules["battle_rewind"] = options.rewind
	var map := Map.new()
	map.setup(doc, _data.terrains, _data.rules, definitions)
	var sim := Sim.new()
	sim.setup(map, stage, defs, rules, SEED, [], _data.effects, _data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _hold(seconds: int, winner := "attack") -> Dictionary:
	return {"kind": "hold", "area": "本丸", "seconds": seconds, "winner": winner}


func _cell(sim: Sim, squad: int) -> Vector2i:
	return Vector2i(sim.pos[sim.squad_leader[squad]].floor())


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# 部隊 squad が区域に入るまで進める。入った刻みを返す（入れなければ -1）。
func _until_inside(sim: Sim, squad: int, limit := 1200) -> int:
	while sim.winner == -1 and sim.tick < limit:
		sim.step()
		if KEEP.has_point(_cell(sim, squad)):
			return sim.tick
	return -1


# 1：形の検査。
func _check_shapes() -> void:
	var examples := [
		{"kind": "defeat", "person": "hero_01", "winner": "defend"},
		{"kind": "destroy", "object": "北の門", "winner": "attack"},
		{"kind": "take", "object": "宝箱", "winner": "attack"},
		{"kind": "take", "point": "祭壇", "seconds": 5, "range": 1, "winner": "attack"},
		{"kind": "hold", "area": "本丸", "seconds": 30, "winner": "attack"},
		{"kind": "hold", "area": "橋", "seconds": 60, "winner": "defend"}]
	_check(Objectives.valid(examples), "§1.1 の例6件は有効")
	var bad := [
		{"kind": "destroy", "winner": "attack"},
		{"kind": "take", "object": "宝箱", "point": "祭壇", "winner": "attack"},
		{"kind": "take", "winner": "attack"},
		{"kind": "hold", "area": "本丸", "winner": "attack"},
		{"kind": "hold", "area": "本丸", "seconds": 0, "winner": "attack"},
		{"kind": "hold", "area": "本丸", "seconds": 1.5, "winner": "attack"},
		{"kind": "take", "point": "祭壇", "range": 9, "winner": "attack"},
		{"kind": "destroy", "object": "門", "area": "本丸", "winner": "attack"},
		{"kind": "capture", "area": "本丸", "winner": "attack"}]
	for entry: Dictionary in bad:
		_check(not Objectives.valid_entry(entry), "無効な条件：%s" % str(entry))
	_check(Objectives.valid_entry({"kind": "hold", "area": "本丸", "seconds": 30.0, "winner": "attack"}),
		"JSON の小数点つきの整数（30.0）は秒数として有効")


# 2：勝ち条件の無い戦闘は今と同じ。成立しない条件があっても勝者・刻みは同じ。
func _check_omitted() -> void:
	var plain := _finish_stage(null)
	var again := _finish_stage(null)
	_check(plain.winner == again.winner and plain.tick == again.tick, "条件の無い戦闘は同じ種で同じ結果（%d 刻み）" % plain.tick)
	var never := _finish_stage([{"kind": "hold", "area": "無い区域", "seconds": 5, "winner": "attack"}])
	_check(never.winner == plain.winner and never.tick == plain.tick, "成立しない条件だけなら勝者・刻みは同じ")


func _finish_stage(objectives: Variant) -> Dictionary:
	var stage: Dictionary = Loader.load_json("res://data/stage.json")
	if objectives != null:
		stage[Objectives.RULE_FIELD] = objectives
	var sim = ActiveBattle.make_sim(Loader.load_all(stage), 7, stage)
	while sim.winner == -1 and sim.tick < 20000:
		sim.step()
	return {"winner": sim.winner, "tick": sim.tick}


# 3：耐久物の門を攻め側の弓が壊した刻みで攻め側の勝ち。
func _check_destroy_structure() -> void:
	var sim := _fixture([{"kind": "destroy", "object": "門", "winner": "attack"}], {"archer": true})
	var k := -1
	for i in sim.structures.list.size():
		if String(sim.structures.list[i].ob.get("event_name", "")) == "門":
			k = i
	if not _check(k >= 0, "門が耐久物として登録される"):
		return
	var broken_at := -1
	while sim.winner == -1 and sim.tick < 3000:
		sim.step()
		if broken_at < 0 and String(sim.structures.list[k].state) == "broken":
			broken_at = sim.tick
	_check(broken_at > 0 and sim.tick == broken_at and sim.winner == 0,
		"門が壊れた刻みに攻め側の勝ち（壊れ %d、決着 %d、勝者 %d）" % [broken_at, sim.tick, sim.winner])
	_check(sim.objective_result.get("kind") == "destroy" and sim.objective_result.get("index") == 0, "決着の理由は destroy")


# 4：景観物の木の体力が 0 になった刻みで成立。
func _check_destroy_scenery() -> void:
	var sim := _fixture([{"kind": "destroy", "object": "木", "winner": "attack"}], {"burn": true})
	var k := -1
	for i in sim.scenery.list.size():
		if String(sim.scenery.list[i].ob.get("event_name", "")) == "木":
			k = i
	if not _check(k >= 0, "木が景観物として登録される"):
		return
	var zero_at := -1
	while sim.winner == -1 and sim.tick < 3000:
		sim.step()
		if zero_at < 0 and float(sim.scenery.list[k].hp) <= 0.0:
			zero_at = sim.tick
	_check(zero_at > 0 and sim.tick == zero_at and sim.winner == 0,
		"木の体力が0になった刻みに成立（0 %d、決着 %d）" % [zero_at, sim.tick])


# 5：地点を取る（0秒）。範囲に入った刻みに成立し、1つ外では成立しない。
func _check_take_point() -> void:
	var take := {"kind": "take", "point": "祭壇", "seconds": 0, "range": 1, "winner": "attack"}
	var sim := _fixture([take])
	sim.order_move(0, Vector2(ALTAR.x + 0.5, ALTAR.y + 0.5))
	var reached := -1
	while sim.winner == -1 and sim.tick < 1200:
		sim.step()
		var c := _cell(sim, 0)
		if reached < 0 and maxi(absi(c.x - ALTAR.x), absi(c.y - ALTAR.y)) <= 1:
			reached = sim.tick
	_check(reached > 0 and sim.tick == reached and sim.winner == 0 and sim.objective_result.get("kind") == "take",
		"範囲に入った刻みに攻め側の勝ち（入 %d、決着 %d）" % [reached, sim.tick])
	var outside := _fixture([take])
	outside.order_move(0, Vector2(ALTAR.x + 0.5, ALTAR.y - 1.5))
	var nearest := 99
	for i in 600:
		outside.step()
		var c := _cell(outside, 0)
		nearest = mini(nearest, maxi(absi(c.x - ALTAR.x), absi(c.y - ALTAR.y)))
	_check(nearest == 2 and outside.winner == -1, "範囲の1つ外（距離 %d）では成立しない" % nearest)


# 6：区域に入ってから秒数×刻みの速さで成立。
func _check_hold() -> void:
	var sim := _fixture([_hold(3)])
	sim.order_move(0, Vector2(15.5, 2.5))
	var entered := _until_inside(sim, 0)
	if not _check(entered > 0, "攻め側が本丸に入る"):
		return
	while sim.winner == -1 and sim.tick < entered + 400:
		sim.step()
	var need := 3 * sim.rate()
	var took := sim.tick - entered + 1
	_check(sim.winner == 0 and absi(took - need) <= 1, "入ってから %d 刻みで成立（必要 %d）" % [took, need])
	_check(sim.objective_result.get("kind") == "hold", "決着の理由は hold")


# 6：守り側が入ると止まり、攻め側が全員出ると 0 に戻る。
func _check_hold_pause() -> void:
	var sim := _fixture([_hold(30)])
	sim.order_move(0, Vector2(15.5, 2.5))
	if not _check(_until_inside(sim, 0) > 0, "攻め側が本丸に入る（止まる試験）"):
		return
	sim.order_move(3, Vector2(16.5, 3.5))
	var defender_in := _until_inside(sim, 3)
	if not _check(defender_in > 0 and sim.winner == -1, "守り側も本丸に入る"):
		return
	var rows := sim.objective_progress_rows()
	var before: int = rows[0].ticks if rows.size() == 1 else -1
	_steps(sim, 60)
	rows = sim.objective_progress_rows()
	_check(before > 0 and rows.size() == 1 and rows[0].ticks == before and rows[0].need_ticks == 30 * sim.rate()
		and rows[0].name == "本丸" and rows[0].kind == "hold" and rows[0].winner == "attack",
		"両方いる間は進みが止まる（%d）" % before)
	sim.order_move(0, Vector2(8.5, 2.5))
	while sim.tick < defender_in + 900 and KEEP.has_point(_cell(sim, 0)):
		sim.step()
	sim.step()
	_check(not KEEP.has_point(_cell(sim, 0)) and sim._objective_progress[0] == 0 and sim.objective_progress_rows().is_empty(),
		"攻め側が全員出ると進みは 0 に戻る")


# 7：区域の中に攻め側の耐久物だけがあっても進まない。
func _check_fixed_not_counted() -> void:
	var sim := _fixture([_hold(1)], {"post": true})
	var found := false
	for s: Dictionary in sim.structures.list:
		if String(s.ob.get("event_name", "")) == "見張り台" and sim.team[s.unit] == 0:
			found = true
	_check(found, "見張り台は攻め側の耐久物")
	_steps(sim, 90)
	_check(sim._objective_progress[0] == 0 and sim.winner == -1, "耐久物だけでは占領が進まない")


# 8：同じ刻みに攻め側の勝ちと守り側の勝ちが成立したら守り側。両方攻め側なら攻め側。
func _check_simultaneous() -> void:
	var mixed := _fixture([{"kind": "destroy", "object": "木", "winner": "attack"},
		{"kind": "destroy", "object": "木", "winner": "defend"}], {"burn": true})
	_run_out(mixed)
	_check(mixed.winner == 1 and mixed.objective_result.get("index") == 1, "相打ちは守り側の勝ち（勝者 %d）" % mixed.winner)
	var both := _fixture([{"kind": "destroy", "object": "木", "winner": "attack"},
		{"kind": "destroy", "object": "木", "winner": "attack"}], {"burn": true})
	_run_out(both)
	_check(both.winner == 0 and both.objective_result.get("index") == 0,
		"両方攻め側の勝ちなら攻め側（勝者 %d、理由 %s）" % [both.winner, str(both.objective_result)])


func _run_out(sim: Sim) -> void:
	while sim.winner == -1 and sim.tick < 3000:
		sim.step()


# 9：存在しない名前の警告は1件ずつ、同じ戦闘で増えない。人材の欠場は警告しない。
func _check_warnings() -> void:
	var sim := _fixture([
		{"kind": "destroy", "object": "無い物", "winner": "attack"},
		{"kind": "take", "point": "無い地点", "winner": "attack"},
		{"kind": "hold", "area": "無い区域", "seconds": 5, "winner": "attack"},
		{"kind": "defeat", "mark": "無い目印", "winner": "attack"},
		{"kind": "destroy", "object": "石", "winner": "attack"},
		{"kind": "take", "object": "無い宝", "winner": "attack"},
		{"kind": "defeat", "person": "nobody", "winner": "attack"},
		{"kind": "defeat", "mark": "先頭", "winner": "defend"}])
	var w := sim.objective_warnings
	_check(w.size() == 6, "警告は6件（%d）：%s" % [w.size(), str(w)])
	_check(w.size() == 6 and w[0].contains("物「無い物」") and w[1].contains("地点「無い地点」") and w[2].contains("区域「無い区域」")
		and w[3].contains("目印「無い目印」") and w[4].contains("「石」") and w[5].contains("物「無い宝」")
		and w[0].begins_with("勝ち条件 1 番目：") and w[4].contains("耐久"), "警告の文に番号・種類・名前が入る")
	_steps(sim, 30)
	sim.switch_map(Map.blank_dict(20, 12), [], "keep")
	_steps(sim, 30)
	_check(sim.objective_warnings.size() == 6 and sim.winner == -1, "戦闘中・地図の切り替え後に警告は増えない")


# 10：途中保存に進みが入り、条件の数が違う記録は読めない。
func _check_checkpoint() -> void:
	var sim := _fixture([_hold(30)])
	var reader := _fixture([_hold(30)])
	var other := _fixture([_hold(30), _hold(40)])
	if not _check(sim.prepare_checkpoint() and reader.prepare_checkpoint() and other.prepare_checkpoint(), "保存の準備"):
		return
	var plain := sim.capture_checkpoint()
	var plain_state: Dictionary = bytes_to_var(plain.slice(0, plain.size() - 32))
	_check(plain_state.version == 5 and not plain_state.has("objective_progress"), "進みが無いうちは今と同じ版5")
	sim.order_move(0, Vector2(15.5, 2.5))
	_until_inside(sim, 0)
	_steps(sim, 40)
	var progress: int = sim._objective_progress[0]
	var bytes := sim.capture_checkpoint()
	if not _check(not bytes.is_empty(), "占領中に保存できる：%s" % sim.checkpoint_problem):
		return
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 7 and state.objective_progress == PackedInt32Array([progress]) and not state.has("rewound_ticks"),
		"占領の進みがあれば版7で残す")
	_check(reader.restore_checkpoint(bytes) and reader._objective_progress[0] == progress and reader.tick == sim.tick,
		"読み込むと進みが同じ（%d）" % progress)
	sim.step()
	reader.step()
	_check(reader._objective_progress[0] == sim._objective_progress[0], "読み込んだ後も同じように進む")
	var before_tick := other.tick
	_check(not other.restore_checkpoint(bytes) and other.tick == before_tick and other._objective_progress == PackedInt32Array([0, 0]),
		"条件の数が違う記録は読めず、今の状態は変わらない")
	_check(reader.restore_checkpoint(plain) and reader._objective_progress[0] == 0, "版5の保存は進み 0 で読める")


# 11：巻き戻すと進みも戻る（#1447：保存した時へ戻す。倒れる代わりに戻す処理を直接呼ぶ）。
func _check_rewind() -> void:
	var sim := _fixture([_hold(30)])
	sim._start_rewind()
	if not _check(sim._rewind != null, "巻き戻しの保存の係を作る"):
		return
	sim.order_move(0, Vector2(15.5, 2.5))
	_until_inside(sim, 0)
	for i in 100:
		sim.step()
	var holder: int = sim.squad_leader[0]
	_check(sim.request_rewind_save(holder), "保存を受け付ける")
	sim.step()
	var saved: int = sim._objective_progress[0]
	for i in 100:
		sim.step()
	var now: int = sim._objective_progress[0]
	sim._rewind_restore(holder)
	var back: int = sim._objective_progress[0]
	_check(back < now and back == saved, "進みも保存の時点へ戻る（%d → %d、保存 %d）" % [now, back, saved])


# 12：地図の切り替えで進みは 0、新しい地図に無い区域の条件は成立しない。
func _check_switch_map() -> void:
	var sim := _fixture([_hold(2)])
	sim.order_move(0, Vector2(15.5, 2.5))
	_until_inside(sim, 0)
	_steps(sim, 20)
	_check(sim._objective_progress[0] > 0, "切り替え前は進んでいる")
	sim.switch_map(Map.blank_dict(20, 12), [], "keep")
	_check(sim._objective_progress[0] == 0, "切り替え直後の進みは 0")
	_steps(sim, 150)
	_check(sim.winner == -1 and sim._objective_progress[0] == 0, "新しい地図に無い区域の条件は成立しない")
	var again := _fixture([_hold(2)])
	again.order_move(0, Vector2(15.5, 2.5))
	_until_inside(again, 0)
	_steps(again, 20)
	var next := Map.blank_dict(20, 12)
	next.areas = {"本丸": [[KEEP.position.x, KEEP.position.y], [KEEP.end.x - 1, KEEP.end.y - 1]]}
	again.switch_map(next, [], "keep")
	var start := again.tick
	_check(again._objective_progress[0] == 0, "同じ名前の区域がある地図でも、切り替え直後は 0 から")
	_run_out(again)
	_check(again.winner == 0 and again.tick - start >= 2 * again.rate() - 1, "切り替え後に数え直して成立")
