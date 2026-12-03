# 発動した刻みの光線・接触順・幅・発射点を確認する。
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const START := Vector2(2.5, 5.5)
const WAIT_TICKS := 320
const TARGETS := [Vector2(4.5, 5.5), Vector2(5.5, 6.5), Vector2(6.5, 5.5),
	Vector2(6.5, 6.5), Vector2(6.5, 7.5), Vector2(8.5, 6.5)]
var passed := 0
var failed := 0


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "get_instant_beams"), "発動した光線の線分を取得できる"):
		_run()
	print("光線の判定　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _run() -> void:
	var skill := {"name": "試験光線", "kind": "instant_beam", "reach": 4.0, "width": 1.4,
		"projectile_muzzle": {"forward": 0.5, "side": 1.0}}
	_check(Skill.valid(skill), "光線と発射点の設定を読める")
	var invalid := skill.duplicate(true)
	invalid.width = INF
	_check(not Skill.valid(invalid), "無限の幅は拒む")
	invalid = skill.duplicate(true)
	invalid.projectile_muzzle.side = NAN
	_check(not Skill.valid(invalid), "数値にならない発射点は拒む")
	var src := {"hp": 100, "atk": 20, "speed": 0, "radius": 0.125, "cooldown": 10,
		"piercing_shot": {"speed": 80, "distance": 15}}
	var applied := Skill.apply(src, skill)
	_check(not applied.has("piercing_shot") and src.has("piercing_shot")
		and not Skill.apply(applied, Skill.spear("槍")).has("instant_beam"), "技の付け替えで判定を持ち越さない")
	var battle := _make_battle(applied, TARGETS)
	var beam := PackedFloat32Array()
	var prior_clear := true
	for step in WAIT_TICKS:
		battle.step()
		beam = battle.get_instant_beams()
		if not beam.is_empty():
			break
		prior_clear = prior_clear and _hits(battle.get_events()).is_empty()
	_check(prior_clear and beam == PackedFloat32Array([0, 3, 6.5, 7, 6.5, 1.4]),
		"発動した刻みの線分が、前後・左右のずれと射程を反映する")
	var hits := _hits(battle.get_events())
	_check(hits == PackedInt32Array([2, 4]), "同じ刻みで幅と射程に入る二体だけに順に当たる")
	_check(battle.get_hp() == PackedFloat32Array([100, 100, 80, 100, 80, 100, 100]),
		"当たった二体だけが体力を失う")
	var preview: PackedInt32Array = battle.preview_beam_hits(Vector2(3, 6.5), Vector2(7, 6.5), 1.4,
		PackedVector2Array(TARGETS), 0.125)
	_check(preview == PackedInt32Array([1, 3]), "同じ配置の下見と戦闘が一致する")
	battle.step()
	_check(battle.get_instant_beams().is_empty() and _hits(battle.get_events()).is_empty(),
		"次の刻みに線分と命中を持ち越さない")
	_check(battle.preview_beam_hits(Vector2.ZERO, Vector2(4, 0), 1.0,
		PackedVector2Array([Vector2(4.625, 0), Vector2(4.626, 0), Vector2(2, 0.625),
			Vector2(2, 0.626), Vector2(-0.625, 0)]), 0.125) == PackedInt32Array([4, 2, 0]),
		"幅の縁と両端に接する体を含め、縁の外は除く")
	var distant := [Vector2(8.0, 5.5)]
	skill.projectile_muzzle = {"forward": 0.0, "side": 0.0}
	battle = _make_battle(Skill.apply(src, skill), distant)
	_check(not _launch(battle), "発射点を動かす前は射程外の敵に発動しない")
	skill.projectile_muzzle.forward = 2.0
	battle = _make_battle(Skill.apply(src, skill), distant)
	_check(_launch(battle) and _hits(battle.get_events()) == PackedInt32Array([1]),
		"発射点を前へ動かすと、その先まで届いて発動した刻みに当たる")
	skill.reach = 2.0
	skill.projectile_muzzle.forward = -4.0
	battle = _make_battle(Skill.apply(src, skill), [Vector2(1, 5.5)], Vector2(0.5, 5.5))
	_check(_launch(battle) and battle.get_instant_beams()[1] == 0.0
		and _hits(battle.get_events()) == PackedInt32Array([1]), "地図端では補正した発射点から発動・命中を決める")


# 歩ける平地に使用者と指定した標的を置き、双方を静止させる。
func _make_battle(applied: Dictionary, targets: Array, start := START) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	ground.resize(16 * 12)
	walk.resize(ground.size())
	walk.fill(1)
	cost.resize(ground.size())
	cost.fill(10)
	battle.set_map(16, 12, ground, walk, cost, ground)
	battle.set_rules({"tick_rate": 30, "damage_random": 0})
	var caster: int = battle.add_unit_type(applied)
	var target: int = battle.add_unit_type({"hp": 100, "speed": 0, "radius": 0.125, "range": 0, "ranged": true})
	battle.begin(5507)
	battle.add_squad(0, caster, start, Vector2.RIGHT)
	for point: Vector2 in targets:
		battle.add_squad(1, target, point, Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


# 使える距離に標的がいれば、発動した刻みで止める。
func _launch(battle: Object) -> bool:
	for i in WAIT_TICKS:
		battle.step()
		if not battle.get_instant_beams().is_empty():
			return true
	return false


# 光線の使用者からの命中を、戦闘で処理した順番で並べる。
func _hits(events: PackedFloat32Array) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for i in range(0, events.size(), 5):
		if events[i] == 0 and events[i + 1] == 0:
			ids.append(int(events[i + 2]))
	return ids


# 失敗した条件だけを出力する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok
