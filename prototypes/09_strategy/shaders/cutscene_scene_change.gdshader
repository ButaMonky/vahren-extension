// シーンチェンジ（AviUtl2 のシーンチェンジオブジェクト「シーンチェンジ」の13種類）。
// before は前の場面の絵（シーンチェンジが始まる時に終わった物も、続けて描いた絵）、after_scene は後の場面の絵（今の描画）。
// progress は 0（前の場面）から 1（後の場面）。本体の計算はデータ部分にあって読めないため、動きは見た目から合わせている。
// 色は乗算済み（色×透明度）。絵の外は透明。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D before : filter_linear, repeat_disable;
// 後の場面の絵。描く絵（TEXTURE）と同じ物を、関数でも読めるように別に受け取る。
uniform sampler2D after_scene : filter_linear, repeat_disable;
uniform int kind = 0;
uniform float progress = 0.0;
// 角度（度）。押し出し・スライド・スワップの向き。0 で右から入る。
uniform float angle = 0.0;
// 分割数。ランダムラインは線の太さ（画素）、スライスは切る数。
uniform float count = 5.0;
// ぼかし。境目と「ぼかし」「放射ブラー」の強さ。
uniform float softness = 2.0;
uniform bool vertical = false;
uniform bool reverse = false;
uniform bool keep_aspect = true;
// 描画面の大きさ（画素）と、舞台の画素から描画面の画素への倍率。
uniform vec2 surface_size = vec2(1920.0, 1080.0);
uniform float pixel_scale = 1.0;
uniform float seed = 0.0;

vec4 pick(sampler2D image, vec2 uv) {
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return vec4(0.0);
	}
	return texture(image, uv);
}

// 乗算済みの色の「上に重ねる」。
vec4 over(vec4 top, vec4 under) {
	return top + under * (1.0 - top.a);
}

float hash(float n) {
	return fract(sin(n * 12.9898 + seed * 78.233) * 43758.5453);
}

// 舞台の中心を原点とする座標（横幅を 1 とする）と、UV の行き来。
vec2 to_frame(vec2 uv) {
	return (uv - 0.5) * vec2(1.0, surface_size.y / surface_size.x);
}

vec2 to_uv(vec2 p) {
	return p / vec2(1.0, surface_size.y / surface_size.x) + 0.5;
}

// 縦横比固定を切ると、画面の縦横の比のまま（UV のまま）回すので絵がゆがむ。
vec2 turn_space(vec2 uv) {
	return keep_aspect ? to_frame(uv) : uv - 0.5;
}

vec2 turn_back(vec2 p) {
	return keep_aspect ? to_uv(p) : p + 0.5;
}

// 回転・拡大した絵を読む（中心まわり）。
vec2 spun(vec2 uv, float turn, float size) {
	vec2 p = turn_space(uv);
	float c = cos(-turn);
	float s = sin(-turn);
	p = vec2(c * p.x - s * p.y, s * p.x + c * p.y) / max(size, 0.0001);
	return turn_back(p);
}

// 向き（角度）に動いて画面の外へ出きる量（UV）。
vec2 travel() {
	float a = radians(angle);
	vec2 d = vec2(cos(a), sin(a));
	if (reverse) {
		d = -d;
	}
	return d / max(abs(d.x), abs(d.y));
}

// ぼかし（円の中を均等に読む）。
vec4 soft(sampler2D image, vec2 uv, float radius) {
	if (radius < 0.5) {
		return pick(image, uv);
	}
	vec4 sum = vec4(0.0);
	float total = 0.0;
	for (int i = -4; i <= 4; i++) {
		for (int j = -4; j <= 4; j++) {
			vec2 o = vec2(float(i), float(j)) / 4.0;
			if (dot(o, o) > 1.0) {
				continue;
			}
			sum += pick(image, uv + o * radius / surface_size);
			total += 1.0;
		}
	}
	return sum / total;
}

// 放射ブラー（中心に向かって伸ばす）。
vec4 radial(sampler2D image, vec2 uv, float amount) {
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 24; i++) {
		float k = 1.0 - amount * float(i) / 23.0;
		sum += pick(image, 0.5 + (uv - 0.5) * k);
	}
	return sum / 24.0;
}

