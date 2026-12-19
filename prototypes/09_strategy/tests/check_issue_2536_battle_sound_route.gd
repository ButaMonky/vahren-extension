extends SceneTree
const Sim = preload("res://scripts/battle_sim.gd")
const AudioScript = preload("res://scripts/audio/audio.gd")
class Recorder extends AudioScript:
	var sent: Array[String] = []
	func se(id: String, opts := {}) -> int:
		sent.append(id)
		return 20
func _initialize() -> void:
	var sim := Sim.new()
	var a := Recorder.new()
	a.sounds = {"hit_s15a": {}, "hit_s15b": {}}
	a._rng.seed = 312
	var id: int = sim._classic_sound_number("hit_s15a, hit_s15b")
	var event := PackedFloat32Array([sim.EV_CLASSIC_SOUND, 4, 0, 0, id])
	sim._queue_classic_sounds(event)
	var ev: Dictionary = sim.view_events[0]
	var route: String = FileAccess.get_file_as_string("res://scripts/main.gd").replace("\r\n", "\n")
	var passed: bool = ev.type == "sound" and ev.unit == 4 and route.contains('\"sound\":\n\t\t\t\tAudio.se_classic(String(ev[\"name\"]))')
	passed = a.se_classic(String(ev.name)) == 20 and a.sent.size() == 1 and a.sounds.has(a.sent[0]) and passed
	print("battle-event-to-audio-entry ",passed," names=",a.sent)
	a.free()
	quit(0 if passed else 1)
