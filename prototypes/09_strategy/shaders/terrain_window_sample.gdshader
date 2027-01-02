// 画面の画素中心を地図へ戻し、地形窓を移す前後で同じテクセルを選ぶ。
// 窓のUVを直接補間すると、端数倍率で境界の丸めが三角形ごとに変わる。
shader_type canvas_item;
varying flat vec4 axes;
varying flat vec2 offset;
varying flat vec2 origin;
varying flat vec4 tint;

void vertex() {
	// 親の回転・拡縮は座標変換に含め、地形窓の平行移動は分離する。
	mat4 basis = MODEL_MATRIX;
	basis[3] = vec4(0.0, 0.0, 0.0, 1.0);
	mat4 inv = inverse(CANVAS_MATRIX * basis);
	axes = vec4(inv[0].xy, inv[1].xy);
	offset = inv[3].xy;
	origin = (inverse(basis) * MODEL_MATRIX[3]).xy;
	tint = COLOR;
}

void fragment() {
	vec2 point = offset + axes.xy * FRAGCOORD.x + axes.zw * FRAGCOORD.y;
	// 地図の画素境界は右下側に統一し、窓の整数原点は判定後に引く。
	vec2 pixel = floor(point - fract(origin) + vec2(0.00049)) - floor(origin);
	vec2 uv = (pixel + 0.5) * TEXTURE_PIXEL_SIZE;
	vec4 color = texture(TEXTURE,uv);
	COLOR = color * tint;
}
