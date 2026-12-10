extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var doc: Dictionary = Loader.load_json("res://data/strategy/bridge_repair.json")
	doc.retreat_routes = [["tower", "pass"]]
	for site: Dictionary in doc.bases:
		if site.id == "depot":
			site.owner = "coast"
	var core = _core(doc)
	_check(_destination(core) == "pass" and not core.to_dict().has("retreat_routes"), "従来の専用路を保存差分なしで使用")
	var flow := _effect(core, 'set_retreat_route("tower", "pass", false)\nset_retreat_route("tower", "depot", true)',
		'return retreat_route_exists("tower", "depot") and not retreat_route_exists("depot", "tower") and not retreat_route_exists("tower", "pass")')
	_check(flow.problem.is_empty() and flow.current_id == "changed", "連続した章Luaの直後に方向付きの変更を読める")
	_check(_destination(core) == "depot" and not core.is_road_active("tower", "depot"), "新設した専用路を使い、通常移動の道は増やさない")
	_check(doc.retreat_routes == [["tower", "pass"]], "作品の初期設定を変更しない")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(core.to_dict()))
	var reopened = _core(doc)
	_check(reopened.from_dict(saved).is_empty() and _destination(reopened) == "depot", "再読込後も新しい退却先を使う")
	_check(not _effect(reopened, 'set_retreat_route("tower", "depot", false)\nset_retreat_route("tower", "missing", true)').problem.is_empty()
		and _destination(reopened) == "depot", "不明な拠点があればまとめて取り消す")
	var malformed := saved.duplicate(true)
	malformed.retreat_routes = [["tower", "tower"]]
	_check(not reopened.from_dict(malformed).is_empty() and _destination(reopened) == "depot", "自己参照の保存を拒否し、現在の状態を維持")
	malformed.retreat_routes = [["tower", "pass"], ["tower", "pass"]]
	_check(not reopened.from_dict(malformed).is_empty() and _destination(reopened) == "depot", "同じ方向の重複した保存を拒否")
	_check(_effect(reopened, 'set_retreat_route("tower", "pass", true)\nset_retreat_route("tower", "depot", false)').problem.is_empty()
		and not reopened.to_dict().has("retreat_routes") and _destination(reopened) == "pass", "初期状態へ戻すと差分が消える")
	_check(_effect(reopened, 'set_retreat_route("tower", "pass", false)').problem.is_empty()
		and reopened.to_dict().get("retreat_routes") == [], "専用路を全部消した状態を保存に残す")
	_check(reopened.from_dict(_core(doc).to_dict()).is_empty() and _destination(reopened) == "pass", "旧セーブの専用路は作品の登録順")
	_check(_effect(reopened, 'set_retreat_route("tower", "depot", true)\nset_retreat_route("tower", "pass", false)\nset_retreat_route("tower", "pass", true)\nset_retreat_route("tower", "depot", true)').problem.is_empty()
		and _destination(reopened) == "depot" and reopened.to_dict().get("retreat_routes") == [["tower", "depot"], ["tower", "pass"]],
		"新設は末尾に入り、既存の専用路をもう一度指定しても順番を変えない")
	reopened.bases.depot.chapter_hidden = true
	_check(_destination(reopened) == "pass", "専用路があっても非公開の拠点には退却しない")
	reopened.bases.depot.erase("chapter_hidden")
	reopened.bases.depot.owner = "ferrymen"
	_check(_destination(reopened) == "pass", "専用路があっても敵の拠点には退却しない")
	_check(not _effect(reopened, 'set_retreat_route("tower", "pass", 1)').problem.is_empty(), "開閉には真偽値を求める")
	var isolated_doc := doc.duplicate(true)
	isolated_doc.roads.append(["tower", "pass"])
	var isolated = _core(isolated_doc)
	_check(_effect(isolated, 'set_retreat_route("tower", "pass", false)').problem.is_empty()
		and _destination(isolated) == "pass", "専用路がなくても直接つながった自領へ通常道で退却できる")
	_check(_effect(isolated, 'set_road_open("tower", "pass", false)\nset_retreat_route("depot", "tower", true)').problem.is_empty(),
		"通常道を塞いで逆方向だけの専用路を残す")
	var surrounded := {"faction": "coast", "base": "tower", "level": 1, "troops": 3}
	isolated.bases.tower.owner = "ferrymen"
	isolated._retreat(surrounded, "tower")
	_check(surrounded.base == "tower" and surrounded.faction.is_empty() and surrounded.troops == 3,
		"別の自領があっても接続がなければ退却できず、その場に残る")
	print("章の退却専用路 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _core(doc: Dictionary):
	var core = Strategy.make_core(doc)
	core.new_game(937)
	return core


func _destination(core) -> String:
	var member := {"faction": "coast", "base": "tower"}
	core._retreat(member, "tower")
	return member.base


func _effect(core, source: String, condition := "return true") -> Flow:
	var flow := Flow.new()
	flow.world_state = func():
		var routes: Dictionary = core.retreat_route_status()
		return {"retreat_route_status": routes}
	flow.apply_world_changes = core.apply_world_changes
	flow.start({"id": "retreat", "name": "峠の退却", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "check"},
		{"id": "check", "kind": "branch", "lua": condition, "yes": "changed", "no": "ordinary"},
		{"id": "changed", "kind": "end", "text": "退却路を変更した"},
		{"id": "ordinary", "kind": "end", "text": "退却路は元のまま"},
	]})
	return flow


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
