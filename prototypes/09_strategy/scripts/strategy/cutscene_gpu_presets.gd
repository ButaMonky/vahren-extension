# 作者が向き・色・発生数を変えられる、GPU粒子の見本。
extends RefCounted

const LABELS := {"": "見本を選ぶ", "sparks": "火花", "mist": "霧", "text": "文字の崩れ"}
const PRESETS := {
	"sparks": {"behavior": "explode", "start": 0.25, "count": 130, "life": 0.85, "life_random": 45,
		"direction": "sphere", "velocity": 370, "velocity_random": 47, "air_resistance": 0.6,
		"gravity": 180, "size": 4, "size_random": 50, "shape": "glow", "blend": 80,
		"color_mode": "over_life", "gradient": [[0, "#fff1b5"], [0.35, "#ffad48"], [1, "#a52d30"]],
		"size_over_life": [[0, 1.1], [0.45, 0.9], [1, 0.2]], "opacity_over_life": [[0, 1], [0.55, 0.85], [1, 0]]},
	"mist": {"behavior": "continuous", "rate": 100, "duration": 3, "life": 2.5, "life_random": 35,
		"emitter": {"kind": "box", "width": 540, "height": 80}, "direction": "directional", "angle": 95,
		"spread": 45, "velocity": 30, "drift_y": -12, "size": 78, "size_random": 45, "shape": "sphere",
		"feather": 84, "opacity": 15, "color_mode": "over_life",
		"gradient": [[0, "#d5edf6"], [0.6, "#a6c5d8"], [1, "#728792"]],
		"size_over_life": [[0, 0.55], [1, 1.55]], "opacity_over_life": [[0, 0], [0.4, 0.9], [1, 0]],
		"rate_keys": [[0, 35], [1, 110], [3, 20]], "turbulence": {"position": 20, "scale": 0.9}},
	"text": {"behavior": "explode", "emitter": {"kind": "text", "step": 2,
			"text": {"value": "STAR GATE", "size": 104, "style": "regular", "color": "#fff6da"},
			"wipe": {"angle": 90, "start": 0.2, "duration": 1.1, "feather": 0.06}},
		"direction": "directional", "angle": 285, "spread": 80, "velocity": 130, "velocity_random": 50,
		"gravity": 90, "life": 1.35, "shape": "circle", "size": 3.2, "color_mode": "source_over_life",
		"gradient": [[0, "#ffffff"], [0.5, "#e6c4ff"], [1, "#8763bc"]],
		"size_over_life": [[0, 1], [1, 0.3]], "opacity_over_life": [[0, 1], [0.55, 0.65], [1, 0]]},
}

# 台本ごとに独立して、見本から色や曲線を変えられるようにする。
static func make(id: String) -> Dictionary:
	return PRESETS.get(id, {}).duplicate(true)
