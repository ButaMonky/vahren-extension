// 演出の GPU の粒。粒ごとに「生まれた場所・時刻・寿命・初速・色」だけを持ち、今の位置は描くたびに計算する。
// 時刻を戻しても同じ形になる（それまでの動きを覚えていない）。何万粒でも軽い。
// 項目は AE の Trapcode Particular にそろえている（claude/ae-particles-research.md）。
// 1粒は 1×1 の四角（±0.5）。生まれた場所は表 data（粒の番号で読む）から取る。
// 重ね方は「掛け合わせ済みの濃さ」（premul）で描く。色×濃さを出し、濃さを 0 にすると加算になるので、
// ふつう（Normal）と加算（Add）を粒ごと・寿命ごとに混ぜられる。
shader_type canvas_item;
render_mode blend_premul_alpha;

const int CURVE_SIZE = 0;
const int CURVE_OPACITY = 1;
const int CURVE_SPEED = 2;
const int CURVE_COLOR = 3;
const int CURVE_RANDOM_COLOR = 4;
const int CURVE_ADD = 5;
const int CURVE_SPIN = 6;
const float CURVE_ROWS = 8.0;

uniform float time = 0.0;
uniform sampler2D data : filter_nearest, repeat_disable; // 粒ごとの生まれた場所（R,G）、大きさの倍率（B）、乱れの倍率（A）
uniform int data_width = 1024;
// 寿命の曲線（1 行に1つ、横が寿命の 0〜1）。R に値（色は RGBA）。
uniform sampler2D curves : filter_linear, repeat_disable;
uniform bool use_speed_curve = false;

// 環境の力
uniform vec2 gravity = vec2(0.0);       // 重力と風（力）を合わせた加速（px/秒²）
uniform float drag = 0.0;               // 空気抵抗（毎秒）
uniform vec2 drift = vec2(0.0);         // 物理を考えずに位置だけ流す（px/秒）
// 空気の乱れ（フラクタルノイズで位置と回転を揺らす）
uniform float turb_position = 0.0;      // 位置への効き（px）
uniform float turb_spin = 0.0;          // 回転への効き（度）
uniform float turb_scale = 0.01;        // 細かさ（1/px）
uniform int turb_complexity = 3;        // 重ねる枚数
uniform float turb_octave_mult = 0.5;   // 1 枚ごとの効きの比
uniform float turb_octave_scale = 2.0;  // 1 枚ごとの細かさの比
uniform float turb_evolution = 1.0;     // 変わる速さ
uniform float turb_evolution_offset = 0.0;
uniform vec2 turb_offset = vec2(0.0);
uniform vec2 turb_wind = vec2(0.0);     // 乱れの場が風と一緒に流れる速さ（px/秒）
// ずらしの乱れ（Turbulence Field）：大きさ・濃さにも効く
uniform float field_amount = 0.0;
uniform float field_scale = 0.01;
uniform float field_evolution = 1.0;
uniform float field_size = 0.0;
uniform float field_opacity = 0.0;
// 球の場（2つまで）：x,y＝中心、z＝半径、w＝強さ（正で押す、負で吸う）
uniform vec4 sphere1 = vec4(0.0);
uniform vec4 sphere2 = vec4(0.0);
uniform float sphere_feather = 0.5;
// 床（局所の y）。mode 0 なし・1 跳ねる・2 すべる・3 くっつく・4 消える
uniform int floor_mode = 0;
uniform float floor_y = 0.0;
uniform float bounce = 0.5;
uniform float bounce_random = 0.0;
uniform float friction = 0.1;

// 見た目
uniform float size = 4.0;
uniform float size_random = 0.0;        // 0〜1
uniform float aspect = 1.0;
uniform float band_opacity = 1.0;
uniform float opacity = 1.0;
uniform float opacity_random = 0.0;
uniform float rotation = 0.0;           // 度
uniform float rotation_random = 0.0;    // 度（ばらつきの幅）
uniform float spin = 0.0;               // 度/秒
uniform float spin_random = 0.0;        // 0〜1
uniform float stretch = 0.0;            // 速さに合わせて進む向きへ伸ばす（動きのぶれ）
uniform int color_mode = 0;             // 0 生まれた時の色・1 寿命でグラデーション・2 グラデーションからくじ引き・3 元の色×寿命のグラデーション
uniform float color_random = 0.0;       // 0〜1
uniform float add_amount = 0.0;         // 加算の割合（0 ふつう、1 加算）
uniform bool add_over_life = false;     // 加算の割合を寿命の曲線で変える
uniform int shape = 0;                  // 0 四角・1 丸・2 ぼけた丸・3 光る丸・4 星・5 絵
uniform float feather = 0.5;            // ふちのぼけ
uniform float glow_size = 2.0;          // 光る丸の光の広がり（粒の大きさに対して）
uniform float glow_opacity = 0.5;
uniform sampler2D sprite : filter_linear, repeat_disable;
uniform int seed = 0;

