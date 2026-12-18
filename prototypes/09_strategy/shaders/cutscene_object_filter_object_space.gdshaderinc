// 描画面の画素と物の画素（物の絵の中心が原点）の行き来。half_size が 0 なら物の大きさは分からない。
uniform vec2 to_object_x = vec2(1.0, 0.0);
uniform vec2 to_object_y = vec2(0.0, 1.0);
uniform vec2 to_object_origin = vec2(0.0);
uniform vec2 from_object_x = vec2(1.0, 0.0);
uniform vec2 from_object_y = vec2(0.0, 1.0);
uniform vec2 from_object_origin = vec2(0.0);
uniform vec2 half_size = vec2(0.0);

vec2 object_point(vec2 uv, vec2 pixel_size) {
	vec2 pixel = uv / pixel_size;
	return to_object_x * pixel.x + to_object_y * pixel.y + to_object_origin;
}

vec2 surface_uv(vec2 q, vec2 pixel_size) {
	return (from_object_x * q.x + from_object_y * q.y + from_object_origin) * pixel_size;
}

bool inside_object(vec2 q) {
	return half_size.x <= 0.0 || (abs(q.x) <= half_size.x && abs(q.y) <= half_size.y);
}
