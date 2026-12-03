# 初期照合を保存時まで保留しても、旧形式・地図切替・異常記録を扱えるか確認する。
extends "res://tests/check_checkpoint_after_switch.gd"


func _initialize() -> void:
	_data = Loader.load_all()
	_check_map_encoding()
	_check_deferred_checkpoint()
	print("初期照合の遅延　成功 %d、失敗 %d" % [_good, _bad])
	quit(int(_bad != 0))


func _check_map_encoding() -> void:
	var raw := Map.blank_dict(12, 10)
	raw.name = "覆いと足場のある地図"
	raw.terrain_palette = {"g": "grass", "d": "dirt"}
	raw.terrain[3] = "gggddggggggg"
	raw["void"] = [[19, 2], [31, 1]]
	raw.cover = [[15, "snow"]]
	raw.side = [[16, "rock"]]
	raw.terrain_overrides = {"grass": {"move_cost": 99}}
	raw.objects = [{"id": "bridge_wood", "x": 5, "y": 3, "event_name": "木橋"}]
	var board := Map.new()
	board.setup(raw, _data.terrains, _data.rules, _data.objects)
	var expected := board.to_dict()
	var frozen := board.editor_snapshot()
	board.heights[0] += 12
	board.terrain[0] = "rock"
	board.objects[0].id = "bridge_debris"
	if _check(board.has_method("encode_saved_grid"), "退避した地図を文字列へ変換できる"):
		var actual: Dictionary = board.call("encode_saved_grid", frozen)
		_check(var_to_bytes(actual) == var_to_bytes(expected) and actual.has("void")
			and actual.has("cover") and actual.has("terrain_overrides"),
			"崖・穴・覆い・差し替え前の物を含め、従来の並び順と全バイト一致")


func _check_deferred_checkpoint() -> void:
	var a := _fixture()
	var b := _fixture()
	if not _check(a.prepare_checkpoint() and b.prepare_checkpoint(), "両方とも初期化を準備できる"):
		return
	var expected := Sim._checkpoint_hash(var_to_bytes([
		a.native.capture_checkpoint(), a.map.to_dict(), a.type_ids, a.effect_ids, a.tag_ids, a.move_ids, a.stage_squad_ids,
		a.siege.cfg, a.siege.roles, a.map.rules, a.map.terrain_defs, a.map.common_terrain_defs, a.move_defs,
		a._checkpoint_object_definitions(), a.stage_events.events, a.stage_events.maps,
		a.stage_events.gimmick_files, a._checkpoint_programs,
	]))
	_check(a._checkpoint_origin.is_empty() and b._checkpoint_origin.is_empty(),
		"初期化の時点で地図の文字列化と照合値の計算を行わない")
	_check(not b.restore_checkpoint(PackedByteArray([1, 2, 3])) and b._checkpoint_origin.is_empty(),
		"サイズが壊れた記録で初期照合を始めない")
	_advance(a, 14)
	_check(a.map_switches == 1 and a._checkpoint_origin.is_empty(), "一度も保存せずに河原へ移っても照合値は保留")
	var post_switch := a.capture_checkpoint()
	if not _check(not post_switch.is_empty() and a._checkpoint_origin == expected,
			"切替後の初回保存も元の地図・部隊による旧照合値を使う"):
		return
	_check(b.restore_checkpoint(post_switch) and _same(a, b) and b._checkpoint_origin == expected,
		"最初の読み込みで照合を作り、同じ盤面と次の予約に戻る")
	var cached := a._checkpoint_origin.duplicate()
	var continued := a.capture_checkpoint()
	_check(continued == post_switch and a._checkpoint_origin == cached, "続けて保存しても最初の照合値を使う")
