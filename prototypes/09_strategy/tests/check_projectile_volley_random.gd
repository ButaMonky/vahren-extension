# ランダム散布が指定角の範囲に収まり、保存後も同じ抽選の続きを使う。
extends "res://tests/check_projectile_volley_fan.gd"

const SPREAD := {"windup": 0.0, "shot_count": 5, "shot_interval": 0.2, "recovery": 0.0,
	"fan_degrees": 60.0, "fan_random": true}


func _initialize() -> void:
	for kind: String in ["piercing_shot", "ricochet_shot"]:
		var battle := _fan_battle(kind, SPREAD)
		var directions := _directions(battle, kind)
		var bounded := not directions.is_empty()
		for angle: float in directions:
			bounded = bounded and absf(angle) <= 30.001
		_check(directions.size() == 5 and bounded
			and not is_equal_approx(directions[1] - directions[0], directions[2] - directions[1]),
			"%sの5発は60度の中で等間隔にならない %s" % [kind, directions])
		_check(directions == _directions(_fan_battle(kind, SPREAD), kind),
			"%sは同じ種の戦闘で同じ散布を再現する" % kind)
		_check_checkpoint(kind)
		var single := _directions(_fan_battle(kind, SPREAD.merged({"shot_count": 1}, true)), kind, 1)
		_check(single.size() == 1 and absf(single[0]) > 0.001 and absf(single[0]) <= 30.001,
			"%sは1発でも指定角の中で散る" % kind)
	var config := Skill.piercing_shot("散らす矢")
	config.projectile_volley = SPREAD.duplicate()
	var preview := Preview.new(config, -1, false, 5)
	var cut := Preview.new(config, 6, false, 1)
	var frame := preview.sample(1)
	var later := preview.sample(10)
	_check(frame.shots.size() == 1 and frame.shots[0].y != preview.aim.y and frame == preview.sample(1)
		and frame.shots == cut.sample(1).shots and later.shots.size() > cut.sample(10).shots.size(),
		"下見は巻き戻しで再現し、中断しても先に出た弾の角度を保つ")
	config.projectile_volley.fan_random = "true"
	_check(not Skill.valid(config), "文字列の散布指定を拒否する")
	print("飛び道具のランダム散布 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _directions(battle: Object, kind: String, wanted := 5) -> PackedFloat64Array:
	var found := PackedFloat64Array()
	for tick: int in 1280:
		battle.step()
		var projectiles := _shots(battle, kind)
		for index in range(0, projectiles.size(), 4):
			if Vector2(projectiles[index], projectiles[index + 1]).is_equal_approx(START):
				found.append(rad_to_deg(Vector2(projectiles[index + 2], projectiles[index + 3]).angle()))
		if found.size() == wanted:
			break
	return found


func _shots(battle: Object, kind: String) -> PackedFloat32Array:
	return battle.get_piercing_shots() if kind == "piercing_shot" else battle.get_ricochet_shots()


func _check_checkpoint(kind: String) -> void:
	var battle := _fan_battle(kind, SPREAD)
	_directions(battle, kind, 1)
	var snapshot: PackedByteArray = battle.capture_checkpoint()
	var reopened := _fan_battle(kind, SPREAD)
	var same: bool = snapshot.size() > 8 and snapshot.decode_u32(4) == 20 and reopened.restore_checkpoint(snapshot)
	for tick: int in 100:
		battle.step()
		reopened.step()
		same = same and _shots(battle, kind) == _shots(reopened, kind) and battle.get_hp() == reopened.get_hp()
	_check(same, "%sを途中から再開すると残りの抽選と命中が一致する" % kind)
	var empty_spread := SPREAD.merged({"fan_degrees": 0.0}, true)
	var zero_fan := empty_spread.merged({"fan_random": false}, true)
	var straight := _fan_battle(kind, zero_fan)
	var empty := _fan_battle(kind, empty_spread)
	var straight_angles := _directions(straight, kind)
	var empty_angles := _directions(empty, kind)
	var zero: PackedByteArray = straight.capture_checkpoint()
	_check(straight_angles.size() == 5 and straight_angles == empty_angles
		and zero.size() > 8 and zero.decode_u32(4) < 19 and zero == empty.capture_checkpoint(),
		"%sの散布0度は発射後も従来と同じ弾道・保存形式・乱数状態" % kind)
	var spaced := SPREAD.merged({"fan_random": false}, true)
	var legacy: PackedByteArray = _fan_battle(kind, spaced).capture_checkpoint()
	_check(legacy.size() > 8 and legacy.decode_u32(4) == 19
		and _fan_battle(kind, spaced).restore_checkpoint(legacy),
		"%sの等間隔の扇は版19のまま保存・再開する" % kind)
