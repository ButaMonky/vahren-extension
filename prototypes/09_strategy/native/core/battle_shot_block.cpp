// 物が弾を止める（blocks_shots、#3117）と、物の後ろの兵を守る（cover、#3118）。
// ・マスごとの値は GDScript（scripts/object_shots.gd）が物の定義から作り、set_shot_grid で丸ごと渡す。
//   物が壊れた・燃え尽きたときも、マスが変わるたびに作り直して渡す（壊れた物は止めない・守らない）。
// ・弾ごとに物を探さない。弾の線が通るマスだけを順に見て、マスの値を読むだけにする（軽く・速く）。
// ・地図にその物が無ければ配列は空で、どの関数もすぐ「止まらない・守らない」を返す（今までと同じ結果）。
//
// 決まり（高さの単位は 1 = 画面で 2px）
// ・まっすぐ飛ぶ弾の線の高さは、撃つ人の立つマスの高さ＋SHOT_EYE から、狙う相手の立つマスの高さ＋SHOT_EYE へ
//   長さに沿ってまっすぐ変わる。向きだけで撃つ弾（貫通・光線・跳ね返り）は、撃った所の高さ＋SHOT_EYE のまま。
// ・線がマスに入った所で「線の高さ ＜ そのマスの地面の高さ＋物の高さ」なら、そこで止まる。
//   撃つ人のマスと狙う相手のマスは調べない（自分の立つ城壁や、相手の立つ物には止められない）。
// ・山なりの弾は、物の高さが ARC_SHOT_CLEARANCE（20）以上のときだけ止まる（低い柵・城壁は越える）。
#include "battle_internal.h"

namespace vx {

void Battle::set_shot_grid(const std::vector<uint8_t> &block, const std::vector<uint8_t> &cover) {
	const size_t cells = static_cast<size_t>(W) * H;
	// 長さが合わない・全部 0 なら「無し」にして、弾の処理が今までの速い道を通るようにする。
	const auto usable = [cells](const std::vector<uint8_t> &values) {
		return values.size() == cells && std::any_of(values.begin(), values.end(), [](uint8_t v) { return v != 0; });
	};
	shot_block = usable(block) ? block : std::vector<uint8_t>{};
	shot_cover = usable(cover) ? cover : std::vector<uint8_t>{};
	for (uint8_t &value : shot_cover) value = std::min<uint8_t>(value, 100);
}

// start から direction（長さ 1）の向きに length まで進む線が、物に止められる距離。止まらなければ無限大。
// 線の高さは from_height（start）から to_height（length の所）へまっすぐ変わる。
// min_height より低い物は見ない（山なりの弾用）。start のマスと end_cell のマスは調べない。
double Battle::shot_block_distance(Vec2 start, Vec2 direction, double length, double from_height, double to_height,
		int min_height, int end_cell) const {
	const double infinity = std::numeric_limits<double>::infinity();
	if (shot_block.empty() || !(length > 0)) return infinity;
	const double sx = start.x, sy = start.y, dx = direction.x, dy = direction.y;
	const int step_x = dx < 0 ? -1 : 1, step_y = dy < 0 ? -1 : 1;
	int x = std::clamp((int)std::floor(sx), 0, W - 1), y = std::clamp((int)std::floor(sy), 0, H - 1);
	const double stride_x = dx == 0 ? infinity : 1.0 / std::abs(dx);
	const double stride_y = dy == 0 ? infinity : 1.0 / std::abs(dy);
	double next_x = dx == 0 ? infinity : (x + (dx > 0) - sx) / dx;
	double next_y = dy == 0 ? infinity : (y + (dy > 0) - sy) / dy;
	const int floor_height = std::max(1, min_height);
	while (true) {
		const double at = std::min(next_x, next_y);
		if (at > length) return infinity;
		// 角だけに触れた脇のマスは通らない（跳ね返りの弾と同じ）。
		if (next_x == at) {
			x += step_x;
			next_x += stride_x;
		}
		if (next_y == at) {
			y += step_y;
			next_y += stride_y;
		}
		if (x < 0 || x >= W || y < 0 || y >= H) return infinity;
		const int cell = y * W + x;
		const int height = shot_block[cell];
		if (cell == end_cell || height < floor_height) continue;
		const double line = from_height + (to_height - from_height) * (at / length);
		if (line < (double)(hts[cell] + height)) return at;
	}
}

// from から to へまっすぐ飛ぶ弾（狙う相手のいる弾・ふつうの弓）が、物に止められる距離。止まらなければ無限大。
double Battle::shot_block_between(Vec2 from, Vec2 to, int end_cell) const {
	if (shot_block.empty()) return std::numeric_limits<double>::infinity();
	const Vec2 delta = to - from;
	const double length = delta.length();
	if (!(length > 0)) return std::numeric_limits<double>::infinity();
	const Vec2 direction = delta / (float)length;
	return shot_block_distance(from, direction, length, hts[cidx(from)] + SHOT_EYE, hts[cidx(to)] + SHOT_EYE, 1, end_cell);
}

// 遠くからの攻撃のダメージに掛ける倍率（1 = 守られない）。
// 決まり：相手の立つマスの遮蔽と、相手のマスから攻めてくる人の向きへ1マス隣の遮蔽の、大きい方の割合だけ減らす。
//   向きは8方向に丸める（横と縦の差が2倍以上なら真横・真縦、それより近ければ斜め）。
//   攻めてくる人がそのマスにいるときは、そのマスは守らない（同じ茂みの中・同じ壁の上どうし）。
float Battle::shot_cover_factor(const Unit &attacker, const Unit &target) const {
	if (shot_cover.empty()) return 1.0f;
	const int here = cidx(target.pos);
	const int from = cidx(attacker.pos);
	int cover = here == from ? 0 : shot_cover[here];
	const float dx = attacker.pos.x - target.pos.x, dy = attacker.pos.y - target.pos.y;
	const int sx = std::abs(dx) * 2.0f >= std::abs(dy) ? (dx > 0) - (dx < 0) : 0;
	const int sy = std::abs(dy) * 2.0f >= std::abs(dx) ? (dy > 0) - (dy < 0) : 0;
	const int x = here % W + sx, y = here / W + sy;
	if ((sx != 0 || sy != 0) && x >= 0 && x < W && y >= 0 && y < H) {
		const int cell = y * W + x;
		if (cell != from) cover = std::max<int>(cover, shot_cover[cell]);
	}
	return 1.0f - (float)std::min(cover, 100) * 0.01f;
}

} // namespace vx
