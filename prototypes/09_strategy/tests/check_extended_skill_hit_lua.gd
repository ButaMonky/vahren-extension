# 実際の命中ごとに、その技のLuaだけが状態を付けることを確かめる。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const VolleyFlight := preload("res://scripts/strategy/projectile_volley_preview.gd")
const DIRECT := "first_mark"
const FOLLOWUP := "second_mark"
const SOURCE := 'if hit_damage() >= 10 and battle_tick() > 0 then apply_status("first_mark") end'
const FIELD_SOURCE := 'if hit_damage() >= 10 then apply_status("second_mark") end'

var _passed := 0
var _failed := 0


# オートロードの準備後に戦闘を始める。
func _initialize() -> void:
	_run.call_deferred()


# 各系統の実命中、複数回の発動、派生経路を別々に調べる。
func _run() -> void:
	var repeat := Skill.area_burst("群青の波")
	repeat.merge({"pulse_count": 3, "pulse_interval": 0.25, "windup": 0.25}, true)
	var field := Skill.ground_field("星の足跡")
	field.merge({"duration": 1.6, "interval": 0.4}, true)
	for fixture: Array in [
		[Skill.piercing_shot("白い針"), 1],
		[Skill.instant_beam("朝の光"), 1],
		[Skill.ricochet_shot("石の弾"), 1],
		[Skill.chain_shot("雷の鎖"), 1],
		[repeat, 3],
		[field, 3],
	]:
		_check_direct(fixture[0], fixture[1])
	_check_followup(true)
	_check_followup(false)
	_check_resumed_field()
	_check_independent_range_end(false)
	_check_independent_range_end(true)
	_check_flight_field()
	_check_moving_followup_preview()
	_check_child_hit(false)
	_check_child_hit(true)
	_check_child_cancellation_on_transform()
	_check_child_preview()
	_check_child_options_lua()
	_check_field_options_lua()
	_check_terminal_children_lua()
	_check_mixed_followup_lua()
	_check_multi_stage_lua()
	_check_field_expiry_lua()
	print("技の命中Lua拡張　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 範囲外の味方・敵を含む盤面で、本当に当たった刻みの状態を数える。
func _check_direct(skill: Dictionary, expected: int) -> void:
	skill.merge({"on_hit_lua": SOURCE, "on_hit_effect": "poison"}, true)
	_check(Skill.valid(skill), "%s のLuaを作品に保存できる" % skill.name)
	var sim := _battle(skill)
	var target: int = sim.squad_leader[1]
	var ally: int = sim.squad_leader[2]
	var outside: int = sim.squad_leader[3]
	var hits := 0
	var marked := true
	for frame in 90:
		sim.step()
		for hit: int in _hit_flags(sim, target):
			if (hit & 4) == 0:
				continue
			hits += 1
			marked = marked and _has(sim, target, DIRECT)
	if hits < expected:
		print("命中数 %s %d/%d" % [skill.kind, hits, expected])
	_check(hits >= expected and marked, "%s の実命中で毎回Luaの状態が付く" % skill.name)
	_check(not _has(sim, target, "poison") and not _has(sim, ally, DIRECT)
		and not _has(sim, outside, DIRECT), "%s の固定状態・味方・範囲外にLuaが漏れない" % skill.name)


# 飛沫には本体Luaを継がず、派生の円では円自身のLuaを使う。
func _check_followup(direct_script: bool) -> void:
	var shot := Skill.homing_shot("星の弾")
	shot.impact_splash = {"radius": 2.0, "power": 50.0}
	if direct_script:
		shot.on_hit_lua = SOURCE
	var field := Skill.ground_field("星の跡")
	field.on_hit_lua = FIELD_SOURCE
	field.on_hit_effect = "poison"
	var sim := _battle(shot, {"field": field, "delay": 0.5}, Vector2(6.5, 6.45))
	var target: int = sim.squad_leader[1]
	var neighbor: int = sim.squad_leader[3]
	var saw_splash := false
	var saw_field := false
	var primary_matched := false
	for frame in 100:
		sim.step()
		for flag: int in _hit_flags(sim, target):
			if (flag & 4) != 0 and (flag & 24) == 0:
				primary_matched = _has(sim, target, DIRECT) == direct_script and not _has(sim, target, FOLLOWUP)
		for flag: int in _hit_flags(sim, neighbor):
			if (flag & 8) != 0:
				saw_splash = not _has(sim, neighbor, DIRECT) and not _has(sim, neighbor, FOLLOWUP)
			if (flag & 16) != 0:
				saw_field = _has(sim, neighbor, FOLLOWUP) and not _has(sim, neighbor, DIRECT)
		if saw_field:
			break
	_check(primary_matched and saw_splash and saw_field and not _has(sim, neighbor, "poison"),
		"飛沫・本体・派生の設置で別々の判定になる（本体Lua %s）" % str(direct_script))


# 派生の円が出る前の途中保存から再開し、同じ本文だけで次の命中へ進む。
func _check_resumed_field() -> void:
	var shot := Skill.homing_shot("星の弾")
	var field := Skill.ground_field("星の跡")
	field.on_hit_lua = FIELD_SOURCE
	var followup := {"field": field, "delay": 0.5}
	var start := _battle(shot, followup)
	if not _check(start.prepare_checkpoint(), "派生する設置がある戦闘を途中保存できる"):
		return
	var target: int = start.squad_leader[1]
	for frame in 48:
		start.step()
		if not _hit_flags(start, target).is_empty():
			break
	var bytes := start.capture_checkpoint()
	var altered := followup.duplicate(true)
	altered.field.on_hit_lua = SOURCE
	var invalid := _battle(shot, altered)
	_check(not bytes.is_empty() and invalid.prepare_checkpoint() and not invalid.restore_checkpoint(bytes),
		"派生技のLuaを変更した戦闘は途中保存を開けない")
	var resumed := _battle(shot, followup)
	if not _check(resumed.prepare_checkpoint() and resumed.restore_checkpoint(bytes)
		and not _has(resumed, target, FOLLOWUP), "派生技の始まる前から同じ本文で再開する"):
		return
	for frame in 36:
		resumed.step()
		if _has(resumed, target, FOLLOWUP):
			break
	_check(_has(resumed, target, FOLLOWUP) and not _has(resumed, target, DIRECT), "再開後の実命中でも派生技のLuaが実行される")


# 射程切れで残った円の実命中には、その円の効果だけを結び付ける。
func _check_independent_range_end(use_lua: bool) -> void:
	var shot := Skill.homing_shot("水滴の弾")
	shot.distance = 1.0
	shot.on_hit_lua = SOURCE
	var hit_field := Skill.ground_field("着弾の円")
	hit_field.on_hit_lua = SOURCE
	var expiry_field := Skill.ground_field("飛距離切れの円")
	expiry_field.radius = 3.0
	if use_lua:
		expiry_field.on_hit_lua = FIELD_SOURCE
	else:
		expiry_field.on_hit_effect = "chill"
	var sim := _battle(shot, {"field": hit_field, "delay": 0.4, "range_end": {"field": expiry_field, "delay": 0.2}})
	var target: int = sim.squad_leader[1]
	var ally: int = sim.squad_leader[2]
	var saw_expiry := false
	var wrong_hit := false
	for frame in 90:
		sim.step()
		for flag: int in _hit_flags(sim, target):
			saw_expiry = saw_expiry or (flag & Sim.HIT_RANGE_END_FIELD) != 0
			wrong_hit = wrong_hit or (flag & Sim.HIT_RANGE_END_FIELD) == 0
		if saw_expiry:
			break
	var expected := FOLLOWUP if use_lua else "chill"
	_check(saw_expiry and not wrong_hit, "射程切れの円の命中を独立したイベントとして識別する")
	_check(_has(sim, target, expected) and not _has(sim, target, DIRECT) and not _has(sim, ally, expected),
		"射程切れの円に設定した効果だけが敵に付く（Lua %s）" % str(use_lua))


# 弾が飛んでいる間の円は、親の命中や射程切れと別のLuaを評価する。
func _check_flight_field() -> void:
	var shot := Skill.homing_shot("尾を引く光")
	shot.speed = 10.0
	shot.on_hit_lua = SOURCE
	var trail := Skill.ground_field("通り道の光")
	trail.radius = 2.5
	trail.on_hit_lua = FIELD_SOURCE
	var sim := _battle(shot, {"flight": {"field": trail, "interval": 0.1}})
	var target: int = sim.squad_leader[1]
	var saw := false
	for step in 90:
		sim.step()
		for flag: int in _hit_flags(sim, target):
			if (flag & Sim.HIT_FLIGHT_FIELD) != 0:
				saw = not sim.native.get_homing_shots().is_empty()
		if saw:
			break
	_check(saw and _has(sim, target, FOLLOWUP) and not _has(sim, target, DIRECT),
		"親の弾が飛んでいる間の実命中で、飛行中の設置技自身のLuaだけが働く")


# 下見でも標的の移動後に曲がった弾の位置を使い、倒れた標的は射程切れに数えない。
func _check_moving_followup_preview() -> void:
	var shot := Skill.homing_shot("流れる火")
	shot.merge({"reach": 3.0, "speed": 10.0, "distance": 4.0,
		"projectile_volley": {"windup": 0.0, "shot_count": 1, "shot_interval": 0.1, "recovery": 0.1}}, true)
	var trail := Skill.ground_field("火の跡")
	var expiry := Skill.ground_field("消える火")
	var followups := {"flight": {"field": trail, "interval": 0.1},
		"range_end": {"field": expiry, "delay": 0.2}}
	var moving := VolleyFlight.new(shot, 4, false, 1, followups)
	var bent := false
	var terminal := false
	for frame in 55:
		var sample := moving.sample(frame)
		var fields: PackedFloat32Array = sample.fields
		var channels: PackedByteArray = sample.field_channels
		for index in channels.size():
			if channels[index] == 2:
				bent = bent or fields[index * 7 + 2] > VolleyFlight.CASTER.y + 0.01
			elif channels[index] == 1:
				terminal = terminal or sample.shots.is_empty()
	_check(bent and terminal, "標的が動く下見では曲がった弾の座標に派生し、射程切れの遅延も表示する")
	var defeated := VolleyFlight.new(shot, 4, true, 1, followups)
	var before := defeated.sample(3)
	var after := defeated.sample(6)
	var end := defeated.sample(120)
	_check(2 in before.field_channels and after.field_channels == PackedByteArray([2])
		and end.field_channels.is_empty() and defeated.sample(3) == before,
		"標的消失後は新しい円を置かず、消失前に置いたものを巻き戻して確認できる")


# 子弾の本体と親の本体で、命中時に選ぶ処理が独立している。
func _check_child_hit(use_lua: bool) -> void:
	var shot := Skill.homing_shot("弾を生む光")
	shot.merge({"speed": 15.0, "distance": 2.0, "on_hit_lua": SOURCE}, true)
	var child := Skill.homing_shot("小さな光")
	child.merge({"speed": 30.0, "distance": 6.0}, true)
	if use_lua:
		child.on_hit_lua = FIELD_SOURCE
	else:
		child.on_hit_effect = "chill"
	var sim := _battle(shot, {"child": {"projectile": child, "interval": 0.1, "power": 0.5}})
	var target: int = sim.squad_leader[1]
	var saw_child := false
	var saw_parent := false
	for frame in 80:
		sim.step()
		for flag: int in _hit_flags(sim, target):
			saw_child = saw_child or (flag & Sim.HIT_HOMING_CHILD) != 0
			saw_parent = saw_parent or (flag & Sim.HIT_HOMING_CHILD) == 0
		if saw_child:
			break
	var expected := FOLLOWUP if use_lua else "chill"
	_check(saw_child and not saw_parent and _has(sim, target, expected) and not _has(sim, target, DIRECT),
		"子弾に設定した命中効果だけを使う（Lua %s）" % str(use_lua))


func _check_child_cancellation_on_transform() -> void:
	var shot := Skill.homing_shot("弾を生む術者")
	shot.merge({"speed": 15.0, "distance": 2.0}, true)
	var child := Skill.homing_shot("変身前の子弾")
	child.merge({"speed": 30.0, "distance": 6.0, "on_hit_lua": 'apply_status("second_mark")'}, true)
	var sim := _battle(shot, {"child": {"projectile": child, "interval": 0.1, "power": 0.5}})
	var source: int = sim.squad_leader[0]
	var target: int = sim.squad_leader[1]
	var transformed := false
	var cancelled := false
	for frame in 80:
		sim.step()
		if not transformed and 1 in sim.native.get_homing_shot_children():
			transformed = sim.native.transform_unit(source, sim.type_ids.find("guard"))
			cancelled = transformed and sim.native.get_homing_shots().is_empty()
	_check(transformed and cancelled and not _has(sim, target, FOLLOWUP),
		"現行の変身ルールに従い、親弾と子弾を消して旧技を命中させない")


func _check_child_preview() -> void:
	var parent := Skill.homing_shot("遠くに届かない弾")
	parent.merge({"reach": 7.0, "speed": 15.0, "distance": 2.0}, true)
	var child := Skill.homing_shot("遠くへ届く子弾")
	child.merge({"speed": 30.0, "distance": 10.0}, true)
	var preview := VolleyFlight.new(parent, -1, false, 1,
		{"child": {"projectile": child, "interval": 0.1, "power": 0.5}})
	var hit := false
	var parent_hit := false
	for frame in 25:
		var sample := preview.sample(frame)
		hit = hit or sample.child_hit_center != null
		parent_hit = parent_hit or sample.hit_center != null
	_check(hit and not parent_hit, "子弾だけが命中したコマを親弾の命中として下見しない")
	var standard := Skill.homing_shot("既定の追尾弾")
	var misses := VolleyFlight.new(standard, 1, false, 1,
		{"child": {"projectile": child, "interval": 0.1, "power": 0.5},
			"range_end": {"field": Skill.ground_field("飛距離切れの跡"), "delay": 0.2}}, false, true)
	var saw_range_end := false
	var hit_in_miss := false
	for frame in 80:
		var sample := misses.sample(frame)
		saw_range_end = saw_range_end or 1 in sample.field_channels
		hit_in_miss = hit_in_miss or sample.hit_center != null
	_check(saw_range_end and not hit_in_miss, "子弾付きの既定の追尾弾も、射程切れの例では親弾が外れる")


func _check_child_options_lua() -> void:
	var shot := Skill.homing_shot("二つの弾を生む光")
	shot.merge({"speed": 7.5, "distance": 8.0}, true)
	var first := Skill.homing_shot("一番目の印")
	first.merge({"speed": 30.0, "distance": 6.0, "on_hit_lua": 'apply_status("first_mark")'}, true)
	var second := Skill.homing_shot("二番目の印")
	second.merge({"speed": 30.0, "distance": 6.0, "on_hit_lua": 'apply_status("second_mark")'}, true)
	var sim := _battle(shot, {"child": {"projectiles": [first, second], "mode": "together", "interval": 0.1, "power": 0.5}})
	var target: int = sim.squad_leader[1]
	var slots := {}
	for frame in 80:
		sim.step()
		for flags: int in _hit_flags(sim, target):
			if flags & Sim.HIT_HOMING_CHILD:
				slots[Sim.homing_child_slot(flags)] = true
		if slots.size() == 2:
			break
	_check(slots.has(0) and slots.has(1) and _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP),
		"同時発射した子弾は候補番号とそれぞれの命中Luaを保つ")


