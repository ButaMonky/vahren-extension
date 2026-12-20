# テスト戦闘の AI の台本の選択欄の係（test_battle_ai_script_option.gd）の試験。
extends SceneTree

const Opt := preload("res://scripts/test_battle_ai_script_option.gd")
var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("user://ai")
	var f := FileAccess.open("user://ai/zz_test_option.lua", FileAccess.WRITE)
	f.store_string("-- test")
	f.close()
	var stage := {"ai_scripts": {"1": {"path": "res://data/ai/x.lua", "label": "敵の作戦"}}}
	var list0 := Opt.options(stage, 0)
	var list1 := Opt.options(stage, 1)
	_check(list0[0].value == "default" and list0[0].label == "戦場の設定どおり", "既定は先頭・名前なし")
	_check(list1[0].label == "戦場の設定どおり（敵の作戦）", "既定に台本名を添える")
	_check(list0[1].value == "none", "二番目はなし")
	var user_file := "file:user://ai/zz_test_option.lua"
	_check(Opt.index_of(list0, user_file) >= 2, "user://ai の lua が見つかる")
	var seen := {}
	var dup := false
	for o in list0:
		dup = dup or seen.has(o.value)
		seen[o.value] = true
	_check(not dup, "同じファイルは1回だけ")
	# apply
	var battle := {"ai_scripts": {"0": {"path": "a.lua"}, "1": {"path": "b.lua"}}}
	Opt.apply(battle, {})
	_check(battle.ai_scripts == {"0": {"path": "a.lua"}, "1": {"path": "b.lua"}}, "既定では変わらない")
	var shared: Dictionary = battle.ai_scripts
	Opt.apply(battle, {"ai_script": ["none", user_file]})
	_check(not battle.ai_scripts.has("0"), "なしで鍵が消える")
	_check(battle.ai_scripts["1"] == {"path": "user://ai/zz_test_option.lua"}, "ファイル選択で path が入る")
	_check(shared.has("0"), "元の辞書を書き換えない")
	var empty := {}
	Opt.apply(empty, {"ai_script": ["none", "default"]})
	_check(empty.get("ai_scripts") == {}, "台本の無い戦場でも落ちない")
	# 読み戻し
	_check(Opt.values({"ai_script": ["none", user_file]}) == ["none", user_file], "覚えた値の読み戻し")
	_check(Opt.values({"ai_script": ["x", 3]}) == ["default", "default"], "不正な値は既定")
	_check(Opt.values({}) == ["default", "default"], "未設定は既定")
	_check(Opt.index_of(list0, "file:user://ai/gone.lua") == 0, "消えたファイルは既定に戻る")
	DirAccess.remove_absolute("user://ai/zz_test_option.lua")
	print("AI台本の選択欄：成功 %d　失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
