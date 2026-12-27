// スクリプト制御の drawpoly（#2673 段階2c）の貼り方。
// 頂点の UV は「物の画像の中の 0〜1 の位置」で持つ。この位置を、サンプラー（範囲外の扱い）で整えてから、
// 物の絵（描画面の絵）の UV に写して読む。物の絵がどこにあっても、同じ形で扱える。
shader_type canvas_item;
// 物の絵（描画面の絵）は透過を掛けた色で持つので、そのまま重ねる（半透明の所に透過が二重に掛からない）。
render_mode blend_premul_alpha;

// 0: clip（範囲外は透明）  1: clamp（範囲外は端の色）  2: loop（くり返し）  3: mirror（折り返しのくり返し）
// 4: dot（範囲外は透明。拡大しても補間しないのは部品側の texture_filter で決める）
uniform int sampler_mode = 1;
// 物の画像の 0〜1 の位置 → 物の絵の UV。結果 = map_origin + u * map_x + v * map_y
uniform vec2 map_origin = vec2(0.0);
uniform vec2 map_x = vec2(1.0, 0.0);
uniform vec2 map_y = vec2(0.0, 1.0);
// 端の色を読むとき、境目の透明な画素を拾わないための半画素ぶんの位置（0〜1 の位置の単位）。
uniform vec2 edge = vec2(0.0);

// 頂点の色（透明度）。fragment の COLOR には、UV の位置の絵の色が先に掛かってしまうので、ここで取っておく。
varying vec4 tint;

void vertex() {
	// 頂点の色も、透過を掛けた形にする。
	tint = vec4(COLOR.rgb * COLOR.a, COLOR.a);
}

void fragment() {
	vec2 u = UV;
	bool outside = u.x < 0.0 || u.y < 0.0 || u.x > 1.0 || u.y > 1.0;
	if (sampler_mode == 0 || sampler_mode == 4) {
		if (outside) {
			COLOR = vec4(0.0);
		} else {
			u = clamp(u, edge, vec2(1.0) - edge);
			COLOR = texture(TEXTURE, map_origin + u.x * map_x + u.y * map_y) * tint;
		}
	} else {
		if (sampler_mode == 2) {
			u = fract(u);
		} else if (sampler_mode == 3) {
			u = vec2(1.0) - abs(vec2(1.0) - mod(u, vec2(2.0)));
		}
		u = clamp(u, edge, vec2(1.0) - edge);
		COLOR = texture(TEXTURE, map_origin + u.x * map_x + u.y * map_y) * tint;
	}
}