func _check_field_options_lua() -> void:
	var shot := Skill.homing_shot("二種類の設置技")
	var first := Skill.ground_field("先の印")
	first.on_hit_lua = 'apply_status("first_mark")'
	var second := Skill.ground_field("後の印")
	second.on_hit_lua = 'apply_status("second_mark")'
	var group := {"fields": [first, second], "mode": "together", "time": 0.15}
	var sim := _battle(shot, {"field_choices": {"impact": group}})
	var target: int = sim.squad_leader[1]
	var hit_slots := {}
	for frame in 120:
		sim.step()
		for flags: int in _hit_flags(sim, target):
			if flags & Sim.HIT_IMPACT_FIELD:
				hit_slots[Sim.homing_child_slot(flags)] = true
		if hit_slots.size() == 2:
			break
	_check(hit_slots.has(0) and hit_slots.has(1) and _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP),
		"同時に置いた設置技は候補番号とそれぞれの命中Luaを保つ")


func _check_terminal_children_lua() -> void:
	var first := Skill.homing_shot("終点からの一番目の印")
	first.merge({"speed": 30.0, "distance": 8.0, "on_hit_lua": 'apply_status("first_mark")'}, true)
	var second := Skill.homing_shot("終点からの二番目の印")
	second.merge({"speed": 24.0, "distance": 8.0, "on_hit_lua": 'apply_status("second_mark")'}, true)
	var group := {"projectiles": [first, second], "mode": "together", "power": 0.5}
	for branch: int in [0, 1]:
		var shot := Skill.homing_shot("子弾を出す追尾弾")
		shot.merge({"speed": 15.0, "distance": 8.0 if branch == 0 else 1.0}, true)
		var key := "impact" if branch == 0 else "range_end"
		var sim := _battle(shot, {"child_ends": {key: group}})
		var target: int = sim.squad_leader[1]
		var slots := {}
		for frame in 95:
			sim.step()
			for flags: int in _hit_flags(sim, target):
				if flags & Sim.HIT_HOMING_CHILD:
					slots[Sim.homing_child_slot(flags)] = true
			if slots.size() == 2:
				break
		var first_slot := 8 * (branch + 1)
		_check(slots.has(first_slot) and slots.has(first_slot + 1) and _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP),
			"終点の子弾の条件・候補番号を保ったまま、それぞれの命中Luaを使う")


