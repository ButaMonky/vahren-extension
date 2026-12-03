# 粒子の設定の複製、持ち運び、入力検査と名前の扱いを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const MODEL := "res://scripts/strategy/cutscene_particle_presets.gd"

var passed := 0
var failed := 0


func _initialize() -> void:
	if not ResourceLoader.exists(MODEL):
		_check(false, "粒子のプリセットを保存する処理がある")
		_finish()
		return
	var model = load(MODEL)
	var source := _particle("first", 1.0, 4.0)
	var destination := _particle("second", 6.0, 9.0)
	destination.properties.x = 321.0
	destination.keys.x = [[0.0, 321.0], [1.0, 514.0, "out"]]
	var before := destination.duplicate(true)
	var captured: Dictionary = model.capture(" Scarlet 火の粉 ", source)
	var preset: Dictionary = captured.preset
	if not _check(captured.problem.is_empty() and preset.get("name") == "Scarlet 火の粉",
		"名前を付け、色・風・一斉発生の設定を保存できる形にする"):
		_finish()
		return
	_check(not preset.properties.has("x") and not preset.keys.has("x") and not preset.has("start"),
		"位置と場面の開始時刻を持ち出さない")
	var applied: Dictionary = model.build_track(preset, destination)
	if not _check(applied.problem.is_empty(), "別の粒子帯へ設定を複製"):
		_finish()
		return
	var changed: Dictionary = applied.track
	_check(destination == before and changed.id == before.id and changed.start == before.start
		and changed.end == before.end and changed.properties.x == before.properties.x
		and changed.keys.x == before.keys.x, "元の帯は無変更、複製先のID・時刻・位置とキーを保持")
	_check(changed.emitter == source.emitter and changed.properties.color == source.properties.color
		and changed.keys.color == source.keys.color, "風・空気抵抗・一斉発生・衝突・色曲線を複製")
	changed.emitter.rate = 51
	changed.emitter.bursts[0][1] = 12
	changed.properties.color = "#94deff"
	changed.keys.color[0][1] = "#67d0bc"
	_check(preset.emitter.rate == 27 and preset.emitter.bursts[0][1] == 8
		and preset.properties.color == "#f36913" and source.keys.color[0][1] == "#f36913",
		"同名の設定を使った場面を編集しても保存したプリセットと元の帯を保持")
	var short := _particle("short", 10.0, 10.5)
	var short_before := short.duplicate(true)
	_check(not model.build_track(preset, short).problem.is_empty() and short == short_before,
		"曲線が入らない短い帯には理由を返し、双方の内容を変えない")
	var broken := preset.duplicate(true)
	broken.emitter.bursts = [[1, 10], [1, 2]]
	_check(not model.validate(broken).is_empty(), "壊れた一斉発生を既存の入力検査で拒む")
	broken = preset.duplicate(true)
	broken.properties.x = 10.0
	_check(not model.validate(broken).is_empty(), "プリセットの見た目の欄に位置を混ぜられない")
	_check(not model.capture("   ", source).problem.is_empty(), "名前なしの保存を案内する")
	_files(model, preset, destination)
	_finish()


func _particle(id: String, start: float, end: float) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate()
	emitter.merge({"rate": 27, "wind_angle": 90.0, "wind_strength": 71.0, "drag": 0.6,
		"continuous": true, "bursts": [[2, 8], [11, 3]], "burst_period": 30,
		"colliders": [{"shape": "segment", "a": [0.0, 700.0], "b": [1920.0, 700.0],
			"response": "bounce", "restitution": 0.6}]}, true)
	return {"id": id, "kind": Cuts.PARTICLE, "start": start, "end": end, "emitter": emitter,
		"properties": {"x": 405.0, "color": "#f36913", "size": 21.0},
		"keys": {"x": [[0.0, 405.0], [0.25, 501.0]],
			"color": [[0.0, "#f36913"], [1.0, "#fee399", "in"]] if end - start >= 1.0 else []}}


func _files(model, preset: Dictionary, destination: Dictionary) -> void:
	var dir := "user://preset-numeric-%d" % Time.get_ticks_usec()
	var library := dir.path_join("library")
	var receiving := dir.path_join("receiving")
	DirAccess.make_dir_recursive_absolute(dir)
	_check(model.save_new(library, preset).is_empty(), "名前付きJSONをライブラリへ保存")
	var duplicate := preset.duplicate(true)
	duplicate.name = "SCARLET 火の粉"
	duplicate.emitter.rate = 60
	_check(not model.save_new(library, duplicate).is_empty(), "同じ名前による上書きを防ぐ")
	var bad := FileAccess.open(library.path_join("broken.json"), FileAccess.WRITE)
	bad.store_string("{破損")
	bad.close()
	var records: Dictionary = model.library(library)
	_check(records.presets.size() == 1 and records.ignored == 1,
		"壊れたファイルを除き、保存したプリセットを読み直す")
	_check(model.search(records.presets, "scarlet 火").size() == 1
		and model.search(records.presets, "霧").is_empty(), "名前の部分一致を大文字小文字に関係なく検索")
	var portable := dir.path_join("火の粉.json")
	_check(model.write_file(portable, preset).is_empty(), "プリセット自体を書き出せる")
	var imported: Dictionary = model.read_file(portable)
	_check(imported.problem.is_empty() and model.save_new(receiving, imported.preset).is_empty(),
		"別のライブラリへ持ち込める")
	DirAccess.remove_absolute(portable)
	_check(not model.read_file(portable).problem.is_empty(), "消えたプリセットファイルを開くと理由を返す")
	_clear_files(library)
	var received: Dictionary = model.library(receiving)
	var result: Dictionary = model.build_track(received.presets[0], destination)
	_clear_files(receiving)
	DirAccess.remove_absolute(dir)
	_check(result.problem.is_empty()
		and Cuts.validate({"duration": 10.0, "tracks": [result.track]}).is_empty()
		and float(result.track.emitter.rate) == 27.0 and result.track.properties.color == "#f36913",
		"プリセットファイルを移動・消去しても適用した演出は参照切れせず、再生用の検査を通る")


func _clear_files(directory: String) -> void:
	for file: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(file))
	DirAccess.remove_absolute(directory)


func _check(ok: bool, name: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: ", name)
	return ok


func _finish() -> void:
	print("粒子プリセットの保存と複製　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
