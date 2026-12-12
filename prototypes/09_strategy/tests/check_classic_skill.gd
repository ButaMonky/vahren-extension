# #1492 原作式の技 段階1：保存の形と検査（docs/codex/tasks/CLASSIC-SKILL.md §1・§3・§6）。
#   見本の技が通る、形の誤り（部品なし・入口なし・名前・欄の型・威力の元）を見つける、
#   部品の参照（同じ技・別の技・無い先・輪）、知らない欄は誤りにせず保存で残る、
#   作品の検査に組み込まれている、戦闘ライブラリに対応が無い間は使われない。
# 使い方：godot --headless --path . --script res://tests/check_classic_skill.gd
extends SceneTree

const Skill := preload("res://scripts/combat_skill.gd")
const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"

var passed := 0
var failed := 0


func _initialize() -> void:
	_run()
	print("check_classic_skill: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)


static func bolt() -> Dictionary:
	return {
		"name": "見本の雷の矢", "kind": "classic", "help": "まっすぐ飛び、当たると小さく弾ける", "entry": "shot",
		"parts": {
			"shot": {"note": "矢をまっすぐ飛ばす", "func": "missile", "attr": "thunder",
				"str": {"type": "attack", "pct": 100}, "check": 300, "range": 320, "speed": 12,
				"w": 24, "h": 8, "image": "bolt", "next": ["spark"]},
			"spark": {"note": "当たった所で小さく弾ける", "func": "missile", "str": {"type": "magic", "pct": 30},
				"speed": 0, "time": 20, "w": 48, "h": 48, "bom": true, "resize_interval": 2, "resize_w": 4,
				"next": ["slash_kit#cut"], "next_last": true},
		},
	}


static func slash_kit() -> Dictionary:
	return {"name": "共通の斬撃", "kind": "classic", "entry": "cut",
		"parts": {"cut": {"func": "sword", "str": {"type": "attack", "pct": 50}, "range": 80, "damage": -3,
			"rush": 2, "joint_skill": true}}}


func _run() -> void:
	var skills := {"bolt": bolt(), "slash_kit": slash_kit()}
	# 見本
	_check(Skill.valid(skills.bolt), "見本の技が通る")
	_check(Skill.valid(skills.slash_kit), "共通の部品だけの技が通る")
	_check(Classic.reference_problem(skills.bolt, skills).is_empty(), "別の技の部品を参照できる")
	_check(Skill.native_method("classic") == &"supports_classic_skill", "戦闘ライブラリの対応の印の名前")
	_check(Classic.field("hard")[1] == "貫通の間隔（コマ）" and Classic.field("nope").is_empty(), "欄の表を引ける")
	var keys := {}
	var duplicate := false
	for row: Array in Classic.FIELDS:
		duplicate = duplicate or keys.has(row[0])
		keys[row[0]] = true
		_check(row.size() == 5 and row[2] in ["num", "bool", "text", "refs", "str", "func", "mixed"], "欄の表の形：%s" % row[0])
	_check(not duplicate, "欄の表に同じ欄が2回無い")

	# 形の誤り
	var broken := bolt()
	broken.parts = {}
	_check(not Skill.valid(broken), "部品が無いと誤り")
	broken = bolt()
	broken.entry = "nothing"
	_check(not Skill.valid(broken), "入口の部品が無いと誤り")
	broken = bolt()
	broken.parts["bad name"] = {"func": "missile"}
	_check(not Skill.valid(broken), "部品の名前に空白は使えない")
	broken = bolt()
	broken.parts.shot.speed = "fast"
	_check(not Skill.valid(broken), "数の欄に文字は誤り")
	broken = bolt()
	broken.parts.shot["bom"] = "on"
	_check(not Skill.valid(broken), "真偽の欄に on は誤り（変換で true にする）")
	broken = bolt()
	broken.parts.shot.func = "laser"
	_check(not Skill.valid(broken), "知らない働きは誤り")
	broken = bolt()
	broken.parts.shot.str = {"type": "luck", "pct": 100}
	_check(not Skill.valid(broken), "知らない威力の元は誤り")
	broken = bolt()
	broken.parts.shot.next = []
	_check(not Skill.valid(broken), "次の部品の空の配列は誤り")
	broken = bolt()
	broken.parts.shot.note = "あ".repeat(Classic.NOTE_MAX + 1)
	_check(not Skill.valid(broken), "長すぎる説明は誤り")
	broken = bolt()
	broken.reach = 3.0
	_check(not Skill.valid(broken), "原作式の技は今の技の欄（reach など）を持たない")
	broken = bolt()
	broken.on_hit_lua = "return"
	_check(not Skill.valid(broken), "命中時の Lua は段階2まで受けない")
	var cast := bolt()
	cast.cast_lua = "return true"
	_check(Skill.valid(cast), "発動条件の Lua は受ける")

	# 参照
	var missing := bolt()
	missing.parts.shot.next = ["nowhere"]
	_check(Skill.valid(missing) and not Classic.reference_problem(missing, skills).is_empty(), "同じ技の無い部品を指すと誤り")
	missing = bolt()
	missing.parts.spark.next = ["slash_kit#nothing"]
	_check(not Classic.reference_problem(missing, skills).is_empty(), "別の技の無い部品を指すと誤り")
	missing.parts.spark.next = ["no_skill#cut"]
	_check(not Classic.reference_problem(missing, skills).is_empty(), "無い技を指すと誤り")
	missing.parts.spark.next = ["#cut"]
	_check(not Classic.reference_problem(missing, skills).is_empty(), "技IDが空の「#部品名」は誤り")
	var loop := bolt()
	loop.parts.spark.next = ["shot"]
	_check(Skill.valid(loop) and Classic.reference_problem(loop, skills).is_empty(), "部品の輪は通る")

	# 部品の名前の境界
	_check(Classic.valid_part_name("a".repeat(Classic.NAME_MAX)) and not Classic.valid_part_name("a".repeat(Classic.NAME_MAX + 1)),
		"部品の名前は48文字まで")
	_check(not Classic.valid_part_name("斬り") and not Classic.valid_part_name("a#b") and not Classic.valid_part_name(""),
		"部品の名前に日本語・#・空は使えない")

	# 知らない欄は残る
	var extra := bolt()
	extra.parts.shot["future_key"] = 7
	_check(Skill.valid(extra) and Classic.unknown_fields(extra) == ["shot.future_key"], "知らない欄は誤りにせず一覧に出る")
	var round_trip: Variant = JSON.parse_string(JSON.stringify(extra))
	_check(round_trip is Dictionary and Skill.valid(round_trip) and round_trip.parts.shot.has("future_key"),
		"JSON に書いて読み直しても通り、知らない欄も残る")

	# 作品の検査
	var scenario: Dictionary = Loader.load_json(SAMPLE)
	_check(Document.validate(scenario).is_empty(), "見本の作品はもともと通る")
	scenario.battle_skills["bolt"] = bolt()
	scenario.battle_skills["slash_kit"] = slash_kit()
	var problem := Document.validate(scenario)
	_check(problem.is_empty(), "原作式の技を足した作品が通る：%s" % problem)
	scenario.battle_skills.bolt.parts.spark.next = ["slash_kit#nothing"]
	problem = Document.validate(scenario)
	_check(problem.contains("原作式の技") and problem.contains("slash_kit#nothing"), "作品の検査が参照の誤りを伝える：%s" % problem)
	scenario.battle_skills.bolt.parts.spark.next = ["shot"]
	_check(Document.validate(scenario).is_empty(), "部品の輪は作品の検査も通る")
	scenario.battle_skills.bolt["hooks"] = []
	problem = Document.validate(scenario)
	_check(problem.contains("原作式の技") and problem.contains("cast_lua"), "まだ使えない欄は使える欄の一覧で伝える：%s" % problem)
