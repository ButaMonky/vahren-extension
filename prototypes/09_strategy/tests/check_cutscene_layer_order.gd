# 旧演出の安定な並べ替え、表示順から参照する配列番号、鍵と名前を調べる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	var scene := {"duration": 2.0, "tracks": [
		track("caption", "caption"), track("hero1", "portrait"), track("cam", "camera"),
		track("scene", "composition"), track("hero2", "portrait"), track("sky", "background")]}
	scene.tracks[3].shot = {"duration": 2.0, "tracks": [track("child_txt", "caption"), track("child_bg", "background")]}
	var upgraded: Dictionary = Cuts.upgrade_layer_order(scene)
	check(upgraded.get("layer_order") == "free" and not scene.has("layer_order"), "元を変えず旧作品を移行")
	check(ids(upgraded.tracks) == ["sky", "hero1", "cam", "hero2", "scene", "caption"], "奥から手前へ種類の順位で安定に変換")
	var nested: Dictionary = upgraded.tracks.filter(func(t: Dictionary) -> bool: return t.kind == "composition")[0].shot
	check(nested.get("layer_order") == "free" and ids(nested.tracks) == ["child_bg", "child_txt"], "子の順番も変換")
	var free := scene.duplicate(true)
	free.layer_order = "free"
	var kept: Dictionary = Cuts.upgrade_layer_order(free)
	check(ids(kept.tracks) == ids(free.tracks), "順番指定済みの作品は作者の順を保つ")
	var pose := Cuts.sample(free, 1.0)
	check(ids(pose.get("order", [])) == ["caption", "hero1", "scene", "hero2", "sky"], "描かないカメラを除いて並べる")
	check(pose.get("order", []).map(func(item: Dictionary) -> int: return item.slot) == [0, 0, 0, 1, 0], "種類別の配列の位置を渡す")
	check(Cuts.validate(free).is_empty(), "有効な作者の順を受け入れる")
	free.tracks[0].locked = 1
	check(not Cuts.validate(free).is_empty(), "鍵は真偽値だけ")
	free.tracks[0].locked = true
	free.tracks[0].name = 42
	check(not Cuts.validate(free).is_empty(), "名前は文字だけ")
	free.tracks[0].name = "説明の字幕"
	check(Cuts.validate(free).is_empty() and not Cuts.sample(free, 1.0).captions.is_empty(), "鍵は遊ぶ画面の表示を変えない")
	print("自由な重ね順の計算　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func track(id: String, kind: String) -> Dictionary:
	var value := {"id": id, "kind": kind, "start": 0.0, "end": 2.0}
	if kind in ["portrait", "background"]:
		value.source = "fixture.png"
	return value


func ids(tracks: Array) -> Array:
	return tracks.map(func(item: Dictionary) -> String: return item.id)


func check(ok: bool, title: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
