extends SceneTree

const Sim := preload("res://scripts/battle_sim.gd")
const Map := preload("res://scripts/battle_map.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")
const DESTINATION := Vector2(19.5, 12.5)
const PERSON := "harbor_guard"
var passed := 0
var failed := 0
var data: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	data = Loader.load_all()
	var track := _move()
	var marks := Schema.marks(track)
	_check(marks.size() == 1 and marks[0][2] == 0.2, "移動命令をタイムラインで置ける")
	var sim := _fixture([track])
	var restored := _fixture([track])
	_check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "同じ戦場で保存と再開を準備")
	_advance(sim, 5)
	_check(not sim.squad_goal[0].is_equal_approx(DESTINATION), "指定時刻より前に動かさない")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "命令の前の状態から再開")
	sim.step()
	restored.step()
	_check(sim.squad_goal[0].is_equal_approx(DESTINATION), "指定の刻みで区域の中心へ移動命令")
	_check(restored.checksum() == sim.checksum(), "再開後も同じ刻みに同じ命令")
	var origin: Vector2 = sim.pos[0]
	_advance(sim, 33)
	_check(sim.pos[0].distance_to(DESTINATION) < origin.distance_to(DESTINATION), "実際に部隊が前進")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "命令を受けた後も保存と再開")
	var alternate := Vector2(7.5, 20.5)
	restored.order_move(0, alternate)
	_advance(restored, 36)
	_check(restored.squad_goal[0].is_equal_approx(alternate), "済んだ命令を再発行しない")
	var zero := _fixture([_move(0.0)], true, {"lua": "return battle_tick() == 3"})
	_advance(zero, 2)
	_check(not zero.squad_goal[0].is_equal_approx(DESTINATION), "Lua条件が成立するまで待機")
	zero.step()
	_check(zero.squad_goal[0].is_equal_approx(DESTINATION), "条件成立でおまかせ側にも移動命令")
	for invalid: Dictionary in [_move(0.0, "absent"), _move(0.0, PERSON, "unknown"), _move(-1.0)]:
		var other := _fixture([invalid])
		other.step()
		_check(not other.squad_goal[0].is_equal_approx(DESTINATION), "欠場・欠損・負の時刻を飛ばす")
	var duplicate := _fixture([_move(0.0)], false, {}, PERSON)
	duplicate.step()
	_check(not duplicate.squad_goal[0].is_equal_approx(DESTINATION), "同じ人材が複数の部隊にいる場合は送らない")
	var defeated := _fixture([_move()])
	defeated.native.add_hazard({"shape": "circle", "center": defeated.pos[0], "radius": 0.1,
		"t0": 1, "t1": 2, "dps": 300000.0})
	_advance(defeated, 6)
	_check(defeated.battle_person_state(PERSON) == "defeated" and
		not defeated.squad_goal[0].is_equal_approx(DESTINATION), "本人の戦闘不能後は後任の隊長を動かさない")
	_deadline()
	_scripted_skill()
	_scripted_area_skill()
	_explicit_profile()
	_scripted_other_skill()
	_scripted_squad_skill()
	_defeated_skill()
	if DisplayServer.get_name() != "headless":
		await _author()
	print("戦闘台本の部隊移動　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


# 時間切れ直前の変更、再開をまたぐ順序、同じ刻みの加減を確かめる。
func _deadline() -> void:
	var extend := {"type": "deadline_change", "at": 1.0, "seconds": 2}
	var shorten := {"type": "deadline_change", "at": 1.5, "seconds": -1}
	var bad := {"type": "deadline_change", "at": 0.1, "seconds": "30"}
	var tracks := [extend, shorten, bad]
	var authored := Schema.make("deadline_change", 1.0, Map.new())
	var marks := Schema.marks(extend)
	_check(authored.has("seconds") and marks.size() == 1 and marks[0][2] == 1.0,
		"制限時間の変更をタイムラインで作成できる")
	var sim := _fixture(tracks, false, {}, "enemy", 1)
	var restored := _fixture(tracks, false, {}, "enemy", 1)
	_check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "時間変更つきの保存を準備")
	_advance(sim, 29)
	_check(sim.time_limit_ticks() == 30 and sim.remaining_seconds() == 1, "不正な秒数は無視し、変更前は残り1秒")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "延長前の保存を開く")
	sim.step()
	restored.step()
	_check(sim.winner == -1 and sim.time_limit_ticks() == 90 and restored.time_limit_ticks() == 90
		and sim.remaining_seconds() == 2, "時間切れの刻みに延長し、両方の残り時間に反映")
	var after := _fixture(tracks, false, {}, "enemy", 1)
	_check(after.prepare_checkpoint() and after.restore_checkpoint(sim.capture_checkpoint())
		and after.time_limit_ticks() == 90, "延長済みの期限は新しい戦闘を用意しても復元できる")
	_advance(after, 59)
	_check(after.time_limit_ticks() == 60 and after.winner == -1, "短縮を一度だけ適用し、新しい期限直前も進行中")
	after.step()
	_check(after.tick == 60 and after.winner == 2, "短縮後の期限に防衛側勝利")
	var immediate := _fixture([{"type": "deadline_change", "at": 0.2, "seconds": -90}], false, {}, "enemy", 1)
	_advance(immediate, 7)
	_check(immediate.tick == 6 and immediate.winner == 2, "残り時間を超える短縮はその刻みで時間切れ")
	var combined := _fixture([{"type": "deadline_change", "at": 0.2, "seconds": -90},
		{"type": "deadline_change", "at": 0.2, "seconds": 2}], false, {}, "enemy", 1)
	_advance(combined, 7)
	_check(combined.winner == -1 and combined.time_limit_ticks() == 66, "同時刻の複数変更をトラック順に適用")


