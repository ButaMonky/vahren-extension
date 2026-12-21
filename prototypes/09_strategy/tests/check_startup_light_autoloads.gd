# 起動時のオートロード（Bridge・Audio）が、保存やゲーム選択の大きな部品を先に組み立てないことを確かめる。
#   preload に戻すと、カットエディターなど関係のない画面の起動が2秒ほど遅くなる。
# 試験自身もこれらを preload しない（読むと「起動時に読まれた」ことと区別できなくなる）。
extends SceneTree

const HEAVY := [
	"res://scripts/data_loader.gd",
	"res://scripts/strategy/scenario_assets.gd",
	"res://scripts/strategy/scenario_authoring.gd",
	"res://scripts/strategy/active_battle_save.gd",
	"res://scripts/strategy/game_catalog.gd",
	"res://scripts/strategy/strategy_data.gd",
]

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bridge := root.get_node("Bridge")
	var audio := root.get_node("Audio")
	_check(bridge != null and audio != null, "オートロードがそろっている")
	for path: String in HEAVY:
		_check(not ResourceLoader.has_cached(path), "起動時には読み込まない: " + path.get_file())
	# 設定と音の設定は、軽い部品で今までどおり読めている。
	_check(not bridge.setting_items.is_empty() and bridge.settings.size() == bridge.setting_items.size(),
		"設定の項目を読む")
	_check(audio.cfg is Dictionary and not audio.cfg.is_empty(), "音の設定を読む")
	# 使うときには読み込まれ、保存先の判定も今までどおり動く。
	_check(bridge.save_path(0) == "user://saves/slot_0.json", "ゲーム選択の部品を使うときに読む")
	_check(ResourceLoader.has_cached("res://scripts/strategy/game_catalog.gd"), "使った部品は読み込み済みになる")
	_check(bridge.save_info(99) == "（空き）", "保存枠の情報を読める")
	_finish()


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("起動時のオートロード　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
