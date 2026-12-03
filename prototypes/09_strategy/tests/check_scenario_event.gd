extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	var code: Script = load("res://scripts/strategy/scenario_event.gd")
	if code == null:
		print("NG: strategy event unavailable")
		quit(1)
		return
	var event := {"start": "scene", "nodes": [
		{"id": "scene", "kind": "shot", "shot": {"duration": 2.0, "tracks": []}, "next": "speak"},
		{"id": "speak", "kind": "dialogue", "speaker": "Emi", "text": "Make for the bridge.", "next": "question"},
		{"id": "question", "kind": "choice", "text": "Advance?", "options": [
			{"label": "Yes", "value": "go", "next": "permission"}, {"label": "No", "value": "stay", "next": "ending"}]},
		{"id": "permission", "kind": "branch", "lua": "return faction_id() == 'blue' and choice_value() == 'go'",
			"yes": "attack", "no": "ending"},
		{"id": "attack", "kind": "battle", "base": "b04", "win": "ending", "lose": "retreat"},
		{"id": "ending", "kind": "end", "text": "完"},
		{"id": "retreat", "kind": "end", "text": "退却"},
	]}
	_check(code.validate(event).is_empty(), "event binds its nodes")
	var play = code.new()
	_check(play.start(event, {"faction": "blue"}), "starts an authored event")
	_check(play.current().id == "scene", "starts the timed scene")
	_check(not play.choose(0) and play.next(), "shot can finish but cannot choose")
	_check(play.current().id == "speak", "dialogue waits for click")
	_check(play.next() and not play.next() and play.current().id == "question", "choice waits for a specific option")
	_check(play.choose(0) and play.current().id == "attack", "Lua branch sees the choice and faction")
	_check(play.resolve_battle(false) and play.current().id == "retreat", "loss goes to the author's retreat ending")
	_check(play.start(event, {"faction": "red"}) and play.next() and play.next()
		and play.choose(0) and play.current().id == "ending", "other faction can take a different branch")
	var unsafe: Dictionary = event.duplicate(true)
	unsafe.nodes[3].lua = "return os.time() > 0"
	_check(play.start(unsafe, {"faction": "blue"}) and play.next() and play.next()
		and not play.choose(0) and not play.problem.is_empty(), "condition cannot reach os")
	print("戦略イベント　成功 %d、失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