# 予備隊に敵を指名し、着任と同じ刻みに割り当てた技を始める。
func _scripted_skill() -> void:
	var order := {"type": "person_skill", "at": 0.2, "person": PERSON, "target": "captain"}
	var marks := Schema.marks(order)
	_check(marks.size() == 1 and marks[0][2] == 0.2, "発技命令を◆で表示")
	var sim := _skill_fixture(order)
	var resumed := _skill_fixture(order)
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "発技の保存を準備")
	_advance(sim, 5)
	_check(sim.pending_reserve(PERSON) and resumed.restore_checkpoint(sim.capture_checkpoint()), "着任・発技の直前から再開")
	sim.step()
	resumed.step()
	var caster_squad: int = sim.stage_squad_ids[0]
	_check(caster_squad >= 0 and sim.native.get_projectile_volleys().size() > 0
		and resumed.checksum() == sim.checksum(), "着任と同じ刻みに技の溜めに入る")
	var winding := _skill_fixture(order)
	_check(winding.prepare_checkpoint() and winding.restore_checkpoint(sim.capture_checkpoint()), "溜めの途中から再開")
	_advance(sim, 14)
	_advance(winding, 14)
	var in_flight: PackedVector2Array = sim.native.get_homing_shots()
	_check(not in_flight.is_empty() and sim.checksum() == winding.checksum(), "指定の技が飛翔し、溜めから再開しても一致")
	var flying := _skill_fixture(order)
	_check(flying.prepare_checkpoint() and flying.restore_checkpoint(sim.capture_checkpoint()), "飛翔の途中から再開")
	var decoy: int = sim.squad_members[sim.stage_squad_ids[1]][0]
	var captain: int = sim.squad_members[sim.stage_squad_ids[2]][0]
	var first_hit := -1
	var hits := 0
	var marked := false
	for tick in range(14, 55):
		sim.step()
		flying.step()
		var events: PackedFloat32Array = sim.native.get_events()
		for i in range(0, events.size(), 5):
			if int(events[i]) == 0 and int(events[i + 1]) == sim.squad_members[caster_squad][0]:
				if first_hit < 0:
					first_hit = int(events[i + 2])
				hits += 1
		var effect := flying.effect_ids.find("script_mark")
		var states: PackedInt32Array = flying.native.get_unit_effects(captain)
		for i in range(0, states.size(), 3):
			marked = marked or states[i] == effect
	_check(marked, "飛翔中の保存から再開しても、指定の相手に命中Luaが効く")
	_check(first_hit == captain and hits == 1 and sim.hp[decoy] == flying.hp[decoy]
		and sim.checksum() == flying.checksum(), "囮より先に指定相手だけに一度命中し、再開結果も一致")
	var declined := _skill_fixture(order, "return false")
	_advance(declined, 20)
	_check(declined.native.get_homing_shots().is_empty() and declined.native.get_projectile_volleys().is_empty(),
		"発動条件Luaが偽なら台本からも撃たない")
	var cooling := _skill_fixture(order, "", 10.0)
	_advance(cooling, 6)
	_check(cooling.native.get_projectile_volleys().is_empty(), "再使用待ちの術者へ強制発技しない")
	var too_far := _skill_fixture(order, "", 0.02, Vector2(36.5, 25.5))
	_advance(too_far, 6)
	_check(too_far.native.get_projectile_volleys().is_empty(), "指定相手が射程外なら近くの囮へ発技を差し替えない")


