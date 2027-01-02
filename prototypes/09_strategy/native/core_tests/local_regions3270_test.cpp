// #3270 局所の更新を、辺と区域を全域で再構築した結果と番号まで比較する。
#ifdef NDEBUG
#undef NDEBUG
#endif
#define private public
#include "battle_core.h"
#undef private
#include <cassert>
#include <cstdio>

using namespace vx;
using std::vector;
constexpr int w = 48, n = w * w;
static int checks = 0;

static void setup(Battle &b, int mode) {
	vector<uint8_t> pass(n, 1), border;
	if (mode) {
		border.resize(n);
		if (mode == 2) for (int i = 0; i < n; i += 17) border[i] = 10;
	}
	b.set_map(w, w, vector<int>(n), pass, vector<int>(n, 10), vector<uint32_t>(n));
	b.set_traversal(border, {3, -1, 3}, {mode == 3 ? 6 : 3, -1, mode == 3 ? 6 : 3});
	b.set_move_layer(2, 3, pass, vector<int>(n, 10), vector<float>(n, 1));
	b.finish_setup();
}

static void change(Battle &b, const vector<int> &cells, const vector<int> &height, const vector<uint8_t> &walk) {
	vector<int> cost(cells.size(), 10);
	b.set_cells(cells, height, walk, cost, vector<uint32_t>(cells.size()));
	b.set_layer_cells(2, cells, walk, cost, vector<float>(cells.size(), 1));
	const auto foot = b.region, layer = b.extra[0].region;
	b.build_edges(0);
	b.build_edges(2);
	b.build_regions();
	assert(foot == b.region && layer == b.extra[0].region);
	++checks;
}

int main() {
	for (int mode = 0; mode < 4; ++mode) {
		Battle b;
		setup(b, mode);
		const int i = 24 * w + 24;
		change(b, {i}, {12}, {1});
		assert(b.patch_regions(0, {i}) == (mode != 3));
		assert(b.region[i] != b.region[i - 1]);
		b.region[n - 1] = n + 1;
		change(b, {i, i}, {12, 0}, {0, 1});
		change(b, {0, 1, w, w + 1}, {0, 3, 3, -3}, {1, 1, 1, 1});
		assert(b.patch_regions(0, {0}) == (mode == 1 || mode == 2));
		change(b, {n - 1, n - w}, {4, 7}, {2, 0});
		for (int j = 0; j < 300; ++j) {
			vector<int> cells, height;
			vector<uint8_t> walk;
			for (int k = 0; k <= j % 13; ++k) {
				cells.push_back(((j * 19) % w + k % 4) % w + w * (((j * 7) % w + k / 4) % w));
				height.push_back(((j + 3 * k) % 5 - 2) * 3);
				walk.push_back((j + k) % 13 == 1 ? 2 : ((j + k) % 3 != 0));
			}
			change(b, cells, height, walk);
		}
	}
	// 長い壁の中央を閉じる。遠方の迂回路の有無にかかわらず局所では確定できない。
	for (int gap : {0, 1}) {
		Battle b;
		setup(b, 1);
		const int i = 24 * w + 24;
		vector<int> wall;
		for (int y = gap; y < w; ++y) if (y != 24) wall.push_back(y * w + 24);
		change(b, wall, vector<int>(wall.size()), vector<uint8_t>(wall.size()));
		b.set_cells({i}, {0}, {0}, {10}, {0});
		assert((b.region[i - 1] == b.region[i + 1]) == bool(gap));
		const auto ids = b.region;
		b.build_regions_mt(0);
		assert(ids == b.region);
		change(b, {i}, {0}, {1});
		assert(b.region[i - 1] == b.region[i + 1]);
	}
	std::printf("full comparisons %d and two long walls OK\n", checks);
}
