// 演出の GPU の粒。粒ごとに「生まれた場所・時刻・寿命・初速・色」だけを持ち、今の位置は描くたびに計算する。
// 時刻を戻しても同じ形になる（それまでの動きを覚えていない）。何万粒でも軽い。
// 1粒は 1×1 の四角（±0.5）。複数描画の位置（生まれた場所）は、この処理の前に VERTEX に足されている。
shader_type canvas_item;
render_mode blend_mix;

uniform float time = 0.0;
uniform vec2 gravity = vec2(0.0, 0.0);   // 重力と風を合わせた加速（px/秒²）
uniform float drag = 0.0;                // 空気抵抗（毎秒）
uniform float size_start = 4.0;
uniform float size_end = 4.0;
uniform float size_variation = 0.0;      // 大きさのばらつき（0〜1）
uniform float stretch = 0.0;             // 速さに合わせて、進む向きへ伸ばす
uniform float spin = 0.0;                // 回転の速さ（度/秒、粒ごとに向きがばらつく）
uniform float turbulence = 0.0;          // うねり（px）
uniform float turbulence_scale = 0.01;   // うねりの細かさ（1/px）
uniform float turbulence_speed = 1.0;    // うねりの変わる速さ
uniform float fade_in = 0.05;            // 寿命の割合で、だんだん現れる長さ
uniform float fade_out = 0.4;            // 寿命の割合で、消えていく長さ
uniform bool use_color_end = false;
uniform vec4 color_end : source_color = vec4(1.0);
uniform int shape = 0;                   // 0 四角（ドット）・1 丸・2 ぼんやりした丸
uniform int seed = 0;

varying float v_alpha;
varying vec4 v_color;

float hash(uint n) {
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / float(0x7fffffff);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 2.0 - 1.0;
}

void vertex() {
	vec2 corner = UV - 0.5;
	vec2 origin = VERTEX - corner;
	float birth = INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	vec2 v0 = INSTANCE_CUSTOM.zw;
	float age = time - birth;
	uint id = uint(INSTANCE_ID) * 3u + uint(seed) * 7919u;
	if (age < 0.0 || age > life) {
		VERTEX = vec2(-100000.0);
		v_alpha = 0.0;
		v_color = vec4(0.0);
	} else {
		float k = life > 0.0 ? age / life : 0.0;
		vec2 moved = drag > 0.0 ? v0 * (1.0 - exp(-drag * age)) / drag : v0 * age;
		moved += 0.5 * gravity * age * age;
		vec2 vel = v0 * exp(-drag * age) + gravity * age;
		if (turbulence > 0.0) {
			vec2 q = origin * turbulence_scale + vec2(hash(id) * 50.0, 0.0);
			float tt = age * turbulence_speed;
			moved += turbulence * k * vec2(noise2(q + vec2(tt, 0.0)), noise2(q + vec2(31.7, tt)));
		}
		float size = mix(size_start, size_end, k) * (1.0 + size_variation * (hash(id + 1u) * 2.0 - 1.0));
		vec2 local = corner * size;
		float speed = length(vel);
		if (stretch > 0.0 && speed > 0.001) {
			vec2 dir = vel / speed;
			vec2 side = vec2(-dir.y, dir.x);
			local = dir * (corner.x * size * (1.0 + stretch * speed / 100.0)) + side * (corner.y * size);
		} else if (spin != 0.0) {
			float a = radians(spin * age * (hash(id + 2u) * 2.0 - 1.0)) + hash(id + 2u) * 6.2831853;
			local = vec2(cos(a) * local.x - sin(a) * local.y, sin(a) * local.x + cos(a) * local.y);
		}
		VERTEX = origin + moved + local;
		float fin = fade_in > 0.0 ? clamp(k / fade_in, 0.0, 1.0) : 1.0;
		float fout = fade_out > 0.0 ? clamp((1.0 - k) / fade_out, 0.0, 1.0) : 1.0;
		v_alpha = fin * fout;
		v_color = use_color_end ? mix(COLOR, color_end, k) : COLOR;
	}
}

void fragment() {
	vec2 p = UV - 0.5;
	float a = 1.0;
	if (shape == 1) {
		a = step(length(p), 0.5);
	} else if (shape == 2) {
		a = clamp(1.0 - length(p) * 2.0, 0.0, 1.0);
		a *= a;
	}
	COLOR = vec4(v_color.rgb, v_color.a * a * v_alpha);
}
