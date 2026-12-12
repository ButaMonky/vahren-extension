# #1178：子の変更で親が参照の上限を超えたとき、深さと展開後のトラック数を区別し、影響する親をすべて示す。
extends SceneTree

const Compositions := preload("res://scripts/strategy/cutscene_composition.gd")

var success := 0
var failed := 0


func _initialize() -> void:
	_depth_cases()
	_track_cases()
	_same_name_rows()
	_partial_repair()
	print("入れ子の参照の上限と影響する親　成功 %d、失敗 %d" % [success, failed])
	quit(int(failed != 0))


# 北口・南口は共有の部品を通して4回参照し、短い対照は途中から3回だけ参照する。
func _depth_cases() -> void:
	var leaf := _shot([])
	var extra := _shot([])
	var three := _shot([_ref("r", "parts", "leaf")])
	var two := _shot([_ref("r", "parts", "three")])
	var one := _shot([_ref("r", "parts", "two")])
	# 北口は同じ子を別の経路でも使う（共有の正常対照）。
	var north := _shot([_ref("r", "parts", "one"), _ref("r2", "parts", "two")])
	var south := _shot([_ref("r", "parts", "one")])
	var short := _shot([_ref("r", "parts", "two")])
	var project := {"events": [
		{"id": "parts", "name": "部品", "nodes": [_node("leaf", leaf), _node("three", three), _node("two", two),
			_node("one", one), _node("extra", extra)]},
		{"id": "gate", "name": "門", "nodes": [_node("north", north, "北口"), _node("south", south, "南口"),
			_node("short", short, "短い対照")]},
	]}
	_check(Compositions.issues(project).is_empty(), "4回の参照と、同じ子を別の経路で共有する場面は検査を通る")
	var origin := {"event": "parts", "node": "leaf"}
	var trial := leaf.duplicate(true)
	trial.tracks.append(_ref("add", "parts", "extra"))
	var problem := Compositions.reference_replacement_problem(trial, project, origin, ["add"])
	_check(problem.contains("北口") and problem.contains("南口") and not problem.contains("短い対照"),
		"末端に参照を足す前に、上限を超える親を最初の1件で止めずにすべて示す")
	_check(problem.contains("5階層") and problem.contains("上限は4階層") and not problem.contains("トラック"),
		"深さの超過は実際の参照回数と上限を示し、トラック数の超過と区別する")
	_check(Compositions.replacement_problem(trial, project, origin).contains("南口"),
		"分割の検査でも2件目の親まで示す")
	leaf.tracks.append(_ref("add", "parts", "extra"))
	var rows := Compositions.issues(project)
	var labels: Array[String] = []
	for row: Dictionary in rows:
		labels.append(String(row.label))
	_check(labels.size() == 2 and labels.has("門 ／ 北口") and labels.has("門 ／ 南口"),
		"受理した後の作品の検査では、上限内の短い対照を出さず、北口と南口を出す")
	_check(rows.all(func(row: Dictionary) -> bool: return String(row.problem).contains("5階層")),
		"作品の検査の行にも実際の階層の数を出す")
	_check(_notice(project, origin).contains("北口")
		and _notice(project, origin).contains("南口")
		and not _notice(project, origin).contains("短い対照"),
		"子の編集画面に出す案内でも、影響する親をすべて示す")
	leaf.tracks.pop_back()
	_check(Compositions.issues(project).is_empty() and _notice(project, origin).is_empty(),
		"子の変更を取り消すと、親の検査と案内が消える")


# 255本の子を2回使う親は2＋255×2＝512本で上限ちょうど。子に1本足すと514本になる。
func _track_cases() -> void:
	var bands: Array = []
	for i: int in 255:
		bands.append({"id": "b%d" % i, "kind": "background", "source": "set.png", "start": 0.0, "end": 1.0})
	var big := {"duration": 1.0, "tracks": bands}
	var night := {"duration": 1.0, "tracks": [_ref("x", "parts", "big"), _ref("y", "parts", "big")]}
	var dawn := {"duration": 1.0, "tracks": [_ref("x", "parts", "big"), _ref("y", "parts", "big")]}
	var single := {"duration": 1.0, "tracks": [_ref("x", "parts", "big")]}
	var project := {"events": [
		{"id": "parts", "name": "部品", "nodes": [_node("big", big)]},
		{"id": "gate", "name": "水門", "nodes": [_node("night", night, "夜空"), _node("dawn", dawn, "夜明け"),
			_node("single", single, "一本だけ")]},
	]}
	_check(Compositions.issues(project).is_empty(), "512本ちょうどの親を2つ持つ作品は検査を通る（上限は親ごと）")
	var origin := {"event": "parts", "node": "big"}
	var trial := big.duplicate(true)
	trial.tracks.append({"id": "more", "kind": "background", "source": "set.png", "start": 0.0, "end": 1.0})
	var problem := Compositions.replacement_problem(trial, project, origin)
	_check(problem.contains("夜空") and problem.contains("夜明け") and not problem.contains("一本だけ"),
		"子に帯を足すと上限を超える親を、2件目まで示す")
	_check(problem.contains("514トラック") and problem.contains("上限は512トラック") and not problem.contains("階層"),
		"展開後のトラック数の超過は、実際の本数と上限を示し、深さと区別する")
	big.tracks.append(trial.tracks.back())
	var notice := _notice(project, origin)
	_check(notice.contains("夜空") and notice.contains("夜明け") and notice.contains("514トラック")
		and not notice.contains("一本だけ"), "子の編集で親が超えたことを、親の名前と本数で案内する")