func _check_mixed_followup_lua() -> void:
	var parent := Skill.homing_shot("混在する派生")
	var field := Skill.ground_field("設置技")
	field.on_hit_lua = 'apply_status("first_mark")'
	var child := Skill.homing_shot("子弾")
	child.on_hit_lua = 'apply_status("second_mark")'
	var group := {"entries": [field, child], "mode": "together", "power": 0.25}
	var sim := _battle(parent, {"mixed": {"impact": group}})
	var target: int = sim.squad_leader[1]
	var both := false
	for frame in 100:
		sim.step()
		both = _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP)
		if both:
			break
	_check(both, "同じ一覧の設置技と子弾が別々の命中Luaを使う")


func _check_multi_stage_lua() -> void:
	var root := Skill.homing_shot("親弾")
	var child := Skill.homing_shot("子弾")
	var grandchild := Skill.homing_shot("孫弾")
	var field := Skill.ground_field("孫弾の設置技")
	root.distance = 1.0
	root.continue_homing_chain = true
	root.range_end_child_followup = {"skill": "child", "power": 0.5}
	child.impact_child_followup = {"skill": "grandchild", "power": 0.5}
	grandchild.impact_followup = {"skill": "field", "delay": 0.05}
	grandchild.on_hit_lua = 'apply_status("first_mark")'
	field.on_hit_lua = 'apply_status("second_mark")'
	var skills := {"root": root, "child": child, "grandchild": grandchild, "field": field}
	var resolved := Skill.resolve_impact_followup(root, skills, {})
	_check(resolved.get("chain_profiles", []).size() == 2, "作者の参照から孫弾と設置技まで凍結する")
	var sim := _battle(root, resolved)
	var target: int = sim.squad_leader[1]
	var observed := {}
	for frame in 120:
		sim.step()
		for flags: int in _hit_flags(sim, target):
			var slot := Sim.homing_chain_slot(flags)
			if slot >= 0:
				observed[slot] = true
		if observed.size() == 2 and _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP):
			break
	_check(observed.size() == 2 and _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP),
		"孫弾とその設置技は独立した候補番号と命中Luaを使う")
	grandchild.impact_child_followup = {"skill": "child", "power": 0.5}
	_check("循環" in Skill.impact_followup_problem(root, skills, {})
		and Skill.resolve_impact_followup(root, skills, {}).is_empty(),
		"子弾の連鎖を戻る参照は作者画面の検査で止める")

	root.erase("continue_homing_chain")
	_check(not Skill.resolve_impact_followup(root, skills, {}).has("chain_profiles"),
		"連鎖を有効にしていない旧方式では子弾自身から派生しない")
	root.continue_homing_chain = true
	grandchild.erase("impact_child_followup")
	var previous := grandchild
	for index in 3:
		var id := "extra_%d" % index
		var extra := Skill.homing_shot(id)
		previous.impact_child_followup = {"skill": id, "power": 0.5}
		skills[id] = extra
		previous = extra
	_check("4段" in Skill.impact_followup_problem(root, skills, {}),
		"4段を超える連鎖を作者画面の検査で止める")


