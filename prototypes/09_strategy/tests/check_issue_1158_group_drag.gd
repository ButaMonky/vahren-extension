# 複数の帯を動かす計画の時刻、段、衝突回避と失敗時の挙動を確認する。
extends SceneTree

const KeyTools := preload("res://scripts/strategy/cutscene_key_tools.gd")
const Layers := preload("res://scripts/strategy/cutscene_layers.gd")

var _ok := 0
var _failed := 0


# 試験を実行し、失敗があれば終了コードを返す。
func _initialize() -> void:
	var api: Variant = KeyTools
	if _check(api.has_method("group_drag_plan"), "複数帯の移動計画を作れる"):
		_clamps(api)
		_collisions(api)
		_rejections(api)
		_reference(api)
	print("複数帯の移動計画　成功 %d、失敗 %d" % [_ok, _failed])
	quit(int(_failed != 0))


# 開始時刻と段の上端に収まるよう、共通の移動量を抑える。
func _clamps(api: Variant) -> void:
	var shot := _shot([_band("first", 2, 1.0, 2.0), _band("second", 4, 3.0, 4.0)])
	var before := shot.duplicate(true)
	var plan: Dictionary = api.group_drag_plan(shot, ["second", "first"], -9.0, -9)
	if _check(plan.problem.is_empty(), "時刻と段の上端へ移せる"):
		_check(is_equal_approx(float(plan.shift), -1.0) and plan.layers == {"first": 1, "second": 3}
			and is_equal_approx(float(plan.duration), 10.0), "0秒と1段目に合わせ、帯同士の時刻差と段差を保つ")
	var bottom: Dictionary = api.group_drag_plan(shot, ["first", "second"], 0.0, Layers.LAYER_HARD_MAX)
	_check(bottom.problem.is_empty() and bottom.layers == {
		"first": Layers.LAYER_HARD_MAX - 2, "second": Layers.LAYER_HARD_MAX,
	}, "最下段への移動でも帯同士の段差を保つ")
	_check(shot == before, "上端と最下段への移動計画で元の場面を編集しない")


# 固定帯に順番に当たるたび、選択全体を次の空きへ進める。
func _collisions(api: Variant) -> void:
	var shot := _shot([
		_band("first", 2, 1.0, 2.0),
		_band("block_first", 3, 2.5, 4.0),
		_band("block_later", 3, 6.5, 9.0),
		_band("second", 4, 3.0, 4.0),
		_band("block_other", 5, 6.5, 8.0),
	])
	var before := shot.duplicate(true)
	var leading := _shot([_band("a",1,1.0/60,12.0/60), _band("b",2,11.0/60,30.0/60), _band("c",3,2.0/60,12.0/60)])
	var edge: Dictionary = api.group_drag_plan(leading, ["a","c"], 0.0, 1, true)
	_check(edge.shift == -1.0/60, "先頭の空きに1コマ戻して収まる")
	var result := KeyTools.translate_bands(leading, ["a","c"], edge.shift, edge.layers, 60.0)
	_check(result.problem.is_empty() and result.shot.tracks[0].start == 0.0, "先頭と次の帯に接して確定")
	var near: Dictionary = api.group_drag_plan(shot, ["first", "second"], 1.0, 1)
	_check(near.problem.is_empty() and near.shift == 0.5 and near.duration == shot.duration, "近い手前に置けば延長不要")
	var plan: Dictionary = api.group_drag_plan(shot, ["first", "second"], 4.5, 1)
	if not _check(plan.problem.is_empty(), "複数の段に固定帯があっても空きを探せる"):
		return
	_check(is_equal_approx(float(plan.shift), 8.0) and plan.layers == {"first": 3, "second": 5}
		and is_equal_approx(float(plan.duration), 12.0), "3本の固定帯を順に避け、最後の終了まで場面を延長する")
	var reversed: Dictionary = api.group_drag_plan(shot, ["second", "first"], 4.5, 1)
	_check(reversed == plan, "選択の順番にかかわらず同じ移動先になる")
	var extended := shot.duplicate(true)
	extended.duration = plan.duration
	var moved := KeyTools.translate_bands(extended, ["first", "second"], plan.shift, plan.layers)
	_check(moved.problem.is_empty(), "固定帯の終点と境界が接する計画を確定できる")
	_check(shot == before, "衝突回避と延長の計画で元の場面を編集しない")


# AviUtl ExEdit2 2.1.21a の実機で確認した30fpsの配置を再現する。
func _reference(api: Variant) -> void:
	var shot := _shot([_band("circle", 1, 0.0, 13.0), _band("square", 2, 0.0, 13.0),
		_band("text", 3, 2.2, 394.0 / 30.0)])
	shot.duration = 394.0 / 30.0
	var all: Dictionary = api.group_drag_plan(shot, ["circle", "square", "text"], 0.8, 1)
	_check(all.problem.is_empty() and is_equal_approx(float(all.duration) * 30.0, 418.0)
		and is_equal_approx(float(all.shift), 0.8), "全選択では相互に干渉せず24フレーム移動する")
	var shapes: Dictionary = api.group_drag_plan(shot, ["circle", "square"], 0.8, 1)
	_check(shapes.problem.is_empty() and is_equal_approx(float(shapes.duration) * 30.0, 784.0)
		and is_equal_approx(float(shapes.shift) * 30.0, 394.0), "図形だけなら二本とも字幕の直後から始まる")


# 移せない帯を含む場合は、移動計画をまとめて拒否する。
func _rejections(api: Variant) -> void:
	var locked := _band("locked", 3, 2.0, 3.0)
	locked.locked = true
	var shot := _shot([_band("first", 1, 1.0, 2.0), locked])
	var before := shot.duplicate(true)
	for id: String in ["locked", "missing"]:
		var plan: Dictionary = api.group_drag_plan(shot, ["first", id], 1.0, 1)
		_check(not plan.problem.is_empty() and shot == before, "移動できない帯を含むと全体を拒む（%s）" % id)


# 検査用の立ち絵の帯を作る。
func _band(id: String, layer: int, start: float, end: float) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": start, "end": end, "source": "picture.png"}


# 10秒の場面に検査対象の帯を配置する。
func _shot(tracks: Array) -> Dictionary:
	return {"duration": 10.0, "layer_order": "free", "tracks": tracks}


# 失敗した照合箇所を記録する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_failed += 1
		push_error(label)
	return ok
