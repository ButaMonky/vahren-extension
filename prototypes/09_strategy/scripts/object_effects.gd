# 物に付ける粒の演出（子の物の effect：煙・火・湯気）。定義の children の粒の子の見た目を決めて、粒を作る。
#   {"effect": "smoke", "preset": "chimney_factory", "size": 1.5, "rise": 20, "spread": 12, "wind": [6, 0], "opacity": 0.7, "rate": 1.0}
#   preset：小さな煙突・工場の大きな煙突・湯気・たき火 の決まった値。書いた欄はプリセットより強い。
#   size：粒の大きさと出る範囲（倍）。rise：上る速さ（画素/秒）。spread：広がり（度）。wind：風（画素/秒²、横・縦）。
#   opacity：濃さ（0〜1）。rate：粒の数（倍）。
# 繰り返しは途切れない（ずっと出し続ける）。たくさん置いても一斉に揺れないよう、置き位置ごとに始まりをずらす。
# 止める（夜だけ・動いている間・壊れた）ときは出すのをやめるだけで、出た粒は消えるまで残る（ふっと消えない）。
extends RefCounted

const EFFECTS := ["smoke", "fire", "steam"]
const EFFECT_NAMES := {"smoke": "煙", "fire": "火と煙", "steam": "湯気"}
const PRESETS := {
	"chimney_small": {"name": "小さな煙突", "effect": "smoke", "size": 0.7, "rise": 12.0, "spread": 10.0, "wind": [4.0, 0.0], "opacity": 0.45, "rate": 0.7},
	"chimney_factory": {"name": "工場の大きな煙突", "effect": "smoke", "size": 2.2, "rise": 20.0, "spread": 14.0, "wind": [8.0, 0.0], "opacity": 0.75, "rate": 1.6},
	"steam": {"name": "湯気・蒸気", "effect": "steam", "size": 1.0, "rise": 18.0, "spread": 25.0, "wind": [0.0, 0.0], "opacity": 0.45, "rate": 1.0},
	"campfire": {"name": "たき火", "effect": "fire", "size": 0.8, "rise": 24.0, "spread": 15.0, "wind": [0.0, 0.0], "opacity": 0.85, "rate": 0.8},
}
# 何も書かない粒の子は、これまでの煙・火と同じ見た目
const DEFAULTS := {
	"smoke": {"size": 1.0, "rise": 13.0, "spread": 15.0, "wind": [0.0, 0.0], "opacity": 0.55, "rate": 1.0},
	"fire": {"size": 1.0, "rise": 25.0, "spread": 15.0, "wind": [0.0, 0.0], "opacity": 0.9, "rate": 1.0},
	"steam": {"size": 1.0, "rise": 18.0, "spread": 25.0, "wind": [0.0, 0.0], "opacity": 0.45, "rate": 1.0},
}
const RANGES := {"size": [0.2, 5.0], "rise": [0.0, 120.0], "spread": [0.0, 90.0], "opacity": [0.0, 1.0], "rate": [0.1, 4.0]}


# 粒の子の決まった値（effect と、欄ごとの値）。プリセット → 書いた欄 の順に重ねる
static func settings(spec: Dictionary) -> Dictionary:
	var preset: Dictionary = PRESETS.get(String(spec.get("preset", "")), {})
	var effect := String(spec.get("effect", preset.get("effect", "smoke")))
	if not effect in EFFECTS: effect = "smoke"
	var out: Dictionary = (DEFAULTS[effect] as Dictionary).duplicate(true)
	for k in ["size", "rise", "spread", "wind", "opacity", "rate"]:
		if preset.has(k): out[k] = preset[k]
		if spec.has(k): out[k] = spec[k]
	for k: String in RANGES:
		var v: Variant = out.get(k)
		out[k] = clampf(float(v), float(RANGES[k][0]), float(RANGES[k][1])) if (v is int or v is float) else float(DEFAULTS[effect][k])
	var w: Variant = out.get("wind")
	out["wind"] = Vector2(clampf(float(w[0]), -60.0, 60.0), clampf(float(w[1]), -60.0, 60.0)) if w is Array and (w as Array).size() >= 2 else Vector2.ZERO
	out["effect"] = effect
	return out


# 置き位置から決まる 0〜1 の始まりのずれ（同じ物を並べても一斉に揺れない。毎回同じ値）
static func phase_of(x: float, y: float) -> float:
	return fposmod(sin(x * 12.9898 + y * 78.233) * 43758.5453, 1.0)


# 粒を作って parent に入れる。at：粒の出る所（画面の座標）。返すのは作った粒（火と煙は二つ）
static func build(parent: Node, at: Vector2, s: Dictionary, phase := 0.0) -> Array:
	var dot := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	dot.fill(Color(1, 1, 1, 1))
	dot.set_pixel(0, 0, Color(0, 0, 0, 0))
	dot.set_pixel(3, 3, Color(0, 0, 0, 0))
	var tex := ImageTexture.create_from_image(dot)
	var size := float(s.size)
	var kinds: Array = ["fire", "smoke"] if s.effect == "fire" else [String(s.effect)]
	var out: Array = []
	for kind: String in kinds:
		var pt := GPUParticles2D.new()
		pt.texture = tex
		pt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var base_amount := 60 if kind == "fire" else (24 if kind == "steam" else 30)
		pt.amount = maxi(4, int(base_amount * sqrt(size) * float(s.rate)))
		pt.lifetime = 0.9 if kind == "fire" else (1.6 if kind == "steam" else 2.6)
		pt.preprocess = pt.lifetime * phase   # 途中から始める（並べた物が一斉に揺れない・最初から途切れない）
		pt.position = at + Vector2(0, -10 * sqrt(size))
		pt.z_index = 2
		pt.visibility_rect = Rect2(-200 * size, -400 * size, 400 * size, 500 * size)
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(10.0 * size, 5.0 * size, 0)
		m.direction = Vector3(0, -1, 0)
		m.spread = float(s.spread)
		var rise: float = float(s.rise) if kind != "fire" else float(s.rise)
		var wind: Vector2 = s.wind
		m.gravity = Vector3(wind.x, (-30.0 if kind == "fire" else -12.0) * rise / (25.0 if kind == "fire" else 13.0) + wind.y, 0)
		m.initial_velocity_min = rise * 0.6
		m.initial_velocity_max = rise * 1.4
		m.scale_min = 0.8 * size
		m.scale_max = (2.0 if kind == "fire" else 3.5) * size
		var a := float(s.opacity)
		var g := Gradient.new()
		match kind:
			"fire":
				g.set_color(0, Color(1.0, 0.95, 0.5, a))
				g.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
				g.add_point(0.4, Color(1.0, 0.5, 0.1, a))
			"steam":
				g.set_color(0, Color(0.95, 0.97, 1.0, 0.0))
				g.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
				g.add_point(0.15, Color(0.95, 0.97, 1.0, a))
				g.add_point(0.6, Color(0.95, 0.97, 1.0, a * 0.4))
			_:
				g.set_color(0, Color(0.3, 0.28, 0.26, 0.0))
				g.set_color(1, Color(0.4, 0.4, 0.4, 0.0))
				g.add_point(0.1 if float(s.size) >= 1.5 else 0.2, Color(0.25, 0.23, 0.22, a))   # 大きな煙は出口のすぐ上から濃く
		var gt := GradientTexture1D.new()
		gt.gradient = g
		m.color_ramp = gt
		pt.process_material = m
		pt.emitting = true
		parent.add_child(pt)
		out.append(pt)
	return out