func _check_field_expiry_lua() -> void:
	var field := Skill.ground_field("消える設置技")
	field.duration = 0.2
	field.interval = 0.1
	field.field_expiry_followup = {"skills": ["child", "second"], "mode": "together", "power": 0.5}
	var child := Skill.homing_shot("消えた後の弾")
	child.on_hit_lua = 'apply_status("first_mark")'
	var second := Skill.ground_field("消えた後の設置技")
	second.on_hit_lua = 'apply_status("second_mark")'
	var skills := {"first": field, "child": child, "second": second}
	var route := Skill.resolve_impact_followup(field, skills, {})
	_check(route.get("ground_root", -1) == 0 and route.get("chain_profiles", []).size() == 1, "設置技の消滅候補を出撃用に固定する")
	var sim := _battle(field, route)
	var target: int = sim.squad_leader[1]
	var tagged := {}
	for frame in 120:
		sim.step()
		for flags: int in _hit_flags(sim, target):
			var slot := Sim.homing_chain_slot(flags)
			if slot >= 0:
				tagged[slot] = true
		if tagged.size() == 2 and _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP):
			break
	_check(tagged.size() == 2 and _has(sim, target, DIRECT) and _has(sim, target, FOLLOWUP),
		"消えて出た弾と設置技がそれぞれの命中Luaを実行する")
	var parent := Skill.homing_shot("先に当たる弾")
	parent.impact_followup = {"skill": "first", "delay": 0.15}
	skills.parent = parent
	var parent_route := Skill.resolve_impact_followup(parent, skills, {})
	_check(parent_route.get("chain_profiles", []).size() == 1 and parent_route.field.get("homing_chain_profile") == 0,
		"別の技から置いた設置技にも終了時の設定を引き継ぐ")
	second.field_expiry_followup = {"skills": ["first"], "mode": "ordered", "power": 0.5}
	_check("循環" in Skill.impact_followup_problem(field, skills, {}),
		"設置技を経由して元の技へ戻る設定は検査で検出する")


