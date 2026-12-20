// スクリプト制御の画素の差分（#2673 段階3b）。印の絵が 0 の所は捨て、残りは差分の色を透明度ごとそのまま書く。
shader_type canvas_item;
render_mode blend_disabled;

uniform sampler2D mask : filter_nearest;

void fragment() {
	if (texture(mask, UV).r < 0.5) {
		discard;
	}
	COLOR = texture(TEXTURE, UV);
}
