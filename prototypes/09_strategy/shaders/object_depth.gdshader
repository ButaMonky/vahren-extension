// 固い物（城壁・家など）の形を、深度の絵に書く（ユニットが後ろに隠れたら影絵にするため）。
// 頂点色が深度のパック値か、固い箱の手前の角の座標かをBで見分ける。
// 固い箱の座標はR・Gの下位桁とBの上位桁に入る。画面の縦の列ごとに、
// 箱の手前の2つの面（y = y1 の面と x = x1 の面）のどちらかの奥行きを求めて書く。
// 下を通れる橋の板（#49）は「板」の書き方（B が 0.5 より小さい）：画素ごとに、そこに見える板の上の面の地図の x + y を書く。
// ただし板の手前の面より手前にはしない（手前の横の面の所は、固い箱と同じくその面の奥行き）。
//   R・G = 手前の角 x1・y1 の下位8ビット、B = 上の面の高さの段（c × 8）の下位7ビット、
//   A = 128 + x1 の上位2ビット + y1 の上位2ビット × 4 + 段の上位3ビット × 16。
//   c = 上の面の高さ × 高さ1段の画素 ÷ マスの縦の半分（上の面の画素の位置から x + y を求めるときに足す値）。
// マスごとに上の面の高さが違う板（反り橋など）は、物を上の書き方で書いたあと、マスごとに「マス」の書き方で重ねて書く
// （A が 128 より小さい。並びは板と同じで、x1・y1 はそのマスの手前の角）。そのマスの上の面と、その下の手前の面の所だけを書き、
// ほかの画素は捨てる（奥のマスから順に書くので、手前のマスが後で上書きする）。
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://shaders/battle_surface_depth.gdshaderinc"

uniform vec2 off = vec2(0.0);   // 地図の (0,0) の画面の位置
uniform float hw = 16.0;         // マスの横幅の半分
uniform float hh = 8.0;          // マスの縦の半分（下を通れる橋の板の書き方で使う）
uniform float bias = 16.0;       // 深度の絵に書く値を正の数にするための足し算

varying vec2 world_pos;
varying vec4 packed;   // 頂点の色（fragment の COLOR には絵の色が掛かってしまうので、ここで受け取る）

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	packed = COLOR;
}

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	if (t.a < 0.5) {
		discard;
	}
	if (packed.b < 0.5) {
		float hi = floor(packed.a * 255.0 + 0.5);
		bool one_cell = hi < 128.0;
		hi -= one_cell ? 0.0 : 128.0;
		float x1 = floor(packed.r * 255.0 + 0.5) + mod(hi, 4.0) * 256.0;
		float y1 = floor(packed.g * 255.0 + 0.5) + mod(floor(hi / 4.0), 4.0) * 256.0;
		float c = (floor(hi / 16.0) * 128.0 + floor(packed.b * 255.0 + 0.5)) / 8.0;
		float u = (world_pos.x - off.x) / hw;          // = 地図の x - y
		float v = (world_pos.y - off.y) / hh + c;      // 上の面のこの画素の地図の x + y
		float front = min(u + 2.0 * y1, 2.0 * x1 - u);
		// マスの書き方：マスの横の幅（x - y が x1 - y1 ± 1）の外と、上の面の奥の角より上（上の面より奥）は捨てる
		if (one_cell && (abs(u - (x1 - y1)) > 1.0 || v < max(2.0 * x1 - 2.0 - u, u + 2.0 * y1 - 2.0))) {
			discard;
		}
		float d = min(v, front) + bias;
		COLOR = pack_battle_depth(d);
	} else if (packed.b < 0.75) {
		float hi = floor(packed.b * 255.0 + 0.5) - 128.0;
		float x1 = floor(packed.r * 255.0 + 0.5) + mod(hi, 8.0) * 256.0;
		float y1 = floor(packed.g * 255.0 + 0.5) + floor(hi / 8.0) * 256.0;
		float u = (world_pos.x - off.x) / hw;          // = 地図の x - y
		float d = min(u + 2.0 * y1, 2.0 * x1 - u) + bias;
		COLOR = pack_battle_depth(d);
	} else {
		COLOR = packed;
	}
}