# C++が出したイベントを読み、画面に見える光で命中を推定しない。
func _hit_flags(sim: Sim, target: int) -> Array[int]:
	var records: PackedFloat32Array = sim.native.get_events()
	var flags: Array[int] = []
	for i in range(0, records.size(), 5):
		if int(records[i]) == 0 and int(records[i + 1]) == sim.squad_leader[0] and int(records[i + 2]) == target:
			flags.append(int(records[i + 3]))
	return flags


# 効果の番号だけを取り出し、残り時間と重なり数を飛ばす。
func _has(sim: Sim, unit: int, effect: String) -> bool:
	var states: PackedInt32Array = sim.native.get_unit_effects(unit)
	for i in range(0, states.size(), 3):
		if states[i] == sim.effect_ids.find(effect):
			return true
	return false


# 作品で割り当てた人材の技と同じ BattleSim.setup の入口を使う。
func _battle(skill: Dictionary, followup := {}, neighbor := Vector2(9.5, 10.5)) -> Sim:
	var stage := {"squads": [
		{"team": 0, "leader": "caster", "x": 3.5, "y": 5.5, "facing": [1, 0], "hold": true,
			"troops": [], "leader_skill": skill},
		{"team": 1, "leader": "guard", "x": 6.5, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "guard", "x": 6.5, "y": 4.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "guard", "x": neighbor.x, "y": neighbor.y, "facing": [-1, 0], "hold": true, "troops": []},
	]}
	if not followup.is_empty():
		stage.squads[0].leader_impact_followup = followup
	var data := Loader.load_all(Loader.load_json("res://data/stage_motion.json"))
	var stock: Dictionary = data.units
	var units := {
		"caster": stock.archer.merged({"hp": 250.0, "atk": 20.0, "def": 0.0, "speed": 0.0,
			"range": 7.0, "radius": 0.25, "cooldown": 8.0}, true),
		"guard": stock.soldier.merged({"hp": 250.0, "atk": 0.0, "def": 0.0, "speed": 0.0,
			"range": 0.01, "radius": 0.25}, true),
	}
	var rules: Dictionary = data.rules.duplicate(true)
	rules.damage_random = 0.0
	var map := Map.new()
	map.setup(Map.blank_dict(14, 14), data.terrains, rules, data.objects)
	var effects: Dictionary = data.effects.duplicate(true)
	for id: String in [DIRECT, FOLLOWUP]:
		effects[id] = {"name": id, "duration_sec": 8.0, "period_sec": 1.0}
	var catalog := {"format": "vahren-effects", "version": 2, "effects": effects}
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 175, [], catalog, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
