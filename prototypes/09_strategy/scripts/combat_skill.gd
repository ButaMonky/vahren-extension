# 戦略シナリオで使う、制作した戦闘の技。
extends RefCounted


static func spear(name: String) -> Dictionary:
	return {"name": name, "kind": "fixed_strike", "reach": 3.0, "radius": 0.45,
		"duration": 0.8, "hit_start": 0.25, "hit_end": 0.40}


static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.get("kind") != "fixed_strike":
		return false
	if not value.get("name") is String or value.name.strip_edges().is_empty():
		return false
	for field: String in ["reach", "radius", "duration", "hit_start", "hit_end"]:
		var number: Variant = value.get(field)
		if not (number is int or number is float) or not is_finite(float(number)):
			return false
	return value.reach > 0.0 and value.reach <= 20.0 and value.radius > 0.0 and value.radius <= 8.0 \
		and value.duration <= 10.0 and value.hit_start >= 0.0 \
		and value.hit_start < value.hit_end and value.hit_end <= value.duration


static func apply(unit: Dictionary, skill: Dictionary) -> Dictionary:
	var copy := unit.duplicate()
	copy["ranged"] = false
	copy["range"] = float(skill.reach)
	copy["fixed_strike"] = {"duration": skill.duration, "hit_start": skill.hit_start,
		"hit_end": skill.hit_end, "radius": skill.radius}
	return copy