varying vec4 v_color;
varying float v_add;

float hash(uint n) {
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / float(0x7fffffff);
}

float curve(int row, float k) {
	return texture(curves, vec2(clamp(k, 0.0, 1.0) * (63.0 / 64.0) + 0.5 / 64.0, (float(row) + 0.5) / CURVE_ROWS)).r;
}

vec4 curve_color(int row, float k) {
	return texture(curves, vec2(clamp(k, 0.0, 1.0) * (63.0 / 64.0) + 0.5 / 64.0, (float(row) + 0.5) / CURVE_ROWS));
}

// 3 次元のなめらかな雑音（2 次元の場所＋時間）。-1〜1。
// 升目の値は整数の計算で決める（sin を使う方法は GPU と CPU で結果がずれるため。子の粒は CPU で親の位置を求める）。
float hash3(vec3 p) {
	uvec3 q = uvec3(ivec3(p));
	uint h = q.x * 73856093u ^ q.y * 19349663u ^ q.z * 83492791u;
	h = (h ^ (h >> 16u)) * 0x45d9f3bu;
	h = (h ^ (h >> 16u)) * 0x45d9f3bu;
	h = h ^ (h >> 16u);
	return float(h & 0xffffffu) / 16777216.0;
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i);
	float n100 = hash3(i + vec3(1, 0, 0));
	float n010 = hash3(i + vec3(0, 1, 0));
	float n110 = hash3(i + vec3(1, 1, 0));
	float n001 = hash3(i + vec3(0, 0, 1));
	float n101 = hash3(i + vec3(1, 0, 1));
	float n011 = hash3(i + vec3(0, 1, 1));
	float n111 = hash3(i + vec3(1, 1, 1));
	float x00 = mix(n000, n100, u.x);
	float x10 = mix(n010, n110, u.x);
	float x01 = mix(n001, n101, u.x);
	float x11 = mix(n011, n111, u.x);
	return mix(mix(x00, x10, u.y), mix(x01, x11, u.y), u.z) * 2.0 - 1.0;
}

// フラクタル（雑音を何枚も重ねた物）。
float fractal(vec3 p, int octaves, float mult, float scale_step) {
	float sum = 0.0;
	float amp = 1.0;
	float norm = 0.0;
	for (int i = 0; i < 8; i++) {
		if (i >= octaves) {
			break;
		}
		sum += noise3(p) * amp;
		norm += amp;
		amp *= mult;
		p = vec3(p.xy * scale_step, p.z * 1.3) + vec3(17.3, 9.1, 0.0);
	}
	return norm > 0.0 ? sum / norm : 0.0;
}

// 速さの曲線と空気抵抗を合わせた「進んだ距離の割合」（初速 1 で進む秒数）。16 刻みで足す。
float travelled(float age, float life) {
	if (!use_speed_curve) {
		return drag > 0.0 ? (1.0 - exp(-drag * age)) / drag : age;
	}
	float sum = 0.0;
	float dt = age / 16.0;
	for (int i = 0; i < 16; i++) {
		float t = (float(i) + 0.5) * dt;
		sum += curve(CURVE_SPEED, t / life) * exp(-drag * t) * dt;
	}
	return sum;
}

