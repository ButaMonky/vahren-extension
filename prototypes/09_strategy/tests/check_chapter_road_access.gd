# 章の道路操作を保存、移動、出撃、既存の開通待ちルートと照合する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Strategy := preload("res://scripts/strategy/strategy_data.gd")
const Flow := preload("res://scripts/strategy/scenario_event.gd")
const WORK := "res://data/strategy/bridge_repair.json"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var core = Strategy.make_core(doc)
	core.new_game(937)
	_check(core.can_attack(["mio"], "tower").is_empty() and core.can_move(["mio"], "depot").is_empty(),
		"開始時には作品が作った橋と倉への道を通れる")
	_check(not _effect(core, 'set_road_open("port", "tower", false)\nset_road_open("tower", "depot", false)')
		and core.can_attack(["mio"], "tower").is_empty(), "実在しない道路が一緒なら閉鎖を全件取り消す")
	_check(_effect(core, 'set_road_open("tower", "port", false)\nset_road_open("port", "depot", false)')
		and not core.can_attack(["mio"], "tower").is_empty()
		and not core.can_attack(["toki"], "port").is_empty()
		and not core.can_move(["mio"], "depot").is_empty()
		and core.can_attack(["mio"], "pass").is_empty(),
		"逆順で指定しても両方向の出撃と移動を止め、迂回路を残す")
	var route_doc := doc.duplicate(true)
	route_doc.roads.push_front(["tower", "depot"])
	var retreat_core = Strategy.make_core(route_doc)
	retreat_core.new_game(937)
	var fleeing := {"faction": "ferrymen", "base": "tower"}
	var closed: bool = _effect(retreat_core, 'set_road_open("port", "tower", false)')
	retreat_core._retreat(fleeing, "tower")
	_check(closed and fleeing.base == "port" and retreat_core.is_road_active("tower", "depot"),
		"退却専用路は通常道の封鎖後も、別の通常道より優先する")
	var restored = Strategy.make_core(doc)
	_check(restored.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and not restored.can_attack(["mio"], "tower").is_empty(), "保存して開き直しても封鎖が残る")
	var invalid_save: Dictionary = core.to_dict()
	invalid_save.blocked_roads.append(["tower", "depot"])
	_check(not restored.from_dict(invalid_save).is_empty() and not restored.is_road_active("port", "tower"),
		"未登録の封鎖記録は現在の状態に触れずに拒否する")
	_check(_effect(restored, 'set_road_open("port", "tower", false)\nset_road_open("tower", "port", true)\nset_road_open("port", "depot", true)')
		and restored.can_attack(["mio"], "tower").is_empty() and restored.can_move(["mio"], "depot").is_empty()
		and not restored.to_dict().has("blocked_roads"), "同じ場面の後の指定を使い、初期状態に戻れば保存差分を外す")
	var existing := doc.duplicate(true)
	existing.closed_roads = [["port", "depot"]]
	var authored = Strategy.make_core(existing)
	authored.new_game(937)
	_check(not authored.can_move(["mio"], "depot").is_empty()
		and _effect(authored, 'open_road("depot", "port")')
		and authored.can_move(["mio"], "depot").is_empty(),
		"既存の開通待ちを従来どおり開ける")
	_check(_effect(authored, 'set_road_open("port", "depot", false)')
		and not authored.can_move(["mio"], "depot").is_empty()
		and not authored.to_dict().has("opened_roads"), "開通待ちだった道を再封鎖し、初期状態に戻す")
	_check(_effect(authored, 'set_road_open("port", "depot", false)\nopen_road("depot", "port")')
		and authored.can_move(["mio"], "depot").is_empty(), "古い開通関数を混ぜても記述された順で反映する")
	print("章の道路開閉 成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed else 0)


func _effect(core, source: String) -> bool:
	var flow := Flow.new()
	flow.apply_world_changes = core.apply_world_changes
	return flow.start({"id": "test", "name": "橋", "start": "change", "nodes": [
		{"id": "change", "kind": "lua_effect", "lua": source, "next": "end"},
		{"id": "end", "kind": "end", "text": "完了"},
	]})


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
