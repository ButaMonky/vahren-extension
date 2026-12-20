// 「ルミナンスキー」（AviUtl2）。基準輝度・輝度範囲は 4096 で 1（輝度の全幅）。
// mode（並びは本体と同じ）：0 暗い部分を透過、1 明るい部分を透過、2 明暗部分を透過、
//       3 明暗部分を透過(補間無し)、4 基準部分を透過、5 基準部分を透過(補間無し)。
// 本体と同じく、残す割合 k を輝度 y と基準 r・範囲 w から作り、0〜1 にして色と透明度に掛ける。
//   暗い部分：k＝(y−r)/w＋1（r−w 以下で透明、r 以上で不透明）。明るい部分はその逆。
//   明暗部分：k＝1−|y−r|/w（基準の近くだけ残す）。基準部分：k＝|y−r|/w（基準の近くを消す）。
//   補間無しは、補間ありの k が 明暗部分は 0 以上、基準部分は 1 以上のとき 1、それ以外は 0。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/cutscene_object_filter_space.gdshaderinc"

uniform int mode = 0;
uniform float reference = 2048.0;
uniform float range = 512.0;

void fragment() {
	vec4 source = texture(TEXTURE, UV);
	if (source.a < 0.001) {
		COLOR = source;
	} else {
		float y = luma(source.rgb / source.a);
		float r = reference / 4096.0;
		float w = range / 4096.0;
		float keep = 0.0;
		if (mode == 0) {
			keep = (y - r) / w + 1.0;
		} else if (mode == 1) {
			keep = (r - y) / w + 1.0;
		} else if (mode == 2) {
			keep = 1.0 - abs(y - r) / w;
		} else if (mode == 3) {
			keep = 1.0 - abs(y - r) / w >= 0.0 ? 1.0 : 0.0;
		} else if (mode == 4) {
			keep = abs(y - r) / w;
		} else {
			keep = abs(y - r) / w >= 1.0 ? 1.0 : 0.0;
		}
		COLOR = source * clamp(keep, 0.0, 1.0);
	}
}