# 空の区域を狙っても人材の有無に左右されない。連射の途中保存も確認する。
func _scripted_area_skill() -> void:
	var order := {"type": "person_skill_area", "at": 0.2, "person": PERSON, "area": "aim"}
	var marks := Schema.marks(order)
	_check(marks.size() == 1 and marks[0][2] == 0.2, "区域への発技をタイムラインに置く")
	var field := {"name": "区域の印", "kind": "ground_field", "reach": 9.0, "radius": 0.5,
		"duration": 0.6, "interval": 0.2, "power": 0.5,
		"cast_lua": "return not has_target() and target_hp() == nil and target_max_hp() == nil"}
	var sim := _skill_fixture(order, "", 0.02, Vector2(5.5, 10.5), field)
	var resumed := _skill_fixture(order, "", 0.02, Vector2(5.5, 10.5), field)
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "区域への設置を保存準備")
	_advance(sim, 6)
	var fields: PackedFloat32Array = sim.native.get_ground_fields()
	_check(fields.size() >= 7 and Vector2(fields[1], fields[2]).is_equal_approx(Vector2(5.5, 8.5)),
		"敵のいない区域中央へ設置し、対象なしの発動Luaが通る")
	_check(resumed.restore_checkpoint(sim.capture_checkpoint()), "区域に設置した後の戦闘を再開")
	_advance(sim, 40)
	_advance(resumed, 40)
	_check(sim.checksum() == resumed.checksum(), "設置の再開で同じ場所・同じ残り時間になる")
	var bolt := {"name": "区域への直射", "kind": "piercing_shot", "reach": 9.0, "speed": 12.0, "distance": 9.0,
		"projectile_volley": {"shot_count": 2, "windup": 0.2, "shot_interval": 0.2, "recovery": 1.0}}
	sim = _skill_fixture(order, "", 0.02, Vector2(5.5, 10.5), bolt)
	resumed = _skill_fixture(order, "", 0.02, Vector2(5.5, 10.5), bolt)
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "区域への連射を保存準備")
	_advance(sim, 7)
	var arching: PackedInt32Array = sim.native.get_projectile_volleys()
	_check(arching.size() == 6 and arching[1] == -1 and arching[4] == 2, "区域への連射が指定時刻に溜めに入る")
	_check(resumed.restore_checkpoint(sim.capture_checkpoint()), "区域への溜めから再開できる")
	_advance(sim, 19)
	_advance(resumed, 19)
	_check(sim.checksum() == resumed.checksum()
		and sim.facing[sim.squad_members[sim.stage_squad_ids[0]][0]].is_equal_approx(Vector2.DOWN),
		"連射中の照準は区域中央のまま復元")
	var burst := {"name": "区域内の範囲技", "kind": "area_burst", "reach": 7.0, "radius": 0.7, "windup": 0.4}
	var burst_sim := _skill_fixture(order, "", 0.02, Vector2(5.5, 8.5), burst)
	_advance(burst_sim, 6)
	var casting: PackedFloat32Array = burst_sim.native.get_area_bursts()
	_check(casting.size() == 5 and Vector2(casting[1], casting[2]).is_equal_approx(Vector2(5.5, 8.5)),
		"範囲技は溜めの中心を区域中央に固定")
	var beam := {"name": "区域への光線", "kind": "instant_beam", "reach": 7.0, "width": 0.5,
		"projectile_muzzle": {"forward": 0.0, "side": 0.0}}
	var beam_sim := _skill_fixture(order, "", 0.02, Vector2(5.5, 10.5), beam)
	_advance(beam_sim, 6)
	var beams: PackedFloat32Array = beam_sim.native.get_instant_beams()
	var on_axis: int = beam_sim.squad_members[beam_sim.stage_squad_ids[2]][0]
	var off_axis: int = beam_sim.squad_members[beam_sim.stage_squad_ids[1]][0]
	_check(beams.size() == 6 and is_equal_approx(beams[1], beams[3]) and beams[4] > beams[2]
		and beam_sim.hp[on_axis] < beam_sim.max_hp[on_axis] and beam_sim.hp[off_axis] == beam_sim.max_hp[off_axis],
		"光線は区域への向きを保ち、軸上の相手だけに命中")
	var rebound := {"name": "区域への反射弾", "kind": "ricochet_shot", "reach": 7.0, "speed": 12.0,
		"distance": 9.0, "max_bounces": 1}
	var rebound_sim := _skill_fixture(order, "", 0.02, Vector2(5.5, 10.5), rebound)
	_advance(rebound_sim, 6)
	var bouncing: PackedFloat32Array = rebound_sim.native.get_ricochet_shots()
	_check(bouncing.size() == 4 and Vector2(bouncing[2], bouncing[3]).is_equal_approx(Vector2.DOWN),
		"反射弾は区域へ向けて発射")
	var blocked := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), field)
	_advance(blocked, 6)
	_check(blocked.native.get_ground_fields().is_empty(), "Luaで拒んだ技を区域にも出さない")
	var unavailable := _skill_fixture(order, "", 0.02, Vector2(5.5, 10.5))
	_advance(unavailable, 6)
	_check(unavailable.native.get_projectile_volleys().is_empty(), "追尾専用の技で区域を指定しても別の人材へ照準を変えない")


# 発技した技と、戦闘を続ける本人の兵種は別々に扱う。
func _explicit_profile() -> void:
	var sim := _profile_battle()
	var restored := _profile_battle()
	if not sim.has_method("get_event_cast_profiles"):
		_check(false, "指定技ごとの発動と命中を追えるライブラリ")
		return
	sim.queue_person_skill(0, 2, 2)
	sim.step()
	var volleys: PackedInt32Array = sim.get_projectile_volleys()
	_check(volleys.size() == 6 and volleys[1] == 2 and sim.get_unit_info()[1] == 0,
		"術者の兵種を保ち、別の技で指定人材へ溜めを開始")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "指定した技の溜めから再開")
	while sim.get_tick() < 12:
		sim.step()
		restored.step()
	_check(not sim.get_homing_shots().is_empty() and sim.checksum() == restored.checksum(),
		"指定した技が飛び、溜めから再開しても一致")
	var flying := _profile_battle()
	_check(flying.restore_checkpoint(sim.capture_checkpoint()), "指定した技の飛翔から再開")
	var target_hit := false
	for tick in range(12, 38):
		sim.step()
		flying.step()
		var hits: PackedFloat32Array = flying.get_events()
		var profiles: PackedInt32Array = flying.get_event_cast_profiles()
		for row in range(profiles.size()):
			var i := row * 5
			target_hit = target_hit or (profiles[row] == 2 and int(hits[i]) == 0 and int(hits[i + 1]) == 0 and int(hits[i + 2]) == 2)
	_check(target_hit and sim.checksum() == flying.checksum() and flying.get_unit_info()[1] == 0,
		"実際の術者と指定技は、飛翔から再開した命中にも残る")