// 床で跳ねる（重力が下向きで、空気抵抗が無い時は式で解ける）。返すのは [位置, 速さ, 消えたか]。
vec4 floor_motion(vec2 p0, vec2 v0, float age, uint id, out bool dead) {
	dead = false;
	vec2 g = gravity;
	vec2 p = p0;
	vec2 v = v0;
	float t = age;
	for (int i = 0; i < 12; i++) {
		// 床に着くまでの時間：p.y + v.y τ + ½ g.y τ² = floor_y
		float a = 0.5 * g.y;
		float b = v.y;
		float c = p.y - floor_y;
		float hit = -1.0;
		if (abs(a) > 1e-5) {
			float d = b * b - 4.0 * a * c;
			if (d >= 0.0) {
				float s = sqrt(d);
				float r1 = (-b - s) / (2.0 * a);
				float r2 = (-b + s) / (2.0 * a);
				float lo = min(r1, r2);
				float hi = max(r1, r2);
				hit = lo > 1e-4 ? lo : (hi > 1e-4 ? hi : -1.0);
			}
		} else if (abs(b) > 1e-5) {
			hit = -c / b;
		}
		if (hit < 0.0 || hit >= t || c > 0.0) {
			return vec4(p + v * t + 0.5 * g * t * t, v + g * t);
		}
		p += v * hit + 0.5 * g * hit * hit;
		v += g * hit;
		t -= hit;
		p.y = floor_y;
		if (floor_mode == 4) {
			dead = true;
			return vec4(p, 0.0, 0.0);
		}
		if (floor_mode == 3) {
			return vec4(p, 0.0, 0.0);
		}
		float e = floor_mode == 2 ? 0.0 : bounce * (1.0 + bounce_random * (hash(id + uint(i) * 97u) * 2.0 - 1.0));
		v = vec2(v.x * (1.0 - friction), -v.y * e);
		if (abs(v.y) < 5.0) {
			// 跳ねる力が小さくなったら、床をすべる（摩擦でだんだん止まる）。
			float k = friction > 0.0 ? friction * 10.0 : 0.0;
			float travel = k > 0.0 ? (1.0 - exp(-k * t)) / k : t;
			return vec4(p.x + v.x * travel, floor_y, v.x * exp(-k * t), 0.0);
		}
	}
	return vec4(p, v);
}

vec2 sphere_push(vec2 p, vec4 s) {
	if (s.z <= 0.0 || s.w == 0.0) {
		return vec2(0.0);
	}
	vec2 d = p - s.xy;
	float dist = length(d);
	if (dist < 1e-3) {
		d = vec2(0.0, -1.0);
		dist = 1.0;
	}
	float inner = s.z * (1.0 - sphere_feather);
	float w = inner < s.z ? 1.0 - smoothstep(inner, s.z, dist) : (dist < s.z ? 1.0 : 0.0);
	return d / dist * s.w * w;
}

