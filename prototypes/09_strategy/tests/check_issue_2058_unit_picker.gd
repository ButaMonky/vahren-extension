# #2058 テスト戦闘の編成画面と、ユニットの情報パネル。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_2058_unit_picker.gd
extends SceneTree

const Profile := preload("res://scripts/unit_profile.gd")
const ProfilePanel := preload("res://scripts/unit_profile_panel.gd")
const Squads := preload("res://scripts/test_battle_squads.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var rules: Dictionary = Loader.load_json("res://data/rules.json")
	var attributes := {"a1": {"name": "　テスト属性　", "order": 5}, "a2": {"name": "二番", "order": 1}, "a3": {"name": "三番", "order": 9}}
	var def := {"name": "試しの人", "hp": 100, "mp": 20, "attack": 12, "defense": 8, "move": 3,
		"consti": {"a1": 1, "a2": 1, "a3": 10, "poison": 0, "zz": 5},
		"profile": {"race": "人", "sex": "男性", "class": "剣士", "level": 3, "movetype": "歩き",
			"skills": ["斬る", "突く", "守る"], "leader_skills": ["号令"], "assist_skills": ["応援"]}}
	var text := Profile.text(def, attributes, rules)
	_check(text.contains("試しの人（人）") and text.contains("Lv3 剣士（男性）") and text.contains("移動型：歩き"), "名前・種族・性別・クラス・Lv・移動型を出す")
	_check(text.contains("HP 100") and text.contains("攻撃 12") and text.contains("移動力 3"), "能力を出す")
	_check(text.contains("・斬る") and text.contains("・突く") and text.contains("・守る"), "技を全部出す")
	_check(text.contains("リーダースキル：号令") and text.contains("アシストスキル：応援"), "リーダースキルとアシストスキルを出す")
	_check(text.contains("二番に凄く弱い\nテスト属性に凄く弱い"), "耐性は1つずつ、属性の並び順で並べ、名前の前後の空白を外す")
	_check(text.contains("三番に無敵") and text.contains("毒に致死"), "11 段階の名前と、状態異常の名前を出す")
	var rows := Profile.resist_rows(def, attributes, rules)
	_check(rows[0].color == "#40ff40" and rows.filter(func(r): return r.level == 10)[0].color == "#ffff00", "段階ごとの色（弱い側は緑、強い側は黄）")
	_check(not text.contains("zz") and not text.contains("普通"), "普通の段階は出さない")
	var live_text := Profile.text(def, attributes, rules, {"stats": {"hp": [40, 100], "attack": 15}, "team": "敵"})
	_check(live_text.contains("HP 40/100") and live_text.contains("攻撃 15/12") and live_text.contains("[敵]"), "戦闘中は今の値と元の値、陣営を出す")
	var model := Profile.model({"name": "絵", "face": "res://nothing.png", "profile": {"skills": ["甲", "乙"], "skill_icons": [["a.png", "b.png"]]}}, {}, {})
	_check(model.skills.size() == 2 and model.skills[0].icon.size() == 2 and model.skills[1].icon.is_empty() and model.face == "res://nothing.png", "技のアイコン（重ねる絵）と顔を渡す")
	var raw := Profile.text({"name": "元", "speed": 3.1, "profile": {"stats": {"speed": 60, "move": 170}}}, {}, {})
	_check(raw.contains("素早さ 60") and raw.contains("移動力 170") and not raw.contains("3.1"), "profile.stats があれば作品の元の数を出す")
	var bare := Profile.text({"name": "名だけ", "atk": 5}, {}, {})
	_check(bare.contains("名だけ") and bare.contains("攻撃 5") and not bare.contains("耐性"), "profile が無い兵種でも出せる（atk の名前も読む）")
	_check(Profile.resist_levels({"unit_resist_levels": ["弱", "並", "強"]}).size() == 3 and Profile.resist_normal({"unit_resist_levels": ["弱", "並", "強"], "unit_resist_normal": 1}, 3) == 1, "段階の名前と普通の段階は rules で変えられる")
	# 情報パネルの窓
	var panel := ProfilePanel.new()
	root.add_child(panel)
	panel.show_unit(def, attributes, rules)
	_check(panel.visible, "情報パネルを開く")
	# 編成から戦闘の設定を作る
	var base := {"map": "maps/valley.json", "squads": [
		{"team": 0, "leader": "lead", "leader_skill_id": "sk", "troops": [], "x": 10, "y": 4},
		{"team": 1, "leader": "other", "troops": [], "x": 30, "y": 20}]}
	var teams := [[{"leader": "lead", "troops": [{"type": "other", "count": 3}]}, {"leader": "nobody", "troops": []}],
		[{"leader": "other", "troops": [{"type": "lead", "count": 500}]}]]
	var stage := Squads.battle_stage(base, teams)
	var squads: Array = stage.squads
	_check(squads.size() == 3 and (base.squads as Array).size() == 2, "部隊を入れ替え、元の戦場は変えない")
	_check(squads[0].get("leader_skill_id") == "sk" and squads[0].team == 0, "同じ隊長のひな形から技を写す")
	_check(squads[2].troops[0].count == 500 and squads[2].troops[0].type == "lead", "人数に上限を付けず、隊長を部下にもできる")
	_check(float(squads[0].x) == 10.0 and float(squads[2].x) == 30.0 and float(squads[1].y) > float(squads[0].y), "戦場のファイルの部隊の範囲に陣営ごとに並べる")
	var one := {"leader": "a", "troops": []}
	Squads.add_troop(one, "b", 2)
	Squads.add_troop(one, "b", 3)
	_check(one.troops.size() == 1 and one.troops[0].count == 5, "同じ兵種の部下は人数を足す")
	var cleaned := Squads.clean_teams([[{"leader": "a", "troops": [{"type": "gone", "count": 1}]}, {"leader": "gone"}], []], {"a": {}})
	_check(cleaned[0].size() == 1 and cleaned[0][0].troops.is_empty(), "覚えていた編成から無い兵種を外す")
	# 作った設定で実際に戦闘を組める（ふつうの兵種で）
	var data := Loader.load_all()
	var real := Squads.battle_stage({"squads": []}, [[{"leader": "soldier", "troops": [{"type": "soldier", "count": 2}]}],
		[{"leader": "soldier", "troops": []}]])
	real["_owners"] = ["a", "b"]
	real["_attack_team"] = 0
	var map := Map.new()
	map.setup(Map.blank_dict(100, 60), data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, real, data.units, data.rules.duplicate(true), 3, [], EffectData.effects_v2(data.effects), data.move_types)
	_check(sim.alive_count(0) == 3 and sim.alive_count(1) == 1, "編成どおりの人数で戦闘が始まる")
	# #2071：戦場の兵種・技の一覧を、使う物だけに減らす（技の部品の add で出す兵種・classic_skills の技もたどる）。
	var big := {"squads": [{"leader": "甲", "troops": [{"type": "乙", "count": 1}]}],
		"unit_defs": {"甲": {"classic_skills": ["技1"]}, "乙": {}, "丙": {}, "召": {}, "使わない": {"classic_skills": ["技2"]}},
		"_battle_transform_skills": {"技1": {"parts": {"p": {"add": "召"}}}, "技2": {}}}
	var small := Squads.trim_to_used(big)
	_check(small.unit_defs.keys() == ["甲", "乙", "召"] and small._battle_transform_skills.keys() == ["技1"] and big.unit_defs.size() == 5,
		"使う兵種・技だけ残し、元の戦場は変えない")
	# #2074：かかし（テスト用の兵種）。どの戦場でも一覧に足し、動かず攻撃しない。
	var test_units: Dictionary = Loader.load_json("res://data/test_units.json").units
	var with_test := Squads.with_test_units({"unit_defs": {"x": {}}}, test_units)
	_check(with_test.unit_defs.has("test_scarecrow") and with_test.unit_defs.has("x"), "テスト用の兵種を一覧に足す")
	for vt in [false, true]:
		var scare: Dictionary = Loader.UnitStats.unit_def(test_units.test_scarecrow, vt)
		_check(float(scare.speed) == 0.0 and float(scare.atk) == 0.0 and float(scare.hp) >= 1000000.0 and not scare.has("consti"),
			"かかしは移動の速さ 0・攻撃 0・耐性を書かない（新方式 %s）" % vt)
	var duel := Squads.battle_stage(with_test, [[{"leader": "test_scarecrow", "troops": []}], [{"leader": "soldier", "troops": []}]])
	duel["_owners"] = ["a", "b"]
	duel["_attack_team"] = 0
	var duel_units := Loader.units_for(duel)
	var duel_sim := Sim.new()
	duel_sim.setup(map, duel, duel_units, data.rules.duplicate(true), 3, [], EffectData.effects_v2(data.effects), data.move_types)
	var start_pos: Vector2 = duel_sim.pos[0]
	for i in 1800:
		if i % 60 == 0:
			duel_sim.order_attack(duel_sim.squad_of[1], duel_sim.squad_of[0])
		duel_sim.step()
	_check(duel_sim.hp[1] == duel_sim.max_hp[1] and duel_sim.hp[0] < duel_sim.max_hp[0] and duel_sim.pos[0].distance_to(start_pos) < 1.0,
		"かかしは殴られても攻撃し返さず、歩かない")
	# #2084：panel_hidden の属性は情報パネルに出さない。
	var hidden_rows := Profile.resist_rows({"consti": {"h1": 10, "a2": 10}}, {"h1": {"name": "隠す", "panel_hidden": true}, "a2": {"name": "二番"}}, {})
	_check(hidden_rows.size() == 1 and hidden_rows[0].id == "a2", "panel_hidden の属性は出さない")
	# #2116：情報パネルは左上に小さいユニット絵、右下に顔。
	var art := {"name": "絵の人", "face": "res://art/codex_v1/preview/grassland/grassland_01.png", "chip": {"image": "res://art/codex_v1/preview/grassland/grassland_01.png", "w": 32, "h": 32}}
	panel.show_unit(art, {}, rules)
	var body: Node = panel.get_child(0).get_child(0)
	var head: Node = body.get_child(0)
	var last: Node = body.get_child(body.get_child_count() - 1)
	_check(head.get_child(0).name == "Chip" and last.name == "Face" and (last as Control).size_flags_horizontal == Control.SIZE_SHRINK_END,
		"情報パネルの左上に小さいユニット絵、いちばん下の右に顔を置く")
	# #2116：戦場の写し（Godot の保存形式）を書き、次は写しから同じ物を読む。
	var Cache := load("res://scripts/test_battle_stage_cache.gd")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cache.cache_path("stage.json")))
	var first: Dictionary = Cache.read("stage.json")
	_check(first.from_json and first.raw is Dictionary and not first.units.is_empty(), "写しが無ければ JSON を読む")
	_check(Cache.write_copy("stage.json", first.time, first.size, first.raw), "写しを書ける")
	var second: Dictionary = Cache.read("stage.json")
	_check(not second.from_json and second.raw == null and second.units.keys() == first.units.keys() and second.stage.hash() == first.stage.hash(),
		"写しから同じ戦場を読む")
	_check(Cache.read("stage.json").from_json == false and Cache._read_copy("stage.json", first.time + 1, first.size) == null,
		"元のファイルの時刻が変わったら写しは使わない")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Cache.cache_path("stage.json")))
	Cache.remember(second)
	_check(not Cache.remembered("stage.json", first.time).is_empty() and Cache.remembered("stage.json", first.time + 1).is_empty(),
		"読んだ戦場を覚えておき、時刻が違えば使わない")
	_map = map
	_data = data
	_picker = load("res://scenes/test_battle_picker.tscn").instantiate()
	root.add_child(_picker)


