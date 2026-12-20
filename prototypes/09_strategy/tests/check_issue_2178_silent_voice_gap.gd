extends SceneTree
const Talk := preload("res://scripts/battle_talk.gd")

class Speaker extends RefCounted:
	var types: Array = [{"talk":{"push":[["最初@first"]]}}]
	var utype := [0]

func go(flag: Variant) -> Array:
	var actor := Speaker.new()
	var state := Talk.new()
	state.setup(actor.types, {"talk_mood":{"original_silent_no_gap":flag,"gap_min":3,"gap_max":4}}, 7)
	var first := state._pick(actor,0,"push")
	actor.types[0].talk.push = [["文字だけ"]]
	var silent := state._pick(actor,0,"push")
	var gap: int = state._heard[0].get(Talk.GAP,0)
	actor.types[0].talk.push = [["次の声@later"]]
	var next := state._pick(actor,0,"push")
	return [Talk.voice_of(first),silent,gap,Talk.voice_of(next)]

func _initialize() -> void:
	var stock := go(false)
	var legacy := go("true")
	var optin := go(true)
	var pass_test: bool = stock == ["first","文字だけ",2,""] and legacy==stock and optin==["first","文字だけ",0,"later"]
	print("A1 silent source ",stock," ",legacy," ",optin)
	quit(0 if pass_test else 1)
