# 二つのイベントを重ね、時間を前後に動かしたときの足場・表示・当たり判定と保存を確かめる。
extends "res://tests/editor_gimmick_bridge_preview.gd"

const TIMED_BRIDGE := "時刻指定の橋の崩落"
const BRIDGE_NAME := "水路の木橋"
const START := 2.0
const DELAYED_START := 800.0


func _initialize() -> void:
	await launch()
	if DisplayServer.get_name() == "headless":
		await _check_delayed_terrain_cache()
		await finish("時間移動と経路の下見")
		return
	ed._open_path("res://data/maps/town_workshop.json")
	OldWater.block_on_map(ed.map)
	ed.set_mode("gimmick")
	ed.split_view.restore({"enabled": true, "active": "iso", "linked": false, "ratio": 0.43,
		"centers": {"top": Vector2(23, 14), "iso": Vector2(23, 14)},
		"zooms": {"top": 0.95, "iso": 0.88}})
	ed.minimap.hide()
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	var list := ed.find_child("GimmickEventList", true, false) as ItemList
	var ensemble := ed.find_child("GimmickEnsemblePreview", true, false) as CheckButton
	check("台本一覧と戦闘全体の下見の切替を操作できる", list != null and list.item_count == 2 and ensemble != null)
	if list == null or list.item_count != 2 or ensemble == null:
		await finish("戦闘全体の下見")
		return
	list.item_selected.emit(1)
	tool.duplicate_event()
	tool.rename_event(TIMED_BRIDGE)
	tool.set_event_trigger("", "", "")
	tool.set_event_start(START)
	tool.doc().tracks.append({"type": "rain", "kind": "snow", "keys": [[0, 0.35]]})
	await settle()
	var raw: Dictionary = ed.map_for_save().duplicate(true)
	await tap(ensemble.get_global_rect().get_center())
	check("切替を押すと戦闘全体の下見になる", ensemble.button_pressed and tool.ensemble_preview)
	if not tool.ensemble_preview:
		await finish("戦闘全体の下見")
		return

	await scrub(tool, 1.15)
	check("崩落前は橋を渡れ、雨だけが降る", _bridge_is("bridge_wood", true) and _weather_emits(tool, "rain")
		and not _weather_emits(tool, "snow"))
	check("元の崩落はLuaの条件待ちに残り、時刻指定の台本とは別に扱う", _timed_entries(tool))
	await scrub(tool, START + 0.6)
	var before := await view_bytes()
	check("台本が始まると雨と雪が重なる", _weather_emits(tool, "rain") and _weather_emits(tool, "snow"))
	check("崩落前の足場と当たり判定", _bridge_is("bridge_wood", true) and _hazards(tool).is_empty())

	# ボタンを押したまま再生位置を動かし、離すより先に地図と当たり判定を読む。
	var drag_end := await _scrub_while_held(tool, START + 1.15)
	check("ドラッグ中に橋が崩れ、足場が消える", _bridge_is("bridge_debris", false)
		and is_equal_approx(tool.time, START + 1.15))
	var rows := _hazards(tool)
	check("現時刻に合った崩落の当たり判定だけが有効", rows.size() == 1
		and _matches_hazard(rows[0].track.get("rect", [])))
	check("崩落中も雨と雪が降り続ける", _weather_emits(tool, "rain") and _weather_emits(tool, "snow"))
	mouse(drag_end, false)
	var during := await view_bytes()
	check("真上と斜めの両方で崩落の場面が描き変わる", before[0] != during[0] and before[1] != during[1])

	var screenshot := OS.get_environment("VAHREN_ENSEMBLE_CAPTURE")
	if not screenshot.is_empty():
		root.get_texture().get_image().save_png(screenshot)

	# ほかの台本を選んでも、下見の時刻と崩れた状態を保つ。
	list.item_selected.emit(0)
	check("雨の台本を選び直しても下見の時刻と状態を保つ", is_equal_approx(tool.time, START + 1.15)
		and tool.ensemble_preview and _bridge_is("bridge_debris", false))
	var destination: String = temp_dir.path_join("ensemble-preview.work.json")
	check("崩落の下見中に保存しても元の地図を書き出す", ed.map_for_save() == raw and ed._save(destination))

	await scrub(tool, START + 0.6)
	var rewound := await view_bytes()
	check("巻き戻すと足場が戻って当たり判定が消える", _bridge_is("bridge_wood", true)
		and _hazards(tool).is_empty() and _weather_emits(tool, "rain"))
	check("巻き戻すと真上と斜めの両方が更新される", rewound[0] != during[0] and rewound[1] != during[1])
	await scrub(tool, 1.15)
	check("雪の始まりより前に戻すと雨だけが残る", _weather_emits(tool, "rain") and not _weather_emits(tool, "snow"))
	await tap(ensemble.get_global_rect().get_center())
	check("全体の下見を解除すると元の地図と再生位置に戻る", not tool.ensemble_preview
		and not tool._preview and is_zero_approx(tool.time) and ed.map_for_save() == raw)
	ed.close_tab(ed.doc_i, true)
	ed._open_path(destination)
	check("保存した作業ファイルを開き直しても橋は崩れず、三つの台本が残る",
		_bridge_is("bridge_wood", true) and ed.gimmick_docs.size() == 3
		and ed.gimmick_docs[1].data.has("trigger") and ed.gimmick_docs[2].data.start.t == START)
	await _check_delayed_terrain_cache()
	await finish("戦闘全体の下見")


