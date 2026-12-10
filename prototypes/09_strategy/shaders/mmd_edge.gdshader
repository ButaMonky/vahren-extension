// MMD の輪郭（段6）。面を法線の向きに少し膨らませ、裏側だけを輪郭の色で塗る（表の面の後ろからはみ出た所が線になる）。
// 太さは カメラからの距離 に比べて決める（遠くても線が細くなりすぎない）。頂点ごとの倍率（PMX の輪郭の倍率）は UV2.x。
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 edge_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float edge_size = 1.0;
uniform float thickness = 0.0012;  // 距離 1 m あたりの太さ（m）

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(CAMERA_POSITION_WORLD - world);
	VERTEX += normalize(NORMAL) * edge_size * UV2.x * thickness * dist;
}

void fragment() {
	ALBEDO = edge_color.rgb;
	ALPHA = edge_color.a;
}
