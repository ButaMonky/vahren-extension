extends SceneTree
const Classic := preload("res://scripts/classic_skill.gd")
func _initialize() -> void:
	var hit := {"func":"missile", "str":{"type":"fix","pct":100}}
	var good := 0
	for marker in [null,false,true,"on",1]:
		var part := hit.duplicate(true)
		if marker != null: part.vt_fixed_power = marker
		var graph := {"kind":"classic","name":"test","entry":"p","parts":{"p":part}}
		var parts: Array = Classic.resolve(graph, "flagged", {"flagged":graph}).parts
		var fields := Classic.native_part(parts[0],{})
		var wanted := is_same(marker,true)
		good += int(fields.has("vt_fixed_power") == wanted and int(fields.get("str_type",-1)) == 5 and fields.get("str_pct") == 100)
	print("FIXED_OPT_IN_GDS ",good,"/5")
	quit(0 if good == 5 else 1)
