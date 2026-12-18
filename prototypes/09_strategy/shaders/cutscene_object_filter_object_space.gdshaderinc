// 描画面の画素と物の画素（元の物の絵の中心が原点）の行き来。
// rect_min〜rect_max は今の物の範囲（前の効果で広がったり切り取られたりした後）。幅が 0 なら範囲は分からない。
uniform vec2 to_object_x = vec2(1.0, 0.0);
uniform vec2 to_object_y = vec2(0.0, 1.0);
uniform vec2 to_object_origin = vec2(0.0);
uniform vec2 from_object_x = vec2(1.0, 0.0);
uniform vec2 from_object_y = vec2(0.0, 1.0);
uniform vec2 from_object_origin = vec2(0.0);
uniform vec2 rect_min = vec2(0.0);
uniform vec2 rect_max = vec2(0.0);

vec2 object_point(vec2 uv, vec2 pixel_size) {
	vec2 pixel = uv / pixel_size;
	return to_object_x * pixel.x + to_object_y * pixel.y + to_object_origin;
}

vec2 surface_uv(vec2 q, vec2 pixel_size) {
	return (from_object_x * q.x + from_object_y * q.y + from_object_origin) * pixel_size;
}

bool rect_known() {
	return rect_max.x > rect_min.x && rect_max.y > rect_min.y;
}

bool inside_object(vec2 q) {
	return !rect_known() || (q.x >= rect_min.x && q.x <= rect_max.x && q.y >= rect_min.y && q.y <= rect_max.y);
}

// 描画面の1画素が物の何画素ぶんか（ぼかしの幅などを物の画素で揃えるため）。
float object_scale() {
	return 1.0 / max(sqrt(abs(to_object_x.x * to_object_y.y - to_object_x.y * to_object_y.x)), 1e-6);
}
