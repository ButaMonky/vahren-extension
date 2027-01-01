// #3268 地上の変更と各移動層の更新を、全域再構築した接続・費用・区域と照合する。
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

constexpr int width = 34;
constexpr int count_cells = width * width;
constexpr int layers = 6;

static void setup(Battle &b) {
	b.set_map(width, width, vector<int>(count_cells), vector<uint8_t>(count_cells, 1),
			vector<int>(count_cells, 10), vector<uint32_t>(count_cells));
	b.set_traversal(vector<uint8_t>(count_cells), {4, -1, 3}, {5, -1, 4});
	for (int i = 0; i < layers; ++i) {
		b.set_move_layer(2 + i, 3 + i % 5, vector<uint8_t>(count_cells, 1),
				vector<int>(count_cells, 10 + i), vector<float>(count_cells, 1.0f));
	}
	b.finish_setup();
}

static void compare(Battle &reference, const Battle &actual) {
	assert(reference.hts == actual.hts && reference.walk == actual.walk);
	assert(reference.move_cost == actual.move_cost && reference.region == actual.region);
	for (int mt = 0; mt < 2; ++mt) {
		assert(reference.in_nb[mt] == actual.in_nb[mt] && reference.in_cost[mt] == actual.in_cost[mt]);
	}
	for (int i = 0; i < layers; ++i) {
		reference.build_edges(i + 2);
		reference.build_regions_mt(i + 2);
		const auto &a = reference.extra[i];
		const auto &b = actual.extra[i];
		assert(a.in_nb == b.in_nb && a.in_cost == b.in_cost && a.region == b.region);
		assert(a.walk == b.walk && a.cost == b.cost && a.speed == b.speed);
	}
}

int main() {
	// 2番と3番を飛ばして4番だけを登録しても、空の層は更新しない。
	Battle sparse;
	sparse.set_map(width, width, vector<int>(count_cells), vector<uint8_t>(count_cells, 1),
			vector<int>(count_cells, 10), vector<uint32_t>(count_cells));
	sparse.set_move_layer(4, 3, vector<uint8_t>(count_cells, 1), vector<int>(count_cells, 10), vector<float>(count_cells, 1.0f));
	sparse.set_cells({1}, {1}, {1}, {10}, {0});
	assert(sparse.extra[0].in_nb.empty() && sparse.extra[1].in_nb.empty());
	assert(sparse.extra[2].in_nb[8] == 0);

	Battle reference, actual;
	setup(reference);
	setup(actual);
	// 変更通知から離れた通行可能な上り坂も、移動規則変更後に新しい費用で通る。
	const int slope = 2 * width + 2;
	const int far = count_cells - 1;
	for (Battle *b : {&reference, &actual}) {
		b->set_cells({slope}, {1}, {1}, {10}, {0});
		const auto &layer = b->extra[0];
		assert(layer.in_nb[slope * 8] == slope - 1);
		const int before = layer.in_cost[slope * 8];
		auto rules = b->rules;
		rules.uphill_cost += 2;
		b->set_rules(rules);
		b->set_cells({far}, {0}, {0}, {10}, {0});
		assert(layer.in_nb[slope * 8] == slope - 1 && layer.in_cost[slope * 8] == before + 2);
	}
	compare(reference, actual);

	for (int q = 0; q < 240; ++q) {
		const int n = q % 13 == 0 ? 200 : q % 16 + 1;
		vector<int> cells, heights, cost;
		vector<uint8_t> walk;
		vector<uint32_t> effects;
		for (int j = 0; j < n; ++j) {
			// 同一マスへの連続変更、段差、穴の開閉、通常の通行可否と費用。
			const int i = j == 1 && q % 5 == 0 ? cells[0] : (q * 31 + j * 83) % count_cells;
			cells.push_back(i);
			heights.push_back(q % 7 == 2 ? 12 : reference.hts[i]);
			cost.push_back(9 + q % 5);
			walk.push_back(q % 9 == 5 ? 2 : (q + j) % 2);
			effects.push_back(q % 4);
		}
		for (Battle *b : {&reference, &actual}) {
			// 不完全な表と、地形が同じでも遠方の接続や費用が変わる規則変更。
			if (q == 64) b->extra[1].in_cost.clear();
			if (q == 65) b->extra[4].region.clear();
			if (q == 99) b->set_traversal(vector<uint8_t>(count_cells, 2), {5, -1, 2}, {4, -1, 3});
			if (q == 150) {
				auto rules = b->rules;
				rules.uphill_cost += 2;
				b->set_rules(rules);
			}
			b->set_cells(cells, heights, walk, cost, effects);
		}
		compare(reference, actual);
		for (Battle *b : {&reference, &actual}) {
			b->set_layer_cells(2 + q % layers, cells, walk, cost, vector<float>(n, 1.0f));
		}
		compare(reference, actual);
	}
	std::puts("checks 480 + remote uphill cost");
}