func _profile_battle() -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var grid := PackedInt32Array()
	var walk := PackedByteArray()
	grid.resize(144)
	walk.resize(144)
	walk.fill(1)
	var cost := grid.duplicate()
	cost.fill(10)
	battle.set_map(12, 12, grid, walk, cost, grid)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var quiet := {"hp": 100, "radius": 0.25, "atk": 1, "speed": 0.0, "range": 0.05, "cooldown": 0.01}
	battle.add_unit_type(quiet)
	battle.add_unit_type(quiet)
	battle.add_unit_type(quiet.merged({"ranged": true, "atk": 21, "range": 8.0,
		"homing_shot": {"speed": 15.0, "distance": 10.0},
		"projectile_volley": {"windup": 0.2, "shot_count": 1, "shot_interval": 0.1, "recovery": 0.5}}, true))
	battle.begin(125)
	battle.add_squad(0, 0, Vector2(2.5, 2.5), Vector2.RIGHT)
	battle.add_squad(1, 1, Vector2(4.5, 2.5), Vector2.LEFT)
	battle.add_squad(1, 1, Vector2(2.5, 7.5), Vector2.UP)
	battle.finish_setup()
	return battle


# 通常の発動条件が偽でも、台本から選んだ別の技は自分の条件で動く。
func _scripted_other_skill() -> void:
	var order := {"type": "person_skill", "at": 0.2, "person": PERSON, "target": "captain", "skill": "salt_wave"}
	var shot := {"name": "塩のしるし", "kind": "homing_shot", "reach": 9.0, "speed": 12.0, "distance": 10.0,
		"cast_lua": "return has_target() and target_hp() == target_max_hp()",
		"on_hit_lua": 'apply_status("script_mark")',
		"impact_followup": {"skill": "shore_mark", "delay": 0.1},
		"projectile_volley": {"shot_count": 1, "windup": 0.2, "shot_interval": 0.1, "recovery": 0.5}}
	var skills := {"salt_wave": shot, "shore_mark": {"name": "岸辺の印", "kind": "ground_field",
		"reach": 9.0, "radius": 0.5, "duration": 1.0, "interval": 0.2}}
	var sim := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills)
	var restored := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills)
	_check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "作品で指定した技の途中保存を準備")
	_advance(sim, 14)
	var source: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var target: int = sim.squad_members[sim.stage_squad_ids[2]][0]
	var equipment: int = sim.utype[source]
	_check(not sim.native.get_homing_shots().is_empty() and sim.types[equipment].get("cast_lua") == "return false",
		"台本の技は装備技の発動条件や兵種を上書きしない")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "台本で選んだ技を飛翔中から再開")
	_advance(sim, 40)
	var log = preload("res://scripts/battle_hit_log.gd").new()
	root.add_child(log)
	log.start(restored, {"squads": [], "_battle_transform_skills": skills}, null)
	while restored.tick < 40 and restored.winner == -1:
		restored.step()
		log.record(restored)
	_check(log._history.any(func(row: PackedStringArray) -> bool: return row[1] == "塩のしるし [salt_wave]"),
		"戦闘ログに登録した技の名前とIDを表示")
	log.free()
	var status: PackedInt32Array = restored.native.get_unit_effects(target)
	_check(not status.is_empty() and status[0] == restored.effect_ids.find("script_mark") and
		restored.utype[source] == equipment and restored.checksum() == sim.checksum(),
		"指定した技自身の命中Luaが再開後に働く")
	var lingering: PackedInt32Array = restored.native.get_ground_field_cast_profiles()
	var profile: int = restored._scripted_skill_types.get([equipment, "salt_wave"], -1)
	_check(profile >= 0 and lingering == PackedInt32Array([profile]),
		"命中から派生した設置にも指定技の型を引き継ぐ")
	var field_save := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills)
	_check(field_save.prepare_checkpoint() and field_save.restore_checkpoint(restored.capture_checkpoint())
		and field_save.checksum() == restored.checksum()
		and field_save.native.get_ground_field_cast_profiles() == lingering,
		"派生の設置技を保存しても発生元の技を保つ")
	var bad := _skill_fixture(order.merged({"skill": "missing"}, true), "return false", 0.02,
		Vector2(5.5, 10.5), {}, {}, skills)
	_advance(bad, 14)
	_check(bad.native.get_homing_shots().is_empty(), "存在しない技の指定を装備技で埋めない")