# 同じ表示名の2場面がそれぞれ別の理由で上限を超えても、検査の行で見分けられる。
func _same_name_rows() -> void:
	var leaf := _shot([])
	var chain := leaf
	var nodes: Array = [_node("l0", leaf)]
	for i: int in range(1, 6):
		chain = _shot([_ref("r", "parts", "l%d" % (i - 1))])
		nodes.append(_node("l%d" % i, chain))
	var bands: Array = []
	for i: int in 255:
		bands.append({"id": "b%d" % i, "kind": "background", "source": "set.png", "start": 0.0, "end": 1.0})
	nodes.append(_node("big", {"duration": 1.0, "tracks": bands}))
	var project := {"events": [
		{"id": "parts", "name": "部品", "nodes": nodes},
		{"id": "gate", "name": "門", "nodes": [_node("deep", _shot([_ref("r", "parts", "l4")]), "同じ名前"),
			_node("wide", _shot([_ref("x", "parts", "big"), _ref("y", "parts", "big")]), "同じ名前")]},
	]}
	var rows := Compositions.issues(project).filter(func(row: Dictionary) -> bool: return row.event == "gate")
	var deep: Array = rows.filter(func(row: Dictionary) -> bool: return row.node == "deep")
	var wide: Array = rows.filter(func(row: Dictionary) -> bool: return row.node == "wide")
	_check(deep.size() == 1 and wide.size() == 1 and deep[0].label != wide[0].label
		and String(deep[0].label).contains("deep") and String(wide[0].label).contains("wide"),
		"同じ表示名の親は、検査の行に場面IDを添えて見分けられる")
	_check(deep.size() == 1 and wide.size() == 1 and String(deep[0].problem).contains("階層")
		and not String(deep[0].problem).contains("トラック") and String(wide[0].problem).contains("513トラック"),
		"同じ表示名でも、深さの超過と本数の超過を別々の文で示す")


# すでに上限を超えた親を一度で直せなくても、超過を減らす差し替えはできる。
func _partial_repair() -> void:
	var bands: Array = []
	for i: int in 260:
		bands.append({"id": "b%d" % i, "kind": "background", "source": "set.png", "start": 0.0, "end": 1.0})
	var child := {"duration": 1.0, "tracks": [_ref("r", "parts", "large")]}
	var parent := {"duration": 1.0, "tracks": [_ref("a", "parts", "child"), _ref("b", "parts", "child")]}
	var project := {"events": [{"id": "parts", "name": "部品", "nodes": [
		_node("large", {"duration": 1.0, "tracks": bands}),
		_node("smaller", {"duration": 1.0, "tracks": bands.slice(0, 255)}),
		_node("child", child), _node("parent", parent)]}]}
	var origin := {"event": "parts", "node": "child"}
	var trial := child.duplicate(true)
	trial.tracks[0].shot_ref.node = "smaller"
	_check(Compositions.reference_replacement_problem(trial, project, origin, ["r"]).is_empty(),
		"524本から514本への段階的な修復を妨げない")
	child.tracks[0].shot_ref.node = "smaller"
	trial.tracks[0].shot_ref.node = "large"
	_check(Compositions.reference_replacement_problem(trial, project, origin, ["r"]).contains("524トラック"),
		"514本から524本へ超過が増える差し替えは知らせる")
	for i: int in range(2, 300):
		parent.tracks.append(_ref("x%d" % i, "parts", "child"))
	child.tracks[0].shot_ref.node = "large"
	trial.tracks[0].shot_ref.node = "smaller"
	_check(Compositions.reference_replacement_problem(trial, project, origin, ["r"]).is_empty(),
		"計測を打ち切った下限同士を比較して78600本から77100本への修復を拒否しない")


func _notice(project: Dictionary, origin: Dictionary) -> String:
	return Compositions.ancestor_limit_notice(project, origin)


func _shot(refs: Array) -> Dictionary:
	var tracks: Array = [{"id": "t", "kind": "background", "source": "set.png", "start": 0.0, "end": 1.0}]
	tracks.append_array(refs)
	return {"duration": 1.0, "tracks": tracks}


func _ref(id: String, event: String, node: String) -> Dictionary:
	return {"id": id, "kind": "composition", "start": 0.0, "end": 1.0, "shot_ref": {"event": event, "node": node}}


func _node(id: String, shot: Dictionary, title := "") -> Dictionary:
	return {"id": id, "title": title if not title.is_empty() else id, "kind": "shot", "shot": shot}


func _check(ok: bool, label: String) -> void:
	if ok:
		success += 1
	else:
		failed += 1
		print("NG: " + label)
