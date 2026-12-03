// ユニットだけを「目印の絵」に書く（木などを網点で抜くため）。絵の四角は戦闘の MultiMesh をそのまま使う。
// R・G・Aにユニットの奥行き。Bは次の距離の描画で使う。
shader_type canvas_item;
render_mode blend_disabled, unshaded;

#include "res://shaders/battle_surface_depth.gdshaderinc"

uniform int team_mask = 3;   // 抜く陣営（1 = 陣営0、2 = 陣営1）

varying vec4 info;
varying vec2 atlas_uv;

void vertex() {
	atlas_uv = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
	info = COLOR;
}

void fragment() {
	float code = floor(info.b * 16.0);
	float kind = floor(code / 4.0);
	int team = int(mod(floor(code / 2.0), 2.0));
	vec4 c = texture(TEXTURE, atlas_uv);
	if (kind > 0.5 || c.a < 0.5 || ((team_mask >> team) & 1) == 0) {
		discard;
	}
	vec4 depth = pack_battle_depth(floor(info.r * 255.0 + 0.5) + info.g);
	COLOR = vec4(depth.rg, 0.0, depth.b);
}
