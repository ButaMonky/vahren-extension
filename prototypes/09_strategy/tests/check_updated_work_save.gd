# #1130（作者の決定 12/11）：同じ作品ID の新しい版が出たあと、古いセーブを読むと新しい版の台本で続け、知らせる。
# 新しい版と合わない（セーブにある拠点が消えた）ときは、前の版のまま続けて理由を知らせる。元のセーブと作品は変えない。
extends SceneTree

const Data := preload("res://scripts/strategy/strategy_data.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const Loader := preload("res://scripts/data_loader.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _put(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func _run() -> void:
	var bridge := root.get_node("Bridge")
	var folder := OS.get_temp_dir().path_join("update-save-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("シナリオ.json")
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	scenario.portable_assets = 1
	scenario[Assets.WORK_ID] = "0123456789abcdef0123456789abcdef"
	scenario.name = "版1"
	_put(path, scenario)
	var core = Data.make_core(scenario)
	core.portable_work = Assets.portable_identity(path)
	var keep_profile: String = bridge.game_profile
	bridge.game_profile = ""
	bridge.core = core
	var slot := 900000 + OS.get_process_id() % 1000
	check(bridge.save_game(slot), "版1で保存")
	var save_text := FileAccess.get_file_as_string(bridge.save_path(slot))
	# 合う更新：名前と、ある拠点の名前を変える。
	var v2 := scenario.duplicate(true)
	v2.name = "版2"
	v2.bases[0].name = "新しい名前の拠点"
	_put(path, v2)
	var ok2: bool = bridge.load_game(slot)
	check(ok2, "版2が出たあと、古いセーブを読める")
	check(bridge.core.scenario.name == "版2" and bridge.core.scenario.bases[0].name == "新しい名前の拠点", "新しい版の台本で続ける")
	check(bridge.load_notice.contains("新しい版"), "新しい版で続けると知らせる：" + bridge.load_notice)
	check(FileAccess.get_file_as_string(bridge.save_path(slot)) == save_text, "読んだだけではセーブを書き換えない")
	# 合わない更新：セーブにある拠点を消す。
	var v3 := v2.duplicate(true)
	v3.name = "版3"
	var removed: String = v3.bases[v3.bases.size() - 1].id
	v3.bases.remove_at(v3.bases.size() - 1)
	v3.roads = v3.roads.filter(func(r: Array) -> bool: return removed not in r)
	_put(path, v3)
	var loaded: bool = bridge.load_game(slot)
	check(loaded and bridge.core.scenario.name == "版1", "合わない新しい版なら前の版のまま続ける（%s）" % bridge.load_problem)
	check(bridge.load_notice.contains("前の版のまま"), "前の版のまま続ける理由を知らせる：" + bridge.load_notice)
	# 元の版（照合値が同じ）なら知らせは出ない。
	_put(path, scenario)
	check(bridge.load_game(slot) and bridge.load_notice.is_empty() and bridge.core.scenario.name == "版1", "同じ版なら今までどおり知らせなし")
	DirAccess.remove_absolute(bridge.save_path(slot))
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	bridge.core = null
	bridge.game_profile = keep_profile
	print("作品の新しい版と古いセーブ　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