# 隊員の兵種・発動条件を保ち、指示された刻みだけ部隊で発技する。
func _scripted_squad_skill() -> void:
	var order := {"type": "person_skill", "at": 0.2, "person": PERSON, "target": "captain",
		"skill": "signal", "all_members": true}
	var shot := {"name": "合図の矢", "kind": "homing_shot", "reach": 10.0, "speed": 13.0, "distance": 12.0,
		"cast_lua": "return caster_max_hp() > 200",
		"projectile_volley": {"shot_count": 1, "windup": 0.2, "shot_interval": 0.1, "recovery": 2.0}}
	var roster := [{"type": "test_wall", "count": 1}, {"type": "test_tired", "count": 1}]
	var skills := {"signal": shot}
	var sim := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills, roster)
	var restored := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills, roster)
	_check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "部隊の発技命令を保存準備")
	_advance(sim, 6)
	var members: PackedInt32Array = sim.squad_members[sim.stage_squad_ids[0]]
	var captain: int = sim.squad_members[sim.stage_squad_ids[2]][0]
	var volleys: PackedInt32Array = sim.native.get_projectile_volleys()
	_check(members.size() == 3 and volleys.size() == 12 and volleys[0] == members[0]
		and volleys[6] == members[1] and volleys[1] == captain and volleys[7] == captain,
		"隊長と条件を満たす隊員だけ、指定した相手への溜めを始める")
	_check(restored.restore_checkpoint(sim.capture_checkpoint()), "部隊の詠唱中から再開")
	var hits: Array[int] = []
	while sim.tick < 50 and sim.winner == -1:
		sim.step()
		restored.step()
		var events: PackedFloat32Array = sim.native.get_events()
		var profiles: PackedInt32Array = sim.native.get_event_cast_profiles()
		for row in range(profiles.size()):
			if profiles[row] >= 0 and int(events[row * 5]) == 0 and int(events[row * 5 + 2]) == captain:
				hits.append(int(events[row * 5 + 1]))
	hits.sort()
	_check(hits == [members[0], members[1]] and sim.checksum() == restored.checksum(),
		"指定相手に各人が一度ずつ命中し、詠唱から再開しても一致")
	var field := {"name": "部隊の区域設置", "kind": "ground_field", "reach": 10.0,
		"radius": 0.5, "duration": 0.6, "interval": 0.2}
	var area := {"type": "person_skill_area", "at": 0.2, "person": PERSON, "area": "aim",
		"skill": "signal", "all_members": true}
	var area_sim := _skill_fixture(area, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, {"signal": field}, roster)
	_advance(area_sim, 6)
	var centers: PackedFloat32Array = area_sim.native.get_ground_fields()
	_check(centers.size() == 21 and Vector2(centers[1], centers[2]) == Vector2(5.5, 8.5)
		and Vector2(centers[8], centers[9]) == Vector2(5.5, 8.5) and Vector2(centers[15], centers[16]) == Vector2(5.5, 8.5),
		"部隊の全員が同じ名前付き区域の中央に設置")
	var legacy_order := order.duplicate()
	legacy_order.erase("all_members")
	var legacy := _skill_fixture(legacy_order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills, roster)
	_advance(legacy, 6)
	_check(legacy.native.get_projectile_volleys().size() == 6, "設定のない旧地図は本人だけに発令")
	var malformed := _skill_fixture(order.merged({"all_members": "true"}, true), "return false", 0.02,
		Vector2(5.5, 10.5), {}, {}, skills, roster)
	_advance(malformed, 6)
	_check(malformed.native.get_projectile_volleys().is_empty(), "誤った対象設定では発令しない")


# 戦闘不能を条件に、本人が倒れた地点へ一度だけ技を出す。
func _defeated_skill() -> void:
	var order := {"type": "defeated_skill", "at": 0.0, "person": PERSON, "skill": "last_mark", "target": "", "area": ""}
	var field := {"name": "最後のしるし", "kind": "ground_field", "reach": 9.0,
		"radius": 0.5, "duration": 0.8, "interval": 0.2,
		"cast_lua": "return caster_hp() == 0 and not has_target()"}
	var skills := {"last_mark": field}
	var trigger := {"lua": "return battle_person_state('%s') == 'defeated'" % PERSON}
	var sim := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills, [], trigger)
	var resumed := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills, [], trigger)
	_check(sim.prepare_checkpoint() and resumed.prepare_checkpoint(), "戦闘不能時の技を保存準備")
	_advance(sim, 6)
	var former: int = sim.squad_members[sim.stage_squad_ids[0]][0]
	var origin: Vector2 = sim.pos[former]
	_check(sim.native.get_ground_fields().is_empty() and sim.battle_person_state(PERSON) == "alive",
		"本人が生きている間は発技しない")
	sim.native.add_hazard({"shape": "circle", "center": origin, "radius": 0.05, "t0": 7, "t1": 8, "dps": 300000.0})
	sim.step()
	_check(sim.battle_person_state(PERSON) == "defeated" and sim.native.get_ground_fields().is_empty(),
		"戦闘不能を確定する刻みにはまだ発技しない")
	_check(resumed.restore_checkpoint(sim.capture_checkpoint()), "戦闘不能から発技までの途中で保存・再開")
	sim.step()
	resumed.step()
	var fields: PackedFloat32Array = resumed.native.get_ground_fields()
	_check(fields.size() == 7 and int(fields[0]) == former and Vector2(fields[1], fields[2]) == origin
		and resumed.alive[former] == 0 and resumed.checksum() == sim.checksum(),
		"翌刻みに本人を復活させず、倒れた地点で一度だけ発技")
	_advance(resumed, 15)
	_check(resumed.native.get_ground_fields().size() == 7, "成立し続けるLua条件で同じ技を繰り返さない")
	var switched := _skill_fixture(order, "return false", 0.02, Vector2(5.5, 10.5), {}, {}, skills, [], trigger)
	_advance(switched, 6)
	switched.native.add_hazard({"shape": "circle", "center": origin, "radius": 0.05, "t0": 7, "t1": 8, "dps": 300000.0})
	switched.step()
	var map := Map.blank_dict(40, 30)
	switched.switch_map(map, [{"name": "新しい戦場", "tracks": [order]}], "keep")
	switched.step()
	_check(switched.native.get_ground_fields().is_empty(), "前の戦場の戦闘不能地点を移動先で使わない")
	var projectile := {"name": "最後の矢", "kind": "homing_shot", "reach": 10.0, "speed": 12.0, "distance": 12.0,
		"cast_lua": "return caster_hp() == 0 and has_target()",
		"projectile_volley": {"shot_count": 1, "windup": 0.2, "shot_interval": 0.1, "recovery": 1.0}}
	var aimed := order.merged({"target": "captain"}, true)
	var shot := _skill_fixture(aimed, "return false", 0.02, Vector2(5.5, 10.5), {}, {},
		{"last_mark": projectile}, [], trigger)
	var shot_restore := _skill_fixture(aimed, "return false", 0.02, Vector2(5.5, 10.5), {}, {},
		{"last_mark": projectile}, [], trigger)
	_check(shot.prepare_checkpoint() and shot_restore.prepare_checkpoint(), "倒れた人材の連射を保存準備")
	_advance(shot, 6)
	shot.native.add_hazard({"shape": "circle", "center": origin, "radius": 0.05, "t0": 7, "t1": 8, "dps": 300000.0})
	_advance(shot, 8)
	_check(shot.native.get_projectile_volleys().size() == 6,
		"戦闘不能後に指定した別の技の溜めを始める")
	_check(shot_restore.restore_checkpoint(shot.capture_checkpoint()), "戦闘不能後に始めた溜めから再開")
	var captain: int = shot.squad_members[shot.stage_squad_ids[2]][0]
	var decoy: int = shot.squad_members[shot.stage_squad_ids[1]][0]
	var launches := 0
	while shot.tick < 40 and shot.winner == -1:
		shot.step()
		shot_restore.step()
		var signals: PackedFloat32Array = shot_restore.native.get_events()
		for i in range(0, signals.size(), 5):
			if int(signals[i]) == 0 and int(signals[i + 1]) == former and int(signals[i + 2]) == captain:
				launches += 1
	_check(launches == 1 and shot.hp[decoy] == shot.max_hp[decoy] and shot.checksum() == shot_restore.checksum(),
		"溜めを再開しても囮に撃たず、指定の人材に一度命中")


