# 差し替えの予約と実行を区別し、実際に物が変わったときだけ章への合図を記録する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Maps := preload("res://scripts/battle_map.gd")
const Runner := preload("res://scripts/gimmick_runner.gd")

class BattleProbe extends RefCounted:
	var map: Maps
	var rules := {"tick_rate": 30}
	var signals: Array[String] = []
	var object_cells_changed: Array[Vector2i] = []

	# 合図を受け取った順を記録する。
	func record_battle_signal(id: String) -> void:
		signals.append(id)

	# この試験では戦闘計算への通知先を作らない。
	func update_cell_kinds(_cells: PackedInt32Array) -> void:
		pass


func _initialize() -> void:
	var data := Loader.load_all({"map": "maps/town_workshop.json", "squads": []})
	var battle := BattleProbe.new()
	battle.map = Maps.new()
	battle.map.setup(data.map, data.terrains, data.rules, data.objects)
	var runner := Runner.new()
	var valid := {"type": "object_change", "at": 1.0, "area": "木橋",
		"from": "bridge_wood", "to": "bridge_debris", "result_signal": " 崩落 "}
	var missing := valid.merged({"area": "未設定", "result_signal": "存在しない橋"}, true)
	var repeat := valid.merged({"at": 1.1, "result_signal": "二度目"}, true)
	runner.setup(battle, [{"name": "水路", "result_signal": "台本開始", "tracks": [valid, missing, repeat]}])
	runner.step(1)
	var before := battle.signals == ["台本開始"]
	runner.step(30)
	var collapsed: bool = battle.map.object_by_event_name("水路の木橋").get("id") == "bridge_debris"
	var success := collapsed and battle.signals == ["台本開始", "崩落"]
	runner.step(33)
	var once := battle.signals == ["台本開始", "崩落"]
	var checks := [before, success, once]
	var labels := ["差し替えより先に開始の合図だけ届く", "実際の差し替えだけが合図を返す", "同じ物の再指定で合図が増えない"]
	var failures := 0
	for i in checks.size():
		if not checks[i]:
			failures += 1
			print("NG ", labels[i])
	print("物の差し替えから章への合図 成功 %d、失敗 %d" % [checks.size() - failures, failures])
	quit(int(failures > 0))
