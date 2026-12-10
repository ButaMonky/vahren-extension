# 4種類の飛び道具で、標的と術者の変化を受ける刻みを通常の戦闘と下見で確認する。
extends "res://tests/check_projectile_volley.gd"

const Flight := preload("res://scripts/strategy/projectile_volley_preview.gd")
const Editor := preload("res://scripts/strategy/combat_skill_editor.gd")


func _initialize() -> void:
	if not _check_runtime():
		quit(1)
		return
	for kind: String in SKILLS:
		_check_start_and_reuse(kind)
		for defeated: bool in [false, true]:
			for launched: bool in [false, true]:
				_check_target_change(kind, defeated, launched)
		_check_caster_interruption(kind)
	print("飛び道具4種の対象・中断・再使用　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 古い戦闘ライブラリで何も検証できずに成功と扱うのを防ぐ。
func _check_runtime() -> bool:
	var supported := ClassDB.class_has_method("BattleNative", "get_projectile_volleys")
	_check(supported, "戦闘ライブラリが連射の状態を公開する")
	return supported


# 味方の方が近くても敵だけを選び、硬直と攻撃間隔の長い方を待つ。
func _check_start_and_reuse(kind: String) -> void:
	var battle := _setup(kind, INTERRUPTED, 0.6)
	var start := _wait_for_volley(battle)
	var state: PackedInt32Array = battle.get_projectile_volleys()
	_check(start > 0 and state.size() == 6 and state[0] == 0 and state[1] == 1,
		kind + "：術者と近くの味方を対象にせず、敵を照準にする")
	var releases: Array[int] = []
	var next := -1
	for elapsed in range(1, 52):
		battle.step()
		state = battle.get_projectile_volleys()
		if not state.is_empty() and state[2] != start:
			next = elapsed
			break
		if _born(battle, kind):
			releases.append(elapsed)
	var preview := Flight.new(_authored(kind), -1, false, 3)
	var preview_releases: Array[int] = []
	for elapsed in range(31):
		var frame: Dictionary = preview.sample(elapsed)
		if frame.shots.has(preview.origin):
			preview_releases.append(elapsed)
	_check(releases == [6, 18, 30] and preview_releases == releases,
		kind + "：通常の戦闘と下見で、同じ相対刻みに三発を放つ")
	var timeline := Editor.SkillPreview.new()
	timeline.skill = _authored(kind)
	timeline.volley_cooldown_ticks = Editor.SkillPreview.volley_cooldown_frames(0.6)
	var ready: Dictionary = timeline.volley_state()
	timeline.free()
	_check(next == 48 and is_equal_approx(ready.reuse_ready_at * 30.0, float(next)),
		kind + "：最後の発射30刻み、硬直15刻み、通常間隔18刻みなら48刻みで再使用する")


# 発射より前に標的が射程外または戦闘不能になる。既に出た弾の扱いは種類ごとに違う。
func _check_target_change(kind: String, defeated: bool, launched: bool) -> void:
	var battle := _setup(kind, INTERRUPTED)
	var start := _wait_for_volley(battle)
	var change := 7 if launched else 4
	var release := 18 if launched else 6
	_disturb(battle, AIM, start + change, Vector2.ZERO if defeated else Vector2(0, -90), 6000.0 if defeated else 0.0)
	var fired: Array[int] = []
	for elapsed in range(1, release + 1):
		battle.step()
		if _born(battle, kind):
			fired.append(elapsed)
	var state: PackedInt32Array = battle.get_projectile_volleys()
	var preview := Flight.new(_authored(kind), change, defeated, 1 if launched else 0)
	var stopped: Dictionary = preview.sample(release)
	var expected: Array = [6] if launched else []
	var actual_change: bool = battle.get_hp()[1] == 0.0 if defeated else battle.get_positions()[1].y < AIM.y - 2.0
	var follows := kind == "homing_shot" or kind == "chain_shot"
	var position_count := _flight_count(battle, kind)
	var expected_count := 1 if launched and (not follows or not defeated) else 0
	var caption := "%s：%sに対象が%s" % [kind, "初弾の後" if launched else "溜め中", "倒れる" if defeated else "射程を出る"]
	_check(start > 0 and actual_change and fired == expected
		and state == PackedInt32Array([0, 1, start, -1, 0, start + release + 15]), caption + "と残りを中断し、そこから硬直する")
	_check(position_count == expected_count and stopped.shots.size() == expected_count
		and stopped.alive != defeated, caption + "と発射済みの弾の数が下見と一致する")
	var timeline := Editor.SkillPreview.new()
	timeline.skill = _authored(kind)
	timeline.volley_target_invalid_tick = change
	timeline.volley_target_defeated = defeated
	timeline.time = float(release) / 30.0
	var status: Dictionary = timeline.volley_state()
	timeline.free()
	_check(status.canceled and status.fired == expected.size() and status.cancel_tick == release
		and is_equal_approx(status.recovery_end * 30.0, float(release + 15)),
		caption + "と下見の中断・硬直表示も通常の戦闘の刻みにそろう")


# 術者が倒れたら残りの発射予約を破棄し、既に出た弾は戦場に残る。
func _check_caster_interruption(kind: String) -> void:
	var battle := _setup(kind, INTERRUPTED)
	var start := _wait_for_volley(battle)
	for elapsed in 6:
		battle.step()
	var launched := _born(battle, kind)
	_disturb(battle, START, start + 7, Vector2.ZERO, 6000.0)
	battle.step()
	_check(start > 0 and launched and battle.get_hp()[0] == 0.0
		and battle.get_projectile_volleys().is_empty() and _flight_count(battle, kind) == 1,
		kind + "：術者が戦闘不能になると予約を消し、発射済みの弾を保つ")


func _authored(kind: String) -> Dictionary:
	return {"name": kind, "kind": kind, "reach": 4.0, "projectile_volley": INTERRUPTED}.merged(SKILLS[kind])


func _flight_count(battle: Object, kind: String) -> int:
	match kind:
		"homing_shot":
			return battle.get_homing_shots().size()
		"piercing_shot":
			return int(battle.get_piercing_shots().size() / 4.0)
		"ricochet_shot":
			return int(battle.get_ricochet_shots().size() / 4.0)
		"chain_shot":
			return int(battle.get_chain_shots().size() / 6.0)
	return 0
