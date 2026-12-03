# 自作の橋の台本を刻みの直前・境界・途中で往復し、保存した台本を通常戦闘でも動かす。
extends "res://tests/editor_gimmick_bridge_preview.gd"

const Loader := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Maps := preload("res://scripts/battle_map.gd")
const BANK := Vector2i(19, 14)
const TITLE := "試験用の木橋と河岸"

# 同じ秒に物・通行・判定・河岸の高さ・演出がそろうかを一つの台本で調べる。
func _initialize() -> void:
	await launch()
	ed._open_path("res://data/maps/town_workshop.json")
	OldWater.block_on_map(ed.map)
	ed.set_mode("gimmick")
	ed.begin_edit()
	ed.set_cell(Vector2i(2, 2), "water", 4, -1)
	ed.set_cell(Vector2i(3, 2), "grass", 4, -1)
	ed.end_edit()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	tool.select_event(1)
	tool.duplicate_event()
	tool.rename_event(TITLE)
	tool.set_event_trigger("", "", "return battle_tick() >= 4")
	var tracks: Array = tool.doc().tracks
	tracks.append({"type": "terrain", "t0": 0.8, "duration": 0.4, "cells": [[BANK.x, BANK.y, 12, "rock"]]})
	tracks.append({"type": "sound", "at": 0.5, "sound": "rumble"})
	tracks.append({"type": "lightning", "at": [0.1, 0.95]})
	tracks.append({"type": "sound_each_lightning", "sound": "thunder", "delay": 0.2})
	tracks.append({"type": "flood", "t0": 0.0, "t1": 0.4, "rise": 1, "area": [[2, 2], [3, 2]]})
	tool.changed()
	var original: Dictionary = ed.map_for_save().duplicate(true)
	var initial_height: int = ed.map.h_at(BANK)
	tool.seek(0.995)
	check("指定した区画の氾濫が途中のしぶきに反映される", ed.map.h_at(Vector2i(3, 2)) == 5 and tool._gv._splash.emitting)
	check("崩落直前の半コマで橋と足場を先に消さない", _bridge(ed.map, "bridge_wood", true) and _zones(tool).is_empty())
	check("止めた時刻へ飛んでも効果音を鳴らさない", not _sound(tool).playing)
	tool.seek(1.0)
	check("最初の崩落コマで橋と最初の判定が同時に変わる", _bridge(ed.map, "bridge_debris", false) and _zones(tool) == [23])
	var mid_height: int = ed.map.h_at(BANK)
	check("河岸は地形変更の途中の高さになる", mid_height == initial_height + 6)
	var offset: Vector2 = ed.camera.offset
	var bolt: PackedVector2Array = tool._gv._bolt.pts.duplicate()
	tool.process(1.0)
	check("停止中は揺れの位置が動かない", ed.camera.offset == offset and not offset.is_zero_approx())
	check("停止中の実時間でしぶきの期間を消費しない", tool._gv._splash.emitting)
	tool.seek(1.095)
	check("2段目の判定を半コマ早く出さない", _zones(tool) == [23])
	tool.seek(1.1)
	check("境界で1段目から2段目だけに切り替わる", _zones(tool) == [22])
	tool.seek(1.195)
	check("判定の終了直前も2段目が残る", _zones(tool) == [22])
	tool.seek(1.2)
	check("終了コマで判定が消え河岸が最終高さになる", _zones(tool).is_empty() and ed.map.h_at(BANK) == initial_height + 12)
	tool.seek(2.0)
	tool.seek(1.3)
	check("巻き戻しても発生期間を過ぎたしぶきを再点火しない", not tool._gv._splash.emitting)
	tool.seek(0.1)
	tool.seek(1.0)
	check("往復しても雷の形・揺れ・高さが再現される", tool._gv._bolt.pts == bolt and ed.camera.offset == offset and ed.map.h_at(BANK) == mid_height)
	tool.toggle_play()
	tool.process(0.01)
	check("途中から再生すると有効区間の効果音を聞ける", _sound(tool).playing)
	check("雷鳴は一つ目だけが届く", _audible_thunder(tool, 0) and not _audible_thunder(tool, 1))
	tool.process(0.15)
	check("指定の遅れを過ぎると二つ目の雷鳴も重なる", _audible_thunder(tool, 0) and _audible_thunder(tool, 1))
	tool.toggle_play()
	tool.process(0.01)
	check("再び一時停止すると音も止まる", not _sound(tool).playing)
	check("停止操作で遅延付きの雷鳴も止まる", not _audible_thunder(tool, 0) and not _audible_thunder(tool, 1))
	tool.seek(12.0)
	tool.toggle_play()
	tool.process(0.01)
	check("終わった効果音を途中再生で蒸し返さない", not _sound(tool).playing)
	tool.toggle_play()
	tool.seek(1.0)
	var saved := temp_dir.path_join("河岸と木橋.json")
	check("崩落中にも元の地図を保存する", ed.map_for_save() == original and ed._export_map(saved))
	tool.stop()
	check("下見終了で元の足場・河岸を復元する", _bridge(ed.map, "bridge_wood", true) and ed.map.h_at(BANK) == initial_height)
	if FileAccess.file_exists(saved):
		_check_battle(saved, mid_height)
	await finish("橋と河岸の時間移動")

# 作成画面と実戦の両方で設置物と通行可能な足場を照合する。
func _bridge(map, id: String, passable: bool) -> bool:
	return map.object_by_event_name("水路の木橋").get("id") == id and map.can_step(Vector2i(21, 14), Vector2i(22, 14), "foot") == passable

# 描画側が使う判定の一覧を読み、同時に複数の区域が出ていないことも確かめる。
func _zones(tool) -> Array:
	var xs := []
	for row: Dictionary in tool._projected_tracks():
		if row.track.type == "hazard" and Schema.hazard_active_at(row.track, row.tick, tool._preview_runner.rate):
			xs.append(int(row.track.rect[0][0]))
	return xs

# 試験用の崩落音のプレイヤーを直接調べる。
func _sound(tool) -> AudioStreamPlayer:
	for item: Dictionary in tool._gv._items:
		if item.tr.type == "sound" and item.tr.sound == "rumble":
			return item.player
	return null

# 壁時計を待たずに、台本の時刻で鳴っている雷を判別する。
func _audible_thunder(tool, index: int) -> bool:
	var player: AudioStreamPlayer = tool._gv._lightning[index].get("player")
	return player != null and player.playing

# 書き出しをゲームの読込口に渡し、条件成立から数えた同じコマを比較する。
func _check_battle(path: String, mid_height: int) -> void:
	var stage := {"map": path, "squads": [
		{"team": 0, "leader": "soldier", "x": 2, "y": 3, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 30, "y": 21, "facing": [-1, 0], "troops": []}]}
	var data := Loader.load_all(stage)
	var map := Maps.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 255, data.gimmicks)
	for tick in range(1, 35):
		sim.step()
		var active: Array = sim.gimmicks.gimmicks.filter(func(g): return g.data.name == TITLE)
		if tick == 3:
			check("保存した台本は実戦の条件を満たすまで待つ", active.is_empty())
		elif tick == 4:
			check("実戦で条件を満たしたコマに一度だけ発動する", active.size() == 1 and active[0].start == 4)
		elif tick == 33:
			check("実戦でも崩落の直前まで渡れる", _bridge(map, "bridge_wood", true))
		elif tick == 34:
			check("実戦の崩落コマで下見と同じ足場と高さになる", _bridge(map, "bridge_debris", false) and map.h_at(BANK) == mid_height)