void vertex() {
	vec2 corner = VERTEX;
	vec4 own = texelFetch(data, ivec2(INSTANCE_ID % data_width, INSTANCE_ID / data_width), 0);
	vec2 origin = own.xy;
	float birth = INSTANCE_CUSTOM.x;
	float life = max(INSTANCE_CUSTOM.y, 0.001);
	vec2 v0 = INSTANCE_CUSTOM.zw;
	float age = time - birth;
	uint id = uint(INSTANCE_ID) * 7u + uint(seed) * 7919u;
	bool dead = age < 0.0 || age > life;
	vec2 pos = origin;
	vec2 vel = v0;
	if (!dead) {
		if (floor_mode > 0) {
			vec4 m = floor_motion(origin, v0, age, id, dead);
			pos = m.xy;
			vel = m.zw;
		} else {
			pos = origin + v0 * travelled(age, life) + 0.5 * gravity * age * age;
			vel = v0 * exp(-drag * age) + gravity * age;
		}
		pos += drift * age;
	}
	if (dead) {
		VERTEX = vec2(-100000.0);
		v_color = vec4(0.0);
		v_add = 0.0;
	} else {
		float k = age / life;
		float size_k = 1.0;
		float opacity_k = 1.0;
		float spin_extra = 0.0;
		if (turb_position > 0.0 || turb_spin > 0.0) {
			vec3 q = vec3((origin - turb_wind * age + turb_offset) * turb_scale, (time * turb_evolution + turb_evolution_offset) * 0.5);
			vec2 push = vec2(fractal(q, turb_complexity, turb_octave_mult, turb_octave_scale),
				fractal(q + vec3(31.7, 47.3, 0.0), turb_complexity, turb_octave_mult, turb_octave_scale));
			// 生まれた直後は揺れが小さく、時間とともに大きくなる。
			pos += push * turb_position * min(age, 1.0) * own.a;
			spin_extra = push.x * turb_spin;
		}
		if (field_amount > 0.0 || field_size > 0.0 || field_opacity > 0.0) {
			vec3 q = vec3(pos * field_scale, time * field_evolution * 0.5);
			float n1 = fractal(q, 3, 0.5, 2.0);
			float n2 = fractal(q + vec3(19.1, 7.7, 0.0), 3, 0.5, 2.0);
			pos += vec2(n1, n2) * field_amount;
			size_k *= max(1.0 + n1 * field_size, 0.0);
			opacity_k *= clamp(1.0 + n2 * field_opacity, 0.0, 1.0);
		}
		pos += sphere_push(pos, sphere1);
		pos += sphere_push(pos, sphere2);

		float s = size * own.b * curve(CURVE_SIZE, k) * size_k * (1.0 + size_random * (hash(id + 1u) * 2.0 - 1.0));
		vec2 local = corner * vec2(s * aspect, s);
		if (shape == 3) {
			local *= 1.0 + glow_size;
		}
		float speed = length(vel);
		if (stretch > 0.0 && speed > 0.001) {
			vec2 dir = vel / speed;
			vec2 side = vec2(-dir.y, dir.x);
			local = dir * (local.x * (1.0 + stretch * speed / 100.0)) + side * local.y;
		} else {
			float a = radians(rotation + rotation_random * (hash(id + 2u) - 0.5)
				+ spin * age * (1.0 + spin_random * (hash(id + 3u) * 2.0 - 1.0))
				+ curve(CURVE_SPIN, k) + spin_extra);
			local = vec2(cos(a) * local.x - sin(a) * local.y, sin(a) * local.x + cos(a) * local.y);
		}
		VERTEX = pos + local;

		vec4 base = COLOR;
		if (color_mode == 1) {
			base = curve_color(CURVE_COLOR, k);
		} else if (color_mode == 2) {
			base = curve_color(CURVE_RANDOM_COLOR, hash(id + 4u));
		} else if (color_mode == 3) {
			base = COLOR * curve_color(CURVE_COLOR, k);
		}
		if (color_random > 0.0) {
			vec3 jitter = vec3(hash(id + 5u), hash(id + 6u), hash(id + 7u)) * 2.0 - 1.0;
			base.rgb = clamp(base.rgb + jitter * color_random * 0.5, 0.0, 1.0);
		}
		float a = opacity * curve(CURVE_OPACITY, k) * opacity_k * (1.0 - opacity_random * hash(id + 8u));
		v_color = vec4(base.rgb, base.a * clamp(a, 0.0, 1.0));
		v_add = add_over_life ? curve(CURVE_ADD, k) : add_amount;
	}
}

void fragment() {
	vec2 p = UV - 0.5;
	float a = 1.0;
	float glow = 0.0;
	vec3 tint = v_color.rgb;
	if (shape == 1) {
		a = clamp((0.5 - length(p)) * 40.0, 0.0, 1.0);
	} else if (shape == 2) {
		float r = length(p) * 2.0;
		a = 1.0 - smoothstep(1.0 - max(feather, 0.01), 1.0, r);
	} else if (shape == 3) {
		// 光る丸：真ん中に芯、まわりに加算の光。
		float r = length(p) * 2.0 * (1.0 + glow_size);
		a = 1.0 - smoothstep(1.0 - max(feather, 0.01), 1.0, r);
		float g = clamp(1.0 - length(p) * 2.0, 0.0, 1.0);
		glow = g * g * glow_opacity;
	} else if (shape == 4) {
		// 星：4 本の光の筋。
		vec2 q = abs(p) * 2.0;
		float ray = max(1.0 - q.x * 8.0 - q.y, 0.0) + max(1.0 - q.y * 8.0 - q.x, 0.0);
		a = clamp(ray + max(1.0 - length(p) * 6.0, 0.0), 0.0, 1.0);
	} else if (shape == 5) {
		vec4 t = texture(sprite, UV);
		a = t.a;
		tint *= t.rgb;
	}
	float alpha = v_color.a * a * band_opacity;
	vec3 rgb = tint * alpha + v_color.rgb * glow * v_color.a * band_opacity;
	// 加算の割合だけ、後ろを隠す濃さを減らす（0 で完全な加算）。
	COLOR = vec4(rgb, alpha * (1.0 - v_add));
}