# 遠い時刻の地形変更で、温めた経路と巻き戻し後の経路を照合する。
func _check_delayed_terrain_cache() -> void:
	ed._open_dict(ed.BattleMap.blank_dict(32, 24))
	ed.set_mode("gimmick")
	await settle()
	var tool = ed.tools[ed._tool_numbers.tool_gimmick]
	if tool.ensemble_preview:
		tool.set_ensemble_preview(false)
	var source := Vector2i(8, 8)
	var target := Vector2i(9, 8)
	var base: int = ed.map.h_at(target)
	var delta := maxi(8, ed.map.movement_limits("foot").x + 1)
	ed.new_gimmick_doc("", {
		"format": "vahren-gimmick", "version": 1, "name": "離れた時刻の段差",
		"start": {"type": "time", "t": DELAYED_START},
		"tracks": [{"type": "terrain", "t0": 1.0, "duration": 0.5, "ease": "linear",
			"cells": [[target.x, target.y, delta, "", 0.25]]}],
	})
	tool.select_event(0)
	tool.set_ensemble_preview(true)
	check("平地で経路を計算してから長い空白をまたぐ", _cached_step(source, target))
	var clock := Time.get_ticks_usec()
	tool.seek(DELAYED_START - 1.0)
	var gap_ms := (Time.get_ticks_usec() - clock) / 1000.0
	check("空白をまたいでも開始前は地形と経路が変わらない", ed.map.h_at(target) == base
		and _cached_step(source, target) and tool._ptick == roundi((DELAYED_START - 1.0) * tool._preview_runner.rate))
	tool.seek(DELAYED_START + 1.2)
	check("台本開始とトラック開始を過ぎてもマスの個別遅延を守る", ed.map.h_at(target) == base
		and _cached_step(source, target))
	tool.seek(DELAYED_START + 1.8)
	check("地形だけが変わっても計算済みの経路が崖を反映する", ed.map.h_at(target) == base + delta
		and not ed.map.can_step(source, target, "foot") and not _cached_step(source, target))
	clock = Time.get_ticks_usec()
	tool.seek(DELAYED_START + 1.2)
	var rewind_ms := (Time.get_ticks_usec() - clock) / 1000.0
	check("巻き戻して地形が戻ると計算済みの経路も通れる", ed.map.h_at(target) == base
		and ed.map.can_step(source, target, "foot") and _cached_step(source, target))
	print("地形の時間移動　空白 %.1f 秒を進む %.2f ms・段差を戻す %.2f ms" % [DELAYED_START - 1.0, gap_ms, rewind_ms])
	tool.set_ensemble_preview(false)


# 隣接の直接判定と別に、経路探索が使う直前の入辺を読む。
func _cached_step(source: Vector2i, target: Vector2i) -> bool:
	var edges: Dictionary = ed.map.incoming_edges("foot")
	var direction: int = ed.BattleMap.DIRS8.find(target - source)
	return int(edges.nb[ed.map.idx(target) * ed.BattleMap.DIRS8.size() + direction]) == ed.map.idx(source)


# 二つの台本を登録し、条件に達していない別の台本を再生に入れない。
func _timed_entries(tool) -> bool:
	if tool._preview_runner == null:
		return false
	var events: Array = tool._preview_runner.gimmicks
	var notice := ed.find_child("GimmickEnsembleNotice", true, false) as Label
	return events.size() == 2 and events[0].data.name == "天気：雨" and events[0].start == 0 \
		and events[1].data.name == TIMED_BRIDGE and events[1].start == 60 \
		and notice != null and notice.text.contains("水路の木橋の崩落")


# 地面の物と実際の歩行判定を同じ時点で読む。
func _bridge_is(id: String, walkable: bool) -> bool:
	return ed.map.object_by_event_name(BRIDGE_NAME).get("id", "") == id \
		and ed.map.can_step(Vector2i(21, 14), Vector2i(22, 14), "foot") == walkable


# その時刻に地図へ描かれる判定だけを拾う。
func _hazards(tool) -> Array:
	var projected: Array = tool._projected_tracks()
	return projected.filter(func(row: Dictionary) -> bool:
		return row.track.type == "hazard" and Schema.hazard_active_at(row.track, row.tick, 30))


# ファイルから読み込んだ数値は小数として届くため、座標を整数として照合する。
func _matches_hazard(rect: Array) -> bool:
	return rect.size() == 2 and int(rect[0][0]) == 22 and int(rect[0][1]) == 14 \
		and int(rect[1][0]) == 24 and int(rect[1][1]) == 15


# 雨と雪の描画用の粒子が実際に有効かを読む。
func _weather_emits(tool, kind: String) -> bool:
	if tool._gv == null:
		return false
	var weather: Dictionary = tool._gv._weather.get(kind, {})
	return not weather.is_empty() and weather.rain.emitting


# 目盛り上で押したまま動かし、離す処理は呼び出し側に任せる。
func _scrub_while_held(tool, at: float) -> Vector2:
	var timeline = tool._timeline
	var origin: Vector2 = timeline.get_global_rect().position + Vector2(0, 10)
	var before := origin + Vector2(timeline.t_to_x(tool.time), 0)
	var after := origin + Vector2(timeline.t_to_x(at), 0)
	await motion(before, root.get_mouse_position())
	mouse(before, true)
	drag_event(before, after)
	return after
