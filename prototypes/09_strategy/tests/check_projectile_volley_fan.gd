# 扇状連射の角度・実際の命中・中断時の下見を確認する。
extends "res://tests/check_projectile_volley.gd"

const Skill := preload("res://scripts/combat_skill.gd")
const Preview := preload("res://scripts/strategy/projectile_volley_preview.gd")
const FAN := {"windup": 0.0, "shot_count": 3, "shot_interval": 0.2, "recovery": 0.0, "fan_degrees": 60.0}


func _initialize() -> void:
	for kind: String in ["piercing_shot", "ricochet_shot"]:
		_check_fan(kind)
		_check_saved_fan(kind)
	var config: Dictionary = Skill.piercing_shot("扇の矢")
	config.projectile_volley = FAN.duplicate()
	_check(Skill.valid(config), "貫通弾に60度の扇を設定できる")
	config.projectile_volley.fan_degrees = 141.0
	_check(not Skill.valid(config), "上限を超える扇を拒否する")
	config = Skill.homing_shot("追尾する矢")
	config.projectile_volley = FAN.duplicate()
	_check(not Skill.valid(config), "追尾弾への指定を拒否する")
	print("飛び道具の扇状連射 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check_fan(kind: String) -> void:
	var battle := _fan_battle(kind)
	var launch_angles: Array[float] = []
	var stride := 4
	var old_count := 0
	for tick: int in 1250:
		battle.step()
		var shots: PackedFloat32Array = battle.get_piercing_shots() if kind == "piercing_shot" else battle.get_ricochet_shots()
		@warning_ignore("integer_division")
		var count := shots.size() / stride
		if count > old_count:
			var pos := Vector2(shots[-stride], shots[-stride + 1])
			if pos.distance_to(START) < 0.001:
				battle.step()
				shots = battle.get_piercing_shots() if kind == "piercing_shot" else battle.get_ricochet_shots()
				pos = Vector2(shots[-stride], shots[-stride + 1])
			launch_angles.append(rad_to_deg((pos - START).angle()))
		old_count = count
		if launch_angles.size() == 3:
			break
	_check(launch_angles.size() == 3 and absf(launch_angles[0] + 30.0) < 0.1 \
		and absf(launch_angles[1]) < 0.1 and absf(launch_angles[2] - 30.0) < 0.1,
		"%sは照準を中心に−30・0・+30度へ発射する %s" % [kind, launch_angles])
	for tick: int in range(90):
		battle.step()
	var hp: PackedFloat32Array = battle.get_hp()
	_check(hp[1] < 100.0 and hp[2] < 100.0 and hp[3] < 100.0 and hp[4] == 100.0,
		"%sは扇の左右と中央だけが命中する" % kind)
	var config: Dictionary = Skill.piercing_shot("扇の矢") if kind == "piercing_shot" else Skill.ricochet_shot("扇の跳弾")
	config.projectile_volley = FAN.duplicate()
	var full := Preview.new(config, -1, false, 3)
	var cut := Preview.new(config, 6, false, 1)
	var full_frame := full.sample(1)
	var cut_frame := cut.sample(1)
	_check(full_frame.shots.size() == 1 and full_frame.shots == cut_frame.shots \
		and full_frame.shots[0].y < Preview.CASTER.y, "中断の下見でも、先に出た弾の角度が変わらない")

func _fan_battle(kind: String, volley: Dictionary = FAN) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _ground()
	battle.set_map(SIZE.x, SIZE.y, ground.heights, ground.walk, ground.cost, ground.heights)
	battle.set_rules({"tick_rate": 30, "time_limit_sec": 600})
	var def := {"hp": 100, "atk": 20, "range": 4, "speed": 0.0, "radius": 0.25,
		"cooldown": 40.0, "ranged": true, kind: SKILLS[kind], "projectile_volley": volley}
	var caster: int = battle.add_unit_type(def)
	var idle: int = battle.add_unit_type({"hp": 100, "range": 0, "speed": 0.0, "radius": 0.3})
	battle.begin(9017)
	battle.add_squad(0, caster, START, Vector2.RIGHT)
	battle.add_squad(1, idle, AIM, Vector2.LEFT)
	battle.add_squad(1, idle, START + Vector2.RIGHT.rotated(-PI / 6.0) * 5.0, Vector2.LEFT)
	battle.add_squad(1, idle, START + Vector2.RIGHT.rotated(PI / 6.0) * 5.0, Vector2.LEFT)
	battle.add_squad(1, idle, START + Vector2.RIGHT.rotated(PI / 12.0) * 5.5, Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _check_saved_fan(kind: String) -> void:
	var battle := _fan_battle(kind)
	for tick: int in 1250:
		battle.step()
		if _born(battle, kind):
			break
	var snapshot: PackedByteArray = battle.capture_checkpoint()
	var reopened := _fan_battle(kind)
	var same: bool = snapshot.size() > 8 and snapshot.decode_u32(4) == 19 and _born(battle, kind) \
		and reopened.restore_checkpoint(snapshot)
	for tick: int in 95:
		battle.step()
		reopened.step()
		var original: PackedFloat32Array = battle.get_piercing_shots() if kind == "piercing_shot" else battle.get_ricochet_shots()
		var restored: PackedFloat32Array = reopened.get_piercing_shots() if kind == "piercing_shot" else reopened.get_ricochet_shots()
		same = same and original == restored and battle.get_hp() == reopened.get_hp()
	_check(same, "%sを最初の弾の途中で保存し、残弾の位置と命中を同じに再開する" % kind)
	var absent := FAN.duplicate()
	absent.erase("fan_degrees")
	var zero := absent.merged({"fan_degrees": 0.0})
	var legacy: PackedByteArray = _fan_battle(kind, absent).capture_checkpoint()
	_check(legacy.size() > 8 and legacy.decode_u32(4) < 19 and legacy == _fan_battle(kind, zero).capture_checkpoint(),
		"%sで0度と未指定は旧版の保存データが一致する" % kind)
