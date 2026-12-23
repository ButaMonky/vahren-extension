# スクリプト制御の sound（#2673 段階7e-3）：持ち運べる形にする時、作品の sounds/ が写ること。
extends SceneTree

const ScenarioAssets := preload("res://scripts/strategy/scenario_assets.gd")
const ScriptSound := preload("res://scripts/strategy/cutscene_script_sound.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")
const Loader := preload("res://scripts/data_loader.gd")

var passed := 0
var failed := 0
var home := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	home = ProjectSettings.globalize_path("user://script-sound-portable-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(home)
	_export()
	Assets.root = "res://data/strategy"
	Assets.clear()
	print("効果音の持ち運び　成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _write(path: String, text := "x") -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _wav(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(1600)
	stream.data = data
	stream.save_to_wav(path)


func _write_json(path: String, data: Dictionary) -> Error:
	_write(path, JSON.stringify(data))
	return OK


func _fail_write(_path: String, _data: Dictionary) -> Error:
	return ERR_FILE_CANT_WRITE


func _export() -> void:
	var story: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var first := home.path_join("first")
	var assets := ScenarioAssets.new()
	var result := assets.export_folder(first, story, _write_json)
	_check(result == OK, "初めての持ち出し " + assets.problem)
	# 同梱の作品は写し元が無いので、何も作らない。
	_check(not DirAccess.dir_exists_absolute(first.path_join("sounds")), "同梱の作品では sounds/ を作らない")
	var data: Dictionary = Loader.load_json(first.path_join(ScenarioAssets.FILE_NAME))
	var plain := home.path_join("plain")
	result = ScenarioAssets.new().export_folder(plain, data, _write_json, first)
	_check(result == OK and not DirAccess.dir_exists_absolute(plain.path_join("sounds")), "sounds/ が無ければ何も作らない")
	# 無効の音の帯の素材も assets/ に写る。
	_wav(first.path_join("band.wav"))
	data["events"][0]["nodes"].append({"id": "sound_shot", "kind": "shot", "title": "音", "next": "end", "shot": {
		"duration": 5.0, "layer_order": "free", "tracks": [{"id": "band", "name": "合図", "kind": "audio", "layer": 1,
			"start": 0.0, "end": 5.0, "enabled": false, "source": first.path_join("band.wav")}]}})
	var deep := "sounds/1/2/3/4/5/6/7/8"
	_wav(first.path_join("sounds/a.wav"))
	_write(first.path_join("sounds/ui/b.ogg"))
	_write(first.path_join("sounds/c.MP3"))
	_write(first.path_join("sounds/memo.txt"))
	_write(first.path_join("sounds/d.lua"))
	_wav(first.path_join(deep + "/in.wav"))
	_wav(first.path_join(deep + "/9/out.wav"))
	_wav(home.path_join("outside/secret.wav"))
	var linked := OS.get_name() != "Windows" and OS.execute("ln", ["-s", home.path_join("outside"),
		first.path_join("sounds/ext")]) == 0 and OS.execute("ln", ["-s", home.path_join("outside/secret.wav"),
		first.path_join("sounds/link.wav")]) == 0
	var second := home.path_join("second")
	assets = ScenarioAssets.new()
	result = assets.export_folder(second, data, _write_json, first)
	_check(result == OK, "作品からの持ち出し " + assets.problem)
	for leaf: String in ["sounds/a.wav", "sounds/ui/b.ogg", "sounds/c.MP3", deep + "/in.wav"]:
		_check(FileAccess.file_exists(second.path_join(leaf)), "写る " + leaf)
	for leaf: String in ["sounds/memo.txt", "sounds/d.lua", deep + "/9/out.wav", "sounds/thunder.wav"]:
		_check(not FileAccess.file_exists(second.path_join(leaf)), "写らない " + leaf)
	if linked:
		_check(not FileAccess.file_exists(second.path_join("sounds/ext/secret.wav"))
			and not FileAccess.file_exists(second.path_join("sounds/link.wav")), "リンクの先は写さない")
		OS.execute("rm", [first.path_join("sounds/ext"), first.path_join("sounds/link.wav")])
	Assets.root = second
	Assets.clear()
	_check(ScriptSound.resolve("a.wav", {}) == second.path_join("sounds/a.wav"),
		"持ち出した作品では写し先を指す " + ScriptSound.resolve("a.wav", {}))
	var copied: Dictionary = Loader.load_json(second.path_join(ScenarioAssets.FILE_NAME))
	var nodes: Array = copied["events"][0]["nodes"].filter(func(node: Dictionary) -> bool: return node["id"] == "sound_shot")
	var shot: Dictionary = nodes[0]["shot"]
	var source := str(shot["tracks"][0]["source"])
	_check(source.begins_with("./assets/") and FileAccess.file_exists(second.path_join(source.trim_prefix("./"))),
		"無効の帯の素材が写る " + source)
	var found := ScriptSound.resolve("合図", shot)
	# 帯の名前は写した帯の素材（./assets/…）を指す。素材の置き場の解決は再生側の決まり（Rig.image_path）に従う。
	_check(found.get_file() == source.get_file(), "帯の名前で写した帯の素材を指せる " + found)
	# sounds フォルダ自体がリンクなら写さない。
	if OS.get_name() != "Windows":
		var fourth_src := home.path_join("fourth_src")
		DirAccess.make_dir_recursive_absolute(fourth_src)
		var made := OS.execute("ln", ["-s", home.path_join("outside"), fourth_src.path_join("sounds")]) == 0
		if made:
			var fourth := home.path_join("fourth")
			result = ScenarioAssets.new().export_folder(fourth, data, _write_json, fourth_src)
			_check(result == OK and not FileAccess.file_exists(fourth.path_join("sounds/secret.wav")),
				"sounds 自体がリンクなら写さない")
			OS.execute("rm", [fourth_src.path_join("sounds")])
		else:
			_check(false, "リンクを作れない")
	var third := home.path_join("third")
	result = ScenarioAssets.new().export_folder(third, data, _fail_write, first)
	_check(result != OK and not DirAccess.dir_exists_absolute(third), "失敗したら sounds/ も消える")
