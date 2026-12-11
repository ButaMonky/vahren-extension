extends SceneTree
# #1288：試遊で戦闘を挟み、戦略画面が作り直されても、未保存の作品編集を失わない。

var passed := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var bridge := root.get_node("Bridge")
	var game := (load("res://scenes/strategy.tscn") as PackedScene).instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	game._open_strategy_workshop()
	await process_frame
	var editor: Control = game.get_child(game.get_child_count() - 1)
	editor.doc.data.name = "戦闘をまたぐ名前"
	editor.mark_dirty()
	editor._play()
	await process_frame

	# 戦闘へ行くと戦略画面の場面が捨てられ、戻るときに作り直される。
	game.free()
	await process_frame
	var again := (load("res://scenes/strategy.tscn") as PackedScene).instantiate()
	root.add_child(again)
	again.set_process(false)
	await process_frame
	_check(String(again._workshop_scenario.get("name", "")) == "戦闘をまたぐ名前", "作り直し後も編集中の作品が残る")
	_check(bool(again._workshop_session.get("dirty", false)), "作り直し後も未保存の印が残る")

	# 制作へ戻ると、編集が復元される。
	again._open_strategy_workshop()
	await process_frame
	var back: Control = again.get_child(again.get_child_count() - 1)
	_check(back.doc.data.name == "戦闘をまたぐ名前" and back._dirty, "制作へ戻ると編集と未保存の印が復元される")
	back.queue_free()
	await process_frame

	# 別の作品へ移るときは持ち越さない。
	bridge.select_game_profile("examples")
	_check(again._workshop_scenario.is_empty() and again._workshop_session.is_empty(), "別の作品へ移ると預かりを捨てる")
	bridge.select_game_profile("")
	bridge.core = null
	again.free()
	await process_frame
	print("試遊と戦闘の往復　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, failure: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + failure)