func _skill_fixture(order: Dictionary, condition := "", cooldown := 0.02, target_pos := Vector2(5.5, 10.5), chosen_skill := {}, loaded_map := {}, script_catalog := {}, roster := [], skill_trigger := {}) -> Sim:
	var map := Map.new()
	var blank := Map.blank_dict(40, 30)
	blank.areas = {"crossing": [[5, 5], [5, 5]], "aim": [[5, 8], [5, 8]]}
	map.setup(blank if loaded_map.is_empty() else loaded_map, data.terrains, data.rules, data.objects)
	var skill := {"name": "渡し守の一射", "kind": "homing_shot", "reach": 9.0, "speed": 7.0, "distance": 10.0,
		"on_hit_lua": 'apply_status("script_mark")',
		"projectile_volley": {"shot_count": 1, "windup": 0.2, "shot_interval": 0.1, "recovery": 2.0}}
	if not chosen_skill.is_empty():
		skill = chosen_skill.duplicate(true)
	if not condition.is_empty():
		skill.cast_lua = condition
	var stage := {"_battle_transform_skills": script_catalog, "_owners": [PERSON, "decoy", "captain", "lookout"], "squads": [
		{"team": 0, "leader": "test_bow", "leader_skill": skill, "x": 4.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": roster},
		{"team": 1, "leader": "test_wall", "x": 7.5, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "test_wall", "x": target_pos.x, "y": target_pos.y, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 0, "leader": "test_wall", "x": 30.5, "y": 25.5, "facing": [1, 0], "hold": true, "troops": []}]}
	var definitions: Dictionary = data.units.duplicate()
	definitions.test_bow = {"move": "walk", "hp": 250, "atk": 14, "def": 0, "radius": 0.35, "speed": 0.0, "range": 1.0, "cooldown": cooldown}
	definitions.test_wall = {"move": "walk", "hp": 250, "atk": 1, "def": 0, "radius": 0.35, "speed": 0.0, "range": 0.05, "cooldown": 10.0}
	definitions.test_wall.cooldown = 0.02
	definitions.test_tired = definitions.test_wall.merged({"hp": 100}, true)
	var effects: Dictionary = data.effects.duplicate()
	effects.script_mark = {"name": "渡し守の印", "duration_sec": 4.0, "speed_mul": 0.7, "stack": "refresh"}
	var catalog := {"format": "vahren-effects", "version": 2, "effects": effects}
	var sim := Sim.new()
	var arrival := {"type": "person_arrival", "at": 0.2, "person": PERSON, "area": "crossing"}
	var programs := [{"name": "渡し守の合図", "tracks": [arrival, order]}]
	if not skill_trigger.is_empty():
		programs[0].tracks = [arrival]
		programs.append({"name": "技の条件", "tracks": [order], "trigger": skill_trigger})
	sim.setup(map, stage, definitions, data.rules, 331, programs, catalog, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _move(at := 0.2, person := PERSON, area := "crossing") -> Dictionary:
	return {"type": "person_march", "at": at, "person": person, "area": area}


func _fixture(tracks: Array, automatic := false, trigger := {}, other := "enemy", limit := 0) -> Sim:
	var map := Map.new()
	var blank := Map.blank_dict(40, 30)
	blank.areas = {"crossing": [[18, 11], [20, 13]]}
	map.setup(blank, data.terrains, data.rules, data.objects)
	var stage := {"_owners": [PERSON, other], "squads": [
		{"team": 0, "leader": "soldier", "x": 6.5, "y": 6.5, "facing": [1, 0], "hold": true,
			"troops": [{"type": "soldier", "count": 2}]},
		{"team": 1, "leader": "soldier", "x": 37.5, "y": 27.5, "facing": [-1, 0], "hold": true, "troops": []},
	]}
	if limit > 0:
		stage["time_limit_sec"] = limit
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 331, [{"name": "渡し場へ", "tracks": tracks, "trigger": trigger}],
		data.effects, data.move_types)
	sim.set_auto(0, automatic)
	sim.set_auto(1, false)
	return sim


func _advance(sim: Sim, until: int) -> void:
	while sim.tick < until and sim.winner == -1:
		sim.step()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL ", label)

func _author() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 4:
		await process_frame
	var map := Map.blank_dict(40, 30)
	map.areas = {"crossing": [[18, 11], [20, 13]], "aim": [[19, 15], [21, 17]]}
	editor._open_dict(map)
	editor.set_mode("gimmick")
	editor.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.5,
		"centers": {"top": Vector2(19.5, 12.5), "iso": Vector2(19.5, 12.5)},
		"zooms": {"top": 1.0, "iso": 0.85}})
	editor.minimap.hide()
	var create := editor.find_child("GimmickEventNew", true, false) as Button
	create.pressed.emit()
	var tool = editor.tools[editor._tool_numbers.tool_gimmick]
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "person_march":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var person := editor.find_child("GimmickTrack_person", true, false) as LineEdit
	var area := editor.find_child("GimmickTrack_area", true, false) as OptionButton
	if person == null or area == null:
		_check(false, "ギミックに人材の部隊を移動を追加する")
		editor.queue_free()
		return
	person.text = PERSON
	person.text_submitted.emit(PERSON)
	for i in area.item_count:
		if area.get_item_text(i) == "crossing":
			area.select(i)
			area.item_selected.emit(i)
			break
	var track: Dictionary = tool.tracks()[0]
	_check(track.person == PERSON and track.area == "crossing", "画面で人材と行き先を編集")
	var timeline = tool._timeline
	var y: float = timeline.RULER_H + timeline.ROW_H * 0.5
	var point := Vector2(timeline.t_to_x(0.2), y)
	timeline._press(Vector2(timeline.t_to_x(0.0), y))
	timeline._motion(point)
	timeline._release(point)
	_check(is_equal_approx(track.at, 0.2), "タイムラインの◆をドラッグして時刻を変える")
	await process_frame
	await RenderingServer.frame_post_draw
	var screenshot := OS.get_environment("VAHREN_MARCH_CAPTURE")
	if not screenshot.is_empty():
		root.get_texture().get_image().save_png(screenshot)
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "deadline_change":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var numbers: Array[Node] = tool._props.find_children("*", "SpinBox", true, false)
	if numbers.size() != 2:
		_check(false, "画面から制限時間を変更するトラックを追加")
		editor.queue_free()
		return
	(numbers[0] as SpinBox).value = 1.0
	(numbers[1] as SpinBox).value = 2
	var deadline: Dictionary = tool.tracks()[1]
	_check(is_equal_approx(deadline.at, 1.0) and deadline.seconds == 2, "画面で制限時間を延長する時刻と秒数を設定")
	await process_frame
	await RenderingServer.frame_post_draw
	var deadline_shot := OS.get_environment("VAHREN_DEADLINE_CAPTURE")
	if not deadline_shot.is_empty():
		root.get_texture().get_image().save_png(deadline_shot)
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "person_skill":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var caster_field := tool._props.find_child("GimmickTrack_person", true, false) as LineEdit
	var target_field := tool._props.find_child("GimmickTrack_target", true, false) as LineEdit
	if caster_field == null or target_field == null:
		_check(false, "発技のトラックを画面で追加")
		editor.queue_free()
		return
	caster_field.text = PERSON
	caster_field.text_submitted.emit(PERSON)
	target_field.text = "captain"
	target_field.text_submitted.emit("captain")
	var time_field: Node
	for input: Node in tool._props.find_children("*", "SpinBox", true, false):
		time_field = input
		break
	if time_field is SpinBox:
		(time_field as SpinBox).value = 0.2
	var skill_track: Dictionary = tool.tracks()[2]
	_check(skill_track.person == PERSON and skill_track.target == "captain" and is_equal_approx(skill_track.at, 0.2),
		"真上・斜めの2画面で術者と相手・時刻を設定")
	await process_frame
	var scroller: Node = target_field.get_parent()
	while scroller != null and not scroller is ScrollContainer:
		scroller = scroller.get_parent()
	if scroller is ScrollContainer:
		(scroller as ScrollContainer).ensure_control_visible(target_field)
	await process_frame
	await RenderingServer.frame_post_draw
	var skill_shot := OS.get_environment("VAHREN_PERSON_SKILL_CAPTURE")
	if not skill_shot.is_empty():
		root.get_texture().get_image().save_png(skill_shot)
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "person_skill_area":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var area_caster := tool._props.find_child("GimmickTrack_person", true, false) as LineEdit
	var area_choice := tool._props.find_child("GimmickTrack_area", true, false) as OptionButton
	if area_caster == null or area_choice == null:
		_check(false, "画面で区域へ発技するトラックを追加")
		editor.queue_free()
		return
	area_caster.text = PERSON
	area_caster.text_submitted.emit(PERSON)
	for i in area_choice.item_count:
		if area_choice.get_item_text(i) == "aim":
			area_choice.select(i)
			area_choice.item_selected.emit(i)
			break
	var selected_skill := tool._props.find_child("GimmickTrack_skill", true, false) as LineEdit
	if selected_skill == null:
		_check(false, "区域への命令で技IDを入力する欄がある")
		editor.queue_free()
		return
	selected_skill.text = "salt_wave"
	selected_skill.text_submitted.emit("salt_wave")
	var every_member := tool._props.find_child("GimmickTrack_all_members", true, false) as CheckBox
	if every_member == null:
		_check(false, "部隊員も使うチェック欄がある")
		editor.queue_free()
		return
	every_member.button_pressed = true
	var area_time := tool._props.find_children("*", "SpinBox", true, false)[0] as SpinBox
	area_time.value = 0.2
	var area_track: Dictionary = tool.tracks()[3]
	_check(area_track.person == PERSON and area_track.area == "aim" and area_track.skill == "salt_wave" and area_track.all_members == true and is_equal_approx(area_track.at, 0.2),
		"2画面で発技する人材と区域・時刻を設定")
	await process_frame
	scroller = every_member.get_parent()
	while scroller != null and not scroller is ScrollContainer:
		scroller = scroller.get_parent()
	if scroller is ScrollContainer:
		(scroller as ScrollContainer).ensure_control_visible(every_member)
	await process_frame
	await RenderingServer.frame_post_draw
	var area_shot := OS.get_environment("VAHREN_AREA_SKILL_CAPTURE")
	if not area_shot.is_empty():
		root.get_texture().get_image().save_png(area_shot)
	for i in Schema.TYPES.size():
		if Schema.TYPES[i][0] == "defeated_skill":
			tool._add_track.get_popup().id_pressed.emit(i)
			break
	var dead_caster := tool._props.find_child("GimmickTrack_person", true, false) as LineEdit
	var dead_skill := tool._props.find_child("GimmickTrack_skill", true, false) as LineEdit
	if dead_caster == null or dead_skill == null or tool.tracks().size() != 5:
		_check(false, "画面から戦闘不能地点の発技トラックを作る")
		editor.queue_free()
		return
	dead_caster.text = PERSON
	dead_caster.text_submitted.emit(PERSON)
	dead_skill.text = "last_mark"
	dead_skill.text_submitted.emit("last_mark")
	var defeated_track: Dictionary = tool.tracks()[4]
	_check(defeated_track.person == PERSON and defeated_track.skill == "last_mark",
		"2画面で倒れた人材と作品の技を指定")
	await process_frame
	scroller = dead_skill.get_parent()
	while scroller != null and not scroller is ScrollContainer:
		scroller = scroller.get_parent()
	if scroller is ScrollContainer:
		(scroller as ScrollContainer).ensure_control_visible(dead_skill)
	await process_frame
	await RenderingServer.frame_post_draw
	var defeated_shot := OS.get_environment("VAHREN_DEFEATED_SKILL_CAPTURE")
	if not defeated_shot.is_empty():
		root.get_texture().get_image().save_png(defeated_shot)
	var saved := "user://person-march-%s.json" % Time.get_ticks_usec()
	var file := FileAccess.open(saved, FileAccess.WRITE)
	file.store_string(Map.dict_to_text(editor.map_for_save()))
	file.close()
	var decoded: Variant = Loader.load_json(saved)
	DirAccess.remove_absolute(saved)
	editor.queue_free()
	await process_frame
	if not decoded is Dictionary or decoded.gimmick_scripts.is_empty():
		_check(false, "地図を保存して開き直す")
		return
	var scripts := Loader.load_gimmicks(decoded.gimmicks, decoded.gimmick_scripts)
	_check(not scripts.is_empty() and scripts[0].tracks[0] == track, "命令の時刻と指定を地図から読み直す")
	if not scripts.is_empty():
		_check(scripts[0].tracks.size() == 5 and scripts[0].tracks[1] == deadline, "制限時間の変更を地図から読み直す")
		var sim := _fixture(scripts[0].tracks, false, {}, "enemy", 1)
		_advance(sim, 6)
		_check(sim.squad_goal[0].is_equal_approx(DESTINATION), "作者画面で保存した命令を戦闘で適用")
		_advance(sim, 30)
		_check(sim.winner == -1 and sim.remaining_seconds() == 2, "作者画面で保存した延長を戦闘で適用")

		var reloaded_skill: Dictionary = scripts[0].tracks[2]
		_check(reloaded_skill == skill_track, "保存した発技の時刻と人材を開き直す")
		var scripted := _skill_fixture(reloaded_skill)
		_advance(scripted, 6)
		_check(not scripted.native.get_projectile_volleys().is_empty(),
			"画面で指定して保存した発技を戦闘で実行")

		var reloaded_area: Dictionary = scripts[0].tracks[3]
		_check(reloaded_area == area_track, "保存した区域の発技を読み直す")
		var field := {"name": "区域の印", "kind": "ground_field", "reach": 9.0, "radius": 0.5,
			"duration": 0.6, "interval": 0.2}
		var aimed := _skill_fixture(reloaded_area, "return false", 0.02, Vector2(5.5, 10.5), {}, decoded, {"salt_wave": field},
			[{"type": "test_wall", "count": 1}])
		_advance(aimed, 6)
		var fields: PackedFloat32Array = aimed.native.get_ground_fields()
		_check(fields.size() == 14 and Vector2(fields[1], fields[2]) == Vector2(20.5, 16.5)
			and Vector2(fields[8], fields[9]) == Vector2(20.5, 16.5),
			"画面で設定し保存した区域に隊長と隊員が設置")

		var reread: Dictionary = scripts[0].tracks[4]
		_check(reread == defeated_track, "戦闘不能地点のトラックを保存して再読込")
		var death_trigger := {"lua": "return battle_person_state('%s') == 'defeated'" % PERSON}
		var depleted := _skill_fixture(reread, "return false", 0.02, Vector2(5.5, 10.5), {}, decoded, {"last_mark": field}, [], death_trigger)
		_advance(depleted, 6)
		var departed: int = depleted.squad_members[depleted.stage_squad_ids[0]][0]
		var where: Vector2 = depleted.pos[departed]
		depleted.native.add_hazard({"shape": "circle", "center": where, "radius": 0.05, "t0": 7, "t1": 8, "dps": 300000.0})
		_advance(depleted, 8)
		var from_death: PackedFloat32Array = depleted.native.get_ground_fields()
		_check(from_death.size() == 7 and Vector2(from_death[1], from_death[2]) == where,
			"画面で作ったトラックを読み直し、戦闘不能地点へ設置")