// キューブ回転：前の場面を前の面、後の場面を隣の面にした立方体を 90 度回す。
vec4 cube(sampler2D after, vec2 uv, float t) {
	vec2 p = to_frame(uv);
	float aspect = surface_size.y / surface_size.x;
	// 縦に回すときは、縦と横を入れ替えて同じ計算をする。
	vec2 q = vertical ? vec2(p.y, p.x) : p;
	float width = vertical ? aspect : 1.0;
	float height = vertical ? 1.0 : aspect;
	float side = reverse ? -1.0 : 1.0;
	float depth = width;
	float theta = -t * PI * 0.5 * side;
	float eye = 2.0 * width;
	vec3 origin = vec3(0.0, 0.0, -eye);
	vec3 ray = vec3(q.x, q.y, eye);
	vec3 center = vec3(0.0, 0.0, depth * 0.5);
	float c = cos(theta);
	float s = sin(theta);
	vec4 result = vec4(0.0);
	float nearest = 1e9;
	for (int face = 0; face < 2; face++) {
		// 面の中心と向き（回す前）。0＝前の面（前の場面）、1＝横の面（後の場面）。
		vec3 local_center = face == 0 ? vec3(0.0, 0.0, -depth * 0.5) : vec3(side * width * 0.5, 0.0, 0.0);
		vec3 local_normal = face == 0 ? vec3(0.0, 0.0, -1.0) : vec3(side, 0.0, 0.0);
		vec3 world_center = center + vec3(c * local_center.x - s * local_center.z, local_center.y, s * local_center.x + c * local_center.z);
		vec3 normal = vec3(c * local_normal.x - s * local_normal.z, local_normal.y, s * local_normal.x + c * local_normal.z);
		float facing = dot(normal, ray);
		if (facing >= 0.0) {
			continue;
		}
		float hit = dot(world_center - origin, normal) / facing;
		if (hit <= 0.0 || hit >= nearest) {
			continue;
		}
		vec3 point = origin + ray * hit - center;
		vec3 back = vec3(c * point.x + s * point.z, point.y, -s * point.x + c * point.z);
		vec2 plane = face == 0 ? vec2(back.x / width, back.y / height) : vec2(side * back.z / depth, back.y / height);
		if (abs(plane.x) > 0.5 || abs(plane.y) > 0.5) {
			continue;
		}
		vec2 local = plane + 0.5;
		vec2 read = vertical ? vec2(local.y, local.x) : local;
		nearest = hit;
		result = face == 0 ? pick(before, read) : pick(after, read);
	}
	return result;
}

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	vec2 uv = UV;
	vec4 old_scene = pick(before, uv);
	vec4 new_scene = pick(after_scene, uv);
	vec4 color = new_scene;
	if (kind == 0) {
		// クロスフェード
		color = mix(old_scene, new_scene, t);
	} else if (kind == 1 || kind == 8) {
		// 暗転・ホワイトアウト：前半で黒（白）へ、後半で後の場面へ。
		vec4 fill = kind == 1 ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(1.0);
		color = t < 0.5 ? mix(old_scene, fill, t * 2.0) : mix(fill, new_scene, t * 2.0 - 1.0);
	} else if (kind == 2) {
		// 縮小回転：前の場面が回りながら小さくなって消える（反転では後の場面が回りながら大きくなる）。
		if (reverse) {
			color = over(pick(after_scene, spun(uv, (1.0 - t) * 2.0 * PI, t)), old_scene);
		} else {
			color = over(pick(before, spun(uv, t * 2.0 * PI, 1.0 - t)), new_scene);
		}
	} else if (kind == 3) {
		// 回転：板を裏返すように、前半は前の場面、後半は後の場面を細くした幅から戻す。
		float width = abs(cos(t * PI));
		vec2 p = uv - 0.5;
		if (vertical) {
			p.y /= max(width, 0.0001);
		} else {
			p.x /= max(width, 0.0001);
		}
		color = t < 0.5 ? pick(before, p + 0.5) : pick(after_scene, p + 0.5);
	} else if (kind == 4) {
		// 押し出し：後の場面が入り、前の場面を押し出す。
		vec2 move = travel();
		color = over(pick(after_scene, uv - move * (1.0 - t)), pick(before, uv + move * t));
	} else if (kind == 5) {
		// スワップ：前と後の場面が左右に分かれて奥と手前を入れ替える。
		vec2 move = travel() * 0.5 * sin(t * PI);
		float shrink = 1.0 - 0.25 * sin(t * PI);
		vec4 leaving = pick(before, 0.5 + (uv - 0.5 + move) / shrink);
		vec4 coming = pick(after_scene, 0.5 + (uv - 0.5 - move) / shrink);
		color = t < 0.5 ? over(leaving, coming) : over(coming, leaving);
	} else if (kind == 6) {
		// ランダムライン：線ごとにずれた時刻で、端から後の場面へ替わる。
		float thickness = max(1.0, min(count * pixel_scale, (vertical ? surface_size.x : surface_size.y) * 0.5));
		float along = vertical ? uv.y : uv.x;
		float across = vertical ? uv.x * surface_size.x : uv.y * surface_size.y;
		if (reverse) {
			along = 1.0 - along;
		}
		float lag = hash(floor(across / thickness));
		float reach = clamp(t * 2.0 - lag, 0.0, 1.0);
		color = along < reach ? new_scene : old_scene;
	} else if (kind == 7) {
		// スライド：後の場面が滑り込んで前の場面に重なる。
		color = over(pick(after_scene, uv - travel() * (1.0 - t)), old_scene);
	} else if (kind == 9) {
		// スライス：前の場面を帯に切り、帯ごとに順に外へ滑らせて後の場面を見せる。
		float slices = max(1.0, floor(count));
		float across = vertical ? uv.x : uv.y;
		float band = min(floor(across * slices), slices - 1.0);
		float order = reverse ? slices - 1.0 - band : band;
		float delay = slices > 1.0 ? order / slices * 0.5 : 0.0;
		float local = clamp((t - delay) / 0.5, 0.0, 1.0);
		float sign = mod(band, 2.0) < 0.5 ? 1.0 : -1.0;
		vec2 shift = vertical ? vec2(0.0, sign * local) : vec2(sign * local, 0.0);
		vec2 read = uv - shift;
		float read_band = floor((vertical ? read.x : read.y) * slices);
		vec4 piece = read_band == band ? pick(before, read) : vec4(0.0);
		color = over(piece, new_scene);
	} else if (kind == 10) {
		// 放射ブラー：前の場面を中心へ伸ばし、伸びきったところで後の場面へ替え、伸びを戻す。
		float amount = sin(t * PI) * clamp(0.2 + softness * 0.04, 0.0, 0.9);
		color = mix(radial(before, uv, amount), radial(after_scene, uv, amount), t);
	} else if (kind == 11) {
		color = cube(after_scene, uv, t);
	} else if (kind == 12) {
		// ぼかし：前の場面をぼかしながら後の場面へ替え、ぼかしを戻す。
		float radius = sin(t * PI) * max(softness, 0.0) * 10.0 * pixel_scale;
		color = mix(soft(before, uv, radius), soft(after_scene, uv, radius), t);
	}
	COLOR = color;
}
