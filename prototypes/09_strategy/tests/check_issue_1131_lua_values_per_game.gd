# #1131：同じ世界名・同じ保存名を使う別の作品で、地形Luaの save_value／load_value が混ざらない。
# 作品（見本・登録作品・試遊・直接起動）ごとに置き場を分け、元の作品へ戻ると自分の値が読めることを確かめる。
extends SceneTree

const Lua := preload("res://scripts/terrain_lua.gd")

var world := "試験1131-" + Crypto.new().generate_random_bytes(6).hex_encode()
var passed := 0
var failed := 0
var _bridge: Node
var _dirs: Array[String] = []


func check(label: String, valid: bool) -> void:
	if valid: passed += 1
	else: failed += 1
	print("OK " if valid else "NG ", label)


func _initialize() -> void:
	call_deferred("_run")


func _use(profile: String, trial := false) -> void:
	_bridge.game_profile = profile
	_bridge.trial_play = trial


func _save(value: String) -> Dictionary:
	var ctx := Lua.start_context(world, 1, {})
	if not _dirs.has(ctx.values_dir()): _dirs.append(ctx.values_dir())
	return Lua._evaluate('save_value("周回", "%s")' % value, "grass", true, ctx)


func _load() -> String:
	var ctx := Lua.start_context(world, 1, {})
	var result: Dictionary = Lua._evaluate('log(load_value("周回") or "空")', "grass", true, ctx)
	return String(result.get("lines", ""))


func _run() -> void:
	_bridge = root.get_node("Bridge")
	var keep_profile: String = _bridge.game_profile
	var keep_trial: bool = _bridge.trial_play
	var game_a := "author_" + "a".repeat(32)
	var game_b := "author_" + "b".repeat(32)

	_use(game_a)
	var saved_a := _save("A作品")
	check("作品Aで値を保存できる", String(saved_a.get("problem", "")).is_empty())
	_use(game_b)
	check("作品Bでは作品Aの値が見えない", _load() == "空")
	_save("B作品")
	_use("examples")
	check("見本でも登録作品の値が見えない", _load() == "空")
	_use("")
	check("直接起動でも登録作品の値が見えない", _load() == "空")
	_use(game_a, true)
	check("作品Aの試遊は本番の値と分ける", _load() == "空")
	_use(game_a)
	check("作品Aへ戻ると作品Aの値だけ読める", _load() == "A作品")
	_use(game_b)
	check("作品Bへ戻ると作品Bの値だけ読める", _load() == "B作品")

	_use("")
	var legacy := Lua.start_context(world, 1, {}).values_dir()
	check("直接起動の置き場は従来どおり", legacy == Lua.Context.SAVE_ROOT.path_join(world.sha256_text()))
	_use(game_a)
	check("作品の置き場は作品ごとに別", Lua.start_context(world, 1, {}).values_dir() != legacy)
	_use("../escape")
	check("作品IDとして正しくない名前は置き場に使わない", Lua.start_context(world, 1, {}).values_dir() == legacy)

	for dir in _dirs:
		for file in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	_use(keep_profile, keep_trial)
	print("地形Luaの保存値の作品ごとの分離　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)
