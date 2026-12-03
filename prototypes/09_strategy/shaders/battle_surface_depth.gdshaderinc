// RGBA8のRに下位、Gに小数、Bに上位を入れる。Bの上半分を有効画素に使う。
// 奥行き255以下の色は従来と同じ。木の目印ではこのB相当をAに置く。
vec4 pack_battle_depth(float depth) {
	float whole = max(0.0, floor(depth));
	return vec4(mod(whole, 256.0) / 255.0, fract(depth), 1.0 - floor(whole / 256.0) / 255.0, 1.0);
}

float unpack_battle_depth(vec2 low, float high) {
	return floor((1.0 - high) * 255.0 + 0.5) * 256.0 + floor(low.x * 255.0 + 0.5) + low.y;
}
