// 物に付けた「色調補正」（AviUtl2）。描画面は透明度を掛けた色で持つため、色だけを戻して補正し、また掛け直す。
// 順番：明るさ → コントラスト → ガンマ → 輝度・彩度・色相（色空間 YUV か OKLAB の上で）。
// clamp_steps が真（「飽和する」）なら段ごとに 0〜1 で止め、偽なら最後に一回だけ止める。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform float brightness = 100.0;
uniform float contrast = 100.0;
uniform float gamma = 0.0;
uniform float hue = 0.0;
uniform float luminance = 100.0;
uniform float saturation = 100.0;
uniform bool clamp_steps = true;
// 0：YUV（BT.601）、1：OKLAB。
uniform int space = 0;

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((max(c, vec3(0.0)) + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 to_srgb(vec3 c) {
	vec3 positive = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(positive, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}

vec3 to_space(vec3 c) {
	if (space == 1) {
		vec3 l = to_linear(c);
		vec3 lms = vec3(
			0.4122214708 * l.r + 0.5363325363 * l.g + 0.0514459929 * l.b,
			0.2119034982 * l.r + 0.6806995451 * l.g + 0.1073969566 * l.b,
			0.0883024619 * l.r + 0.2817188376 * l.g + 0.6299787005 * l.b);
		lms = sign(lms) * pow(abs(lms), vec3(1.0 / 3.0));
		return vec3(
			0.2104542553 * lms.x + 0.7936177850 * lms.y - 0.0040720468 * lms.z,
			1.9779984951 * lms.x - 2.4285922050 * lms.y + 0.4505937099 * lms.z,
			0.0259040371 * lms.x + 0.7827717662 * lms.y - 0.8086757660 * lms.z);
	}
	float y = dot(c, vec3(0.299, 0.587, 0.114));
	return vec3(y, (c.b - y) * 0.564, (c.r - y) * 0.713);
}

vec3 from_space(vec3 v) {
	if (space == 1) {
		vec3 lms = vec3(
			v.x + 0.3963377774 * v.y + 0.2158037573 * v.z,
			v.x - 0.1055613458 * v.y - 0.0638541728 * v.z,
			v.x - 0.0894841775 * v.y - 1.2914855480 * v.z);
		lms = lms * lms * lms;
		return to_srgb(vec3(
			4.0767416621 * lms.x - 3.3077115913 * lms.y + 0.2309699292 * lms.z,
			-1.2684380046 * lms.x + 2.6097574011 * lms.y - 0.3413193965 * lms.z,
			-0.0041960863 * lms.x - 0.7034186147 * lms.y + 1.7076147010 * lms.z));
	}
	float r = v.x + v.z / 0.713;
	float b = v.x + v.y / 0.564;
	float g = (v.x - 0.299 * r - 0.114 * b) / 0.587;
	return vec3(r, g, b);
}

vec3 limit(vec3 c) {
	return clamp_steps ? clamp(c, vec3(0.0), vec3(1.0)) : c;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 c = source.rgb / source.a;
		c = limit(c * (brightness / 100.0));
		c = limit((c - 0.5) * (contrast / 100.0) + 0.5);
		if (gamma != 0.0) {
			// 正の値で明るく（中間の明るさを持ち上げる）。±100 で指数が 1/2・2 になる。
			c = limit(sign(c) * pow(abs(c), vec3(exp2(-gamma / 100.0))));
		}
		vec3 v = to_space(c);
		v.x *= luminance / 100.0;
		float angle = radians(hue);
		vec2 chroma = vec2(cos(angle) * v.y - sin(angle) * v.z, sin(angle) * v.y + cos(angle) * v.z);
		v.yz = chroma * (saturation / 100.0);
		c = clamp(from_space(v), vec3(0.0), vec3(1.0));
		COLOR = vec4(c * source.a, source.a);
	}
}
