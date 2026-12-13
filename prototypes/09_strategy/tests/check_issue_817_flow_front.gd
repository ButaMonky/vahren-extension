# #817 鉄砲水：川に沿って進む濁流の前線（当たり判定の形 "flow"）を確かめる。
#   前線は曲がった道筋に沿って進み、前線が通った所だけ当たる。押す向きはその場所の道筋の向き。
#   流され方（#818）と組み合わせられること、途中保存（F5）の後も続きが同じこと、
#   今までの四角の当たり判定が変わらないこと、エディターの欄と下見の前線の位置も確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")

# L 字の川（マスの番号。中心を通る）：(2,5) → (20,5) → (20,25)。1 秒に始まり、前線は 4 マス/秒、幅 3、押す強さ 3 マス/秒。
const RIVER := {"type": "hazard", "shape": "flow", "t0": 1.0, "t1": 21.0, "dps": 0,
	"path": [[2, 5], [20, 5], [20, 25]], "front_speed": 4, "width": 3, "strength": 3}

var _data := {}
var _success := 0
var _failure := 0


func _initialize() -> void:
	_data = Loader.load_all()
	_run()
	print("濁流の前線（#817）　成功 %d、失敗 %d" % [_success, _failure])
	quit(int(_failure != 0))


# 1人だけの部隊（自分では歩かない）：0 は最初の区間の上（始点から 4 マス）、1 は曲がった後（始点から 31 マス）、
# 2 は川から 4 マス離れた所。3 は遠くの敵。
func _fixture(tracks: Array, squads: Array = []) -> Sim:
	var raw := Map.blank_dict(40, 30)
	raw.terrain_palette = {"g": "grass"}
	var board := Map.new()
	board.setup(raw, _data.terrains, _data.rules, _data.objects)
	var list: Array = squads if not squads.is_empty() else [
		{"team": 0, "leader": "soldier", "x": 6.5, "y": 5.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 0, "leader": "soldier", "x": 20.5, "y": 18.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 0, "leader": "soldier", "x": 10.5, "y": 9.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 38.5, "y": 28.5, "facing": [-1, 0], "troops": [], "hold": true}]
	var sim := Sim.new()
	sim.setup(board, {"squads": list}, _data.units, _data.rules, 817, [{"name": "濁流", "tracks": tracks}],
		_data.effects, _data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _step_to(sim: Sim, tick: int) -> void:
	while sim.tick < tick:
		sim.step()


func _run() -> void:
	_check_front()
	_check_sweep()
	_check_checkpoint()
	_check_rect_unchanged()
	_check_editor()


func _check_front() -> void:
	var sim := _fixture([RIVER.duplicate(true)])
	var a0 := sim.pos[0]
	var b0 := sim.pos[1]
	var c0 := sim.pos[2]
	_step_to(sim, 30 + 15)   # 前線は 2 マス（0 番の 1.5 マス手前より前）
	_check(sim.pos[0] == a0, "前線より先（まだ届かない所）のユニットは押されない")
	_step_to(sim, 30 + 60)   # 前線は 8 マス
	_check(sim.pos[0].x > a0.x + 0.5 and is_equal_approx(sim.pos[0].y, a0.y), "前線が通った所は最初の区間の向き（右）に押される")
	_step_to(sim, 240)   # 前線は 28 マス（1 番は 31 マス）
	_check(sim.pos[1] == b0, "曲がった先の、前線がまだの所は押されない")
	_step_to(sim, 330)
	print("  0 番：%s → %s　1 番：%s → %s" % [a0, sim.pos[0], b0, sim.pos[1]])
	_check(sim.pos[1].y > b0.y + 0.5 and is_equal_approx(sim.pos[1].x, b0.x), "前線が通ると曲がった後の向き（下）に押される")
	_check(sim.pos[0].y > a0.y + 1.0 and absf(sim.pos[0].x - 20.5) < 1.5, "流されたユニットは角で向きを変えて下へ流れる")
	_check(sim.pos[2] == c0, "川の幅の外は押されない")


# 流され方（#818）と組み合わせる：隊長は川の外、兵は川の中。carry の兵は流されている間、歩いて戻らない。
func _check_sweep() -> void:
	var squads := [
		{"team": 0, "leader": "soldier", "x": 8.5, "y": 7.5, "facing": [0, 1], "troops": [{"type": "soldier", "count": 1}],
			"hold": true},
		{"team": 1, "leader": "soldier", "x": 38.5, "y": 28.5, "facing": [-1, 0], "troops": [], "hold": true}]
	var moved := {}
	for mode in ["none", "carry"]:
		var river: Dictionary = RIVER.duplicate(true)
		river.sweep = mode
		river.t1 = 4.0
		var sim := _fixture([river], squads)
		var start := sim.pos[1]
		_step_to(sim, 119)
		moved[mode] = sim.pos[1].x - start.x
	print("  兵が流された距離：none %.3f、carry %.3f" % [moved.none, moved.carry])
	_check(moved.carry > moved.none + 1.0 and moved.none >= 0.0, "流れ＋carry：川の中では歩いて戻らず、none より遠くへ流される")


func _check_checkpoint() -> void:
	var a := _fixture([RIVER.duplicate(true)])
	var b := _fixture([RIVER.duplicate(true)])
	if not _check(a.prepare_checkpoint() and b.prepare_checkpoint(), "途中保存の準備"):
		return
	_step_to(a, 150)
	var saved := a.capture_checkpoint()
	if not _check(not saved.is_empty() and b.restore_checkpoint(saved), "前線が進んでいる途中で保存して別の計算へ戻す"):
		return
	_check(b.pos == a.pos and b.tick == a.tick, "戻した直後の位置と刻みが同じ")
	for i in 200:
		a.step()
		b.step()
	_check(b.pos == a.pos and a.pos[1].y > 19.0, "戻した後も前線が進み、続きが同じ")
	# C++ の途中保存に流れが入る（流れの無い計算へ戻しても前線が進む）。
	var c := _fixture([])
	var d := _fixture([RIVER.duplicate(true)])
	_step_to(d, 150)
	var restored: bool = c.native.restore_checkpoint(d.native.capture_checkpoint())
	for i in 200:
		c.native.step()
		d.native.step()
	_check(restored and c.native.get_positions() == d.native.get_positions(), "C++ の途中保存に流れの道筋と前線が入る")


# 今までの四角の当たり判定（#818 の none と同じ形）：押された距離と戻った距離が今までの値のまま。
func _check_rect_unchanged() -> void:
	var rect := {"type": "hazard", "t0": 1.0, "t1": 2.0, "shape": "rect", "rect": [[0, 2], [39, 2]], "dps": 0, "push": [6, 0]}
	var squads := [
		{"team": 0, "leader": "soldier", "x": 8.5, "y": 3.5, "facing": [0, 1], "troops": [{"type": "soldier", "count": 1}],
			"hold": true},
		{"team": 1, "leader": "soldier", "x": 38.5, "y": 12.5, "facing": [-1, 0], "troops": [], "hold": true}]
	var sim := _fixture([rect], squads)
	_step_to(sim, 29)
	var x29 := sim.pos[1].x
	_step_to(sim, 59)
	var x59 := sim.pos[1].x
	_step_to(sim, 119)
	print("  四角：押された %.3f、戻った %.3f（#818 の前の値 4.000・3.817）" % [x59 - x29, x59 - sim.pos[1].x])
	_check(absf(x59 - x29 - 4.0) < 0.001 and absf(x59 - sim.pos[1].x - 3.817) < 0.001, "四角の当たり判定は今まで通り")


func _check_editor() -> void:
	var fields: Array = Schema.fields("hazard")
	var keys: Array = fields.map(func(f: Dictionary) -> String: return String(f.key))
	_check(["shape", "path", "front_speed", "width", "strength", "tail", "sweep"].all(func(k: String) -> bool: return keys.has(k)),
		"エディターの当たり判定に形・道筋・前線の速さ・幅・強さ・tail の欄がある")
	var shapes: Array = Schema.choices("hazard_shapes", null).map(func(c: Array) -> String: return String(c[0]))
	_check(shapes[0] == "rect" and shapes.has("flow"), "形の選択肢は四角が先頭で、流れがある")
	var points := Schema.parse_points("2,5 20,5、20,25 x,1 3")
	_check(points == [[2, 5], [20, 5], [20, 25]] and Schema.points_text(points) == "2,5 20,5 20,25",
		"道筋の欄の文字と点の並びを行き来できる（読めない組は飛ばす）")
	var front := Schema.flow_front(RIVER, 30 + 150, 30)   # 前線は 20 マス：角（18 マス）から 2 マス下
	_check(front.is_equal_approx(Vector2(20.5, 7.5)) and Schema.flow_front(RIVER, 29, 30).x < 0.0,
		"下見の前線の位置は曲がった道筋に沿う")


func _check(condition: bool, label: String) -> bool:
	if condition:
		_success += 1
	else:
		_failure += 1
		push_error("失敗：" + label)
	print(("ok " if condition else "NG ") + label)
	return condition