var _map: Variant
var _data: Dictionary
var _picker: Node
var _frames := 0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > 2:
		return false
	if _frames < 2:
		root.size = Vector2i(1800, 900)
		return false
	# #2122：編成画面の戦闘時間と、味方・敵の欄の絵・右クリックで外す。
	var picker: Node = _picker
	picker._load_stage("stage.json", true)
	# #2133：戦闘時間の既定は舞台の time_limit_sec（無ければ既定の秒数）。
	_check(picker.stage_seconds({"time_limit_sec": 520}) == 520 and picker.stage_seconds({}) == 300,
		"戦闘時間の既定は舞台の time_limit_sec（無ければ 300 秒）")
	_check(int(picker._seconds.value) == picker.stage_seconds(picker.stage), "舞台を読むと戦闘時間がその舞台の既定になる（%d 秒）" % int(picker._seconds.value))
	picker.teams = [[{"leader": "soldier", "troops": [{"type": "soldier", "count": 2}]}], [{"leader": "soldier", "troops": []}]]
	picker._refresh_teams()
	picker._seconds.value = 42
	_check_row.call_deferred()
	return false


func _check_row() -> void:
	await process_frame
	await process_frame
	var picker: Node = _picker
	var map: Variant = _map
	var data := _data
	var row: TreeItem = picker._trees[0].get_root().get_first_child()
	_check(row.get_icon(0) != null or picker.units.soldier.get("chip") == null, "味方の欄の行に小さいユニット絵を付ける")
	row.get_first_child().select(0)
	# #2329 で入力後に除外するようになったので、選択信号の代わりに実際の行を押す。
	var tree: Tree = picker._trees[0]
	var point := tree.get_global_transform_with_canvas() * tree.get_item_area_rect(row.get_first_child()).get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		event.position = point
		event.global_position = point
		root.push_input(event, true)
	await process_frame
	await process_frame
	_check((picker.teams[0][0].troops as Array).is_empty(), "右クリックで部下の行を外す")
	var made: Dictionary = Squads.battle_stage(picker.stage, picker.teams)
	made["time_limit_sec"] = int(picker._seconds.value)
	var timed := Sim.new()
	made["_owners"] = ["a", "b"]
	made["_attack_team"] = 0
	timed.setup(map, made, Loader.units_for(made), data.rules.duplicate(true), 3, [], EffectData.effects_v2(data.effects), data.move_types)
	_check(timed.time_limit_ticks() == 42 * int(timed.rate()), "編成画面の戦闘時間が戦闘に効く（%d）" % timed.time_limit_ticks())
	picker.queue_free()
	print("check_issue_2058_unit_picker: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", what)
