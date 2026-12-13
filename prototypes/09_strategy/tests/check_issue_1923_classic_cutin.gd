# #1923 原作式の技のカットイン：cutin を読む、技を使うとカットインの知らせが来る、stop の間は戦闘を止める、絵は反対側に出て消える。
# 自作の絵と数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1923_classic_cutin.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Cutin := preload("res://scripts/battle_cutin.gd")
const Line := preload("res://tests/check_classic_line.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}
var picture := ""


func _initialize() -> void:
	_options()
	_picture()
	_overlay()
	data = Loader.load_all()
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_rays"), "戦闘ライブラリが原作式の技に対応している"):
		_battle()
	print("check_issue_1923_classic_cutin: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _options() -> void:
	var o := Classic.cutin_options("type*1,y*50,zoom*500,stop")
	_check(o.type == 1 and o.stop and is_equal_approx(o.zoom, 5.0) and is_equal_approx(o.y, 0.5), "type・y・zoom・stop を読む")
	_check(o.wake_time == 20 and o.slide == 50.0 and o.trans == 10 and o.alpha == 255 and o.phantom == 5, "書かない値は原作の既定値（type 1 は trans 10）")
	var d := Classic.cutin_options("zoom*80")
	_check(d.type == 0 and not d.stop and d.trans == 8 and not d.has("y"), "type 0 は trans 8、y が無ければ下に付ける")
	_check(Classic.cutin_options("type*2").slide == 40.0, "type 2 の滑る速さは 40")
	_check(is_equal_approx(Classic.cutin_options("infrate*2").inflate, 0.02), "infrate も inflate と同じ")
	_check(Classic.cutin_options("wake_time*0").wake_time == 1, "wake_time は 1 以上")
	_check(Classic.cutin_options("@").is_empty() and Classic.cutin_options(null).is_empty(), "@・無しなら空")


func _picture() -> void:
	var image := Image.create(100, 50, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0.5, 1))
	picture = OS.get_user_data_dir().path_join("check_cutin_picture.png")
	image.save_png(picture)


func _overlay() -> void:
	var view := Cutin.new()
	var screen := Vector2(800, 600)
	var ev := Classic.cutin_options("type*1,y*50,zoom*200,stop")
	ev["cutin_type"] = ev.type
	ev["picture"] = picture
	view.show_cutin(ev, true, screen)
	_check(view.showing() == 1 and view.holds_battle(), "stop のカットインが出ている間は戦闘を止める")
	var rect: TextureRect = view.get_child(0)
	_check(rect.size == Vector2(200, 100) and rect.position.x >= 800.0, "大きさは zoom 倍、使った人が左なら右の外から")
	view.advance(16.0 / 60.0)   # 800 / 50 = 16 コマで着く
	_check(is_equal_approx(rect.position.x, 600.0) and is_equal_approx(rect.position.y, 250.0), "右端に着き、縦は y の高さが真ん中")
	view.advance((20.0 + 26.0) / 60.0)   # 留まる 20 コマ＋薄くなる 255/10≈26 コマ
	_check(view.showing() == 0 and not view.holds_battle(), "留まって薄くなったら消え、戦闘が動く")
	var plain := Classic.cutin_options("zoom*100")
	plain["cutin_type"] = 0
	plain["picture"] = picture
	view.show_cutin(plain, false, screen)
	var r2: TextureRect = view.get_child(view.get_child_count() - 1)
	_check(not view.holds_battle(), "stop でなければ戦闘は止めない")
	view.advance(32.0 / 60.0)
	_check(is_equal_approx(r2.position.x, 0.0) and is_equal_approx(r2.position.y, 550.0), "使った人が右なら左に、y が無ければ下に付く")
	var none := Classic.cutin_options("stop")
	none["cutin_type"] = 0
	none["picture"] = "res://no_such_picture.png"
	var before := view.showing()
	view.show_cutin(none, true, screen)
	_check(view.showing() == before, "一枚絵が無ければ出さない")
	view.free()


func _battle() -> void:
	var with_cutin := Line.skill_with({"cutin": "type*1,y*50,stop", "cutin_picture": picture})
	var sim := _make_sim(with_cutin)
	var got := _run(sim, 90)
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	_check(not got.is_empty() and got[0].unit == caster and got[0].stop and got[0].cutin_type == 1 and got[0].picture == picture,
		"技を使うとカットインの知らせ（使った人・stop・type・絵）が来る")
	var none := _run(_make_sim(Line.skill_with({"cutin": "stop"})), 90)
	_check(none.is_empty(), "一枚絵が無い技はカットインを出さない")


func _make_sim(skill: Dictionary) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["ct_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 300, "speed": 0.0}, true)
	units["ct_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "ct_caster", "x": 4, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "ct", {"ct": skill})},
		{"team": 1, "leader": "ct_foe", "x": 12, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["ct_a", "ct_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 7, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _run(sim: Sim, ticks: int) -> Array:
	var out := []
	for i in ticks:
		sim.view_events.clear()
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.get("type") == "cutin":
				out.append(ev)
	return out
