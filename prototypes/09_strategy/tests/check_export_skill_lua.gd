# #1468 の残り：書き出しの前の検査（scenario_authoring.gd の validate）が、技のすべての Lua を組み立てて確かめる。
#   命中時・印・戻る直前・合図・発動条件・「Luaで選ぶ」の本文のどれかに書き間違いがあると、技と欄の名前を付けて断る。
#   正しい見本の作品はそのまま通る。
# 使い方：godot --headless --path . --script res://tests/check_export_skill_lua.gd
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"
const BROKEN := "local x = ("

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_exists("LuaAPI"):
		print("  NG: Lua を起動できない環境です")
		quit(1)
		return
	var doc := Document.new()
	if not _check(doc.open(SAMPLE) == OK, "見本の作品を開く（%s）" % doc.problem):
		quit(1)
		return
	var base: Dictionary = doc.data
	_check(Document.validate(base).is_empty(), "正しい見本はそのまま通る（%s）" % Document.validate(base))
	# [技の ID, 本文を入れる場所, 文に含まれるはずの言葉]
	var cases := [
		["b04_mark", ["on_hit_lua"], "水の印」の命中時のLua"],
		["b04_rewind_bomb", ["timer_lua"], "時戻しの爆弾」の印のLua"],
		["b04_rewind_bomb", ["rewind_lua"], "時戻しの爆弾」の戻る直前のLua"],
		["b04_guard_lesson", ["hooks", 0, "lua"], "盾の心得」の合図のLua"],
		["b04_heal", ["cast_lua"], "渡し守の手当て」の発動条件のLua"],
		["b04_rewind_bomb", ["target", "pick_lua"], "時戻しの爆弾」の「Luaで選ぶ」のLua"],
	]
	for entry: Array in cases:
		var value: Dictionary = base.duplicate(true)
		var skill: Dictionary = value.battle_skills[entry[0]]
		var path: Array = entry[1]
		if path[0] == "target":
			skill.target["pick"] = "lua"
		_put(skill, path, BROKEN)
		var problem := Document.validate(value)
		_check(problem.contains(entry[2]), "%s の %s の書き間違いを断る（%s）" % [entry[0], "/".join(path.map(func(p): return str(p))), problem])
	# 合図に名前があれば文にも出す。
	var named: Dictionary = base.duplicate(true)
	var hook: Dictionary = named.battle_skills.b04_guard_lesson.hooks[0]
	hook["name"] = "受け止め"
	hook["lua"] = BROKEN
	_check(Document.validate(named).contains("合図「受け止め」のLua"), "名前のある合図は名前で示す")
	# 正しい本文に直せば通る。
	var fixed: Dictionary = base.duplicate(true)
	fixed.battle_skills.b04_rewind_bomb["timer_lua"] = "local x = 1"
	_check(Document.validate(fixed).is_empty(), "正しい本文に直すと通る")
	print("書き出し前の技の Lua の検査　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _put(target: Variant, path: Array, value: Variant) -> void:
	for i in path.size() - 1:
		target = target[path[i]]
	target[path[-1]] = value


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  NG: ", label)
	return ok
