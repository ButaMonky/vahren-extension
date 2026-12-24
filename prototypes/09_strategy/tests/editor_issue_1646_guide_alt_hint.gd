# #1646 「Alt＋左クリックを右クリックにする」設定の間は、本体と頂点の案内に Alt の操作を出さない。
extends SceneTree

const Guide := preload("res://scripts/strategy/cutscene_object_guide.gd")
const Ops := preload("res://scripts/strategy/cutscene_common_ops.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, name: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("PASS " if ok else "FAIL ") + name)


func _run() -> void:
	var old_path := Ops.path
	Ops.path = "user://test_1646_alt_hint.cfg"
	DirAccess.remove_absolute(Ops.path)
	Ops.load_settings()
	var guide := Guide.new()
	root.add_child(guide)
	guide.size = Vector2(640, 360)
	await process_frame
	var usual: String = guide.get_tooltip(Vector2(10, 10))
	check(usual == guide.tooltip_text and usual.contains("Alt＋ドラッグで拡大"), "設定オフは従来の案内")
	var config := ConfigFile.new()
	config.set_value("mouse", Ops.ALT, true)
	config.save(Ops.path)
	Ops.load_settings()
	var taken: String = guide.get_tooltip(Vector2(10, 10))
	check(not taken.contains("Alt＋") and not taken.contains("Altで"), "設定オンは Alt の操作を出さない")
	check(taken.contains("オフのときに使えます") and taken.contains("頂点で拡大") and taken.contains(Guide.OVERLAP_PICK_HINT),
		"残る操作と使える条件を案内")
	DirAccess.remove_absolute(Ops.path)
	Ops.load_settings()
	check(guide.get_tooltip(Vector2(10, 10)) == usual, "戻すと従来の案内")
	Ops.path = old_path
	Ops.load_settings()
	guide.queue_free()
	await process_frame
	print("ALT_HINT passed=%d failed=%d" % [passed, failed])
	quit(int(failed > 0))
