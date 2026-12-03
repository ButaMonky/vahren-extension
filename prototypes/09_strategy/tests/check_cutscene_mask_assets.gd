# マスクのPNGを通常の素材と同じ経路で持ち運べるかを確かめる。
extends SceneTree

const BattleCutscene := preload("res://scripts/battle_cutscene.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var inner := {"duration": 1.0, "tracks": [{"id":"inner", "kind":"portrait", "source":"figure.png",
		"start":0.0, "end":1.0, "mask":{"kind":"rectangle","enabled":false,"source":"inner-mask.png"}}]}
	var top := {"duration": 1.0, "tracks": [{"id":"outline","kind":"composition",
		"start":0.0, "end":1.0, "mask":{"kind":"png_alpha","source":"outer-mask.png"}, "shot":inner}]}
	var references: Array[String] = []
	BattleCutscene.change_sources(top, func(path: String, kind: String) -> String:
		references.append(kind + " " + path)
		return "packed/" + path)
	_check(references.has("image outer-mask.png"), "素材名のない参照の帯でも、マスクを画像として集める")
	_check(references.has("image inner-mask.png"), "入れ子の立ち絵で以前使っていたPNGも持ち運ぶ")
	_check(top.tracks[0].mask.source == "packed/outer-mask.png" and
		top.tracks[0].shot.tracks[0].mask.source == "packed/inner-mask.png" and
		top.tracks[0].shot.tracks[0].source == "packed/figure.png", "マスクと絵を新しい相対参照に直す")
	print("マスク素材の持ち運び　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
