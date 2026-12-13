# #1805 原作式の技の msg と、倒れたときの台詞（death_line）を文字と声で出す。自作の文字と数値だけを使う。
#   「台詞@声」を分ける、$ を改行にする、表示側が受け取るときだけ積む、台詞の番号は途中保存で残る。
# #1818 台詞の窓：知らせに顔の絵と長さ（btl_msgtime）が入る、窓は 16＋長さ＋32 コマで消える、同じ人は使い直す、最大 24 個。
# 使い方：godot --headless --path . --script res://tests/check_classic_line.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const View := preload("res://scripts/battle_view.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	_shape()
	_window()
	data = Loader.load_all()
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_rays"), "戦闘ライブラリが原作式の技に対応している"):
		_battle()
	print("check_classic_line: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	var ev := Sim.line_event("いくぞ$それっ@test_voice", 3)
	_check(ev.text == "いくぞ\nそれっ" and ev.voice == "test_voice" and ev.unit == 3, "台詞と声を分け、$ を改行にする")
	var plain := Sim.line_event("声なし", 1)
	_check(plain.text == "声なし" and plain.voice == "", "@ が無ければ声は無し")


static func skill_with(part: Dictionary) -> Dictionary:
	var base := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600,
		"rush": 3, "rush_interval": 2}
	return {"name": "試しの台詞", "kind": "classic", "entry": "p", "parts": {"p": base.merged(part, true)}}


func _make_sim(skill: Dictionary, play: bool, foe_hp := 100000, death_line := "") -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cl_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 300, "speed": 0.0}, true)
	units["cl_foe"] = data.units.soldier.merged({"name": "的", "hp": foe_hp, "atk": 0, "def": 0, "speed": 0.0}, true)
	if not death_line.is_empty():
		units["cl_foe"]["death_line"] = death_line
	units["cl_caster"]["face"] = "res://test_face_none.png"
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "cl_caster", "x": 4, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cl", {"cl": skill})},
		{"team": 1, "leader": "cl_foe", "x": 12, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cl_a", "cl_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	rules["btl_msgtime"] = 75
	var sim := Sim.new()
	sim.play_classic_sounds = play
	sim.setup(map, stage, units, rules, 7, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _lines(sim: Sim) -> Array:
	var out := []
	for ev: Dictionary in sim.view_events:
		if ev.get("type") == "line":
			out.append(ev)
	return out


func _run(sim: Sim, ticks: int) -> Array:
	var out := []
	for i in ticks:
		sim.view_events.clear()
		sim.step()
		out.append_array(_lines(sim))
	return out


func _window() -> void:
	var layer := View.LineLayer.new()
	layer.add(1, "一つ目", "", 10)
	layer.add(2, "二つ目", "", 10)
	layer.add(1, "言い直し", "", 10)
	_check(layer.windows.size() == 2 and layer.windows[1].text == "言い直し", "同じ人の窓は使い直す")
	layer.advance((16 + 10 + 31) / 60.0)
	_check(layer.windows.size() == 2, "16＋長さ＋32 コマより前は出ている")
	layer.advance(2.0 / 60.0)
	_check(layer.windows.is_empty(), "16＋長さ＋32 コマで消える")
	for i in 30:
		layer.add(i, "台詞", "", 10)
	_check(layer.windows.size() == 24 and layer.windows[0].unit == 6, "窓は最大 24 個で、古い物から消える")
	var image := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 0, 0))
	var path := OS.get_user_data_dir().path_join("check_line_face.png")
	image.save_png(path)
	layer.add(100, "顔つき", path, 10)
	var face: Texture2D = layer.windows[-1].face
	_check(face != null and face.get_width() == 96, "顔の絵を 96×96 で読む")
	if face != null:
		var pixels := face.get_image()
		_check(pixels.get_pixel(48, 48).a > 0.99 and pixels.get_pixel(1, 1).a < 0.01 and pixels.get_pixel(48, 1).a < 0.5, "顔の絵の外側の 2 割をぼかす")
	layer.add(101, "顔なし", "res://no_such_face.png", 10)
	_check(layer.windows[-1].face == null, "顔の絵が無ければ文字だけ")
	layer.free()


func _battle() -> void:
	var sim := _make_sim(skill_with({"msg": "くらえ@test_voice"}), true)
	var got := _run(sim, 90)
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	_check(not got.is_empty() and got[0].text == "くらえ" and got[0].voice == "test_voice", "技を使うと台詞と声の知らせが来る")
	_check(not got.is_empty() and got[0].unit == caster, "知らせに使った人が入る")
	_check(not got.is_empty() and got[0].face == "res://test_face_none.png" and got[0].frames == 75, "知らせに顔の絵（兵種の face）と長さ（btl_msgtime）が入る")
	var quiet := _run(_make_sim(skill_with({"msg": "くらえ"}), false), 90)
	_check(quiet.is_empty(), "表示側が受け取らない戦闘（画面なし）では積まない")
	var none := _run(_make_sim(skill_with({"msg": "@"}), true), 90)
	_check(none.is_empty(), "@ だけの msg は出さない")
	var dying := _make_sim(skill_with({}), true, 30, "やられた@test_dead")
	var foe: int = dying.squad_leader[dying.stage_squad_ids[1]]
	var last := _run(dying, 200)
	var death := last.filter(func(ev: Dictionary) -> bool: return ev.unit == foe)
	_check(dying.alive[foe] == 0, "的が倒れた")
	_check(death.size() == 1 and death[0].text == "やられた" and death[0].voice == "test_dead", "倒れたときに death_line の台詞が1回出る")
	var a := _make_sim(skill_with({"msg": "くらえ"}), true)
	a.prepare_checkpoint()
	for i in 10:
		a.step()
	var saved := a.capture_checkpoint()
	var b := _make_sim(skill_with({"msg": "くらえ"}), true)
	b.prepare_checkpoint()
	_check(not saved.is_empty() and b.restore_checkpoint(saved), "台詞つきの部品の途中保存を読み戻せる（%s）" % b.checkpoint_problem)
	var after_a := _run(a, 80)
	var after_b := _run(b, 80)
	_check(after_a.size() == after_b.size() and not after_a.is_empty(), "読み戻した後も同じように出る")
