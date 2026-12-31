// TASK-3242。SConsで作成したcoreのbattle_*.o（battle_checkpoint.oを除く）とclassic_core.oにリンクする単体試験。
// 保存処理自体とはリンクせず、試験専用の friend から非公開の通行表を照合する。
#include "../native/core/battle_core.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <numeric>

namespace vx {
struct BattleCheckpoint {
	using Cells = std::vector<int>;
	using Flags = std::vector<uint8_t>;
	Battle partial, full;
	int rounds = 0;

	// 不一致の最初の更新と移動種を残す。最適化ビルドでも検査を省かない。
	void check(bool same, const char *field, int mt = -1) const {
		if (same) return;
		std::fprintf(stderr, "更新 %d 移動種 %d 不一致 %s\n", rounds, mt, field);
		std::exit(1);
	}

	void compare() {
		++rounds;
		const Battle &a = partial, &b = full;
		check(a.hts == b.hts && a.walk == b.walk && a.move_cost == b.move_cost && a.terrain_fx == b.terrain_fx, "地形");
		for (int mt : {0, 1}) {
			check(a.in_nb[mt] == b.in_nb[mt], "隣接", mt);
			check(a.in_cost[mt] == b.in_cost[mt], "費用", mt);
		}
		check(a.region == b.region, "区域", 0);
		check(a.extra.size() == b.extra.size(), "移動種数");
		for (size_t k = 0; k < a.extra.size(); ++k) {
			const auto &x = a.extra[k], &y = b.extra[k];
			const int mt = int(k) + 2;
			check(x.walk == y.walk && x.cost == y.cost && x.speed == y.speed, "移動条件", mt);
			check(x.in_nb == y.in_nb, "隣接", mt);
			check(x.in_cost == y.in_cost, "費用", mt);
			check(x.region == y.region, "区域", mt);
		}
		check(a.under_of == b.under_of && a.under_near == b.under_near && a.under_merges == b.under_merges, "橋下の位置と接続");
		check(a.under_edges.size() == b.under_edges.size(), "橋下移動種数");
		for (size_t k = 0; k < a.under_edges.size(); ++k) {
			const auto &x = a.under_edges[k], &y = b.under_edges[k];
			check(x.in_nb == y.in_nb && x.in_cost == y.in_cost, "橋下隣接・費用", int(k));
			check(x.exits == y.exits, "橋の出口", int(k));
			check(x.region_under == y.region_under && x.region_canon == y.region_canon, "橋下区域", int(k));
		}
		for (const auto &sq : a.squads)
			check(sq.path_tick == (sq.alive && sq.order != ORDER_NONE ? -1000 : 81), "部隊の再探索");
	}

	// 比較側は旧版と同じ順序で値を代入し、対象の通行表を常に全マスから作る。
	// 更新後に比較側を試験側へコピーしない。前回の更新に起因するずれも検査する。
	void update(int mt, const Cells &cells, const Cells &heights, const Flags &walk, const Cells &cost) {
		Battle &b = full;
		std::vector<float> speed(cells.size());
		std::vector<uint32_t> fx(cells.size());
		for (size_t k = 0; k < cells.size(); ++k) {
			speed[k] = 0.5f + float(cost[k] % 7) / 8;
			fx[k] = uint32_t(cost[k] % 4);
		}
		for (auto &sq : partial.squads) sq.path_tick = 81;
		if (mt == 0) partial.set_cells(cells, heights, walk, cost, fx);
		else partial.set_layer_cells(mt, cells, walk, cost, speed);
		for (size_t k = 0; k < cells.size(); ++k) {
			const int i = cells[k];
			if (i < 0 || i >= b.W * b.H) continue;
			if (mt == 0) {
				b.hts[i] = heights[k];
				b.walk[i] = walk[k];
				b.move_cost[i] = cost[k];
				b.terrain_fx[i] = fx[k];
			} else {
				auto &layer = b.extra[mt - 2];
				layer.walk[i] = walk[k];
				layer.cost[i] = cost[k];
				layer.speed[i] = speed[k];
			}
		}
		if (mt == 0 && cells.empty()) {
			for (const auto &sq : partial.squads) check(sq.path_tick == 81, "地形更新なし");
			return;
		}
		if (mt == 0) {
			b.build_edges(0);
			for (size_t k = 0; k < b.extra.size(); ++k) b.build_edges(int(k) + 2);
			b.build_regions();
		} else {
			b.build_edges(mt);
			b.build_regions_mt(mt);
		}
		if (b.has_under()) b.build_under();
		compare();
	}

	void run() {
		constexpr int w = 31, h = 23, n = w * h, mid = n / 2;
		for (Battle *b : {&partial, &full}) {
			b->W = w;
			b->H = h;
			b->hts.assign(n, 0);
			b->walk.assign(n, 1);
			b->move_cost.assign(n, 10);
			b->terrain_fx.assign(n, 0);
			b->build_edges(0);
			b->build_edges(1);
			b->build_regions();
			b->set_move_layer(2, 2, Flags(n, 1), Cells(n, 13), std::vector<float>(n, 1));
			b->set_move_layer(3, 9, Flags(n, 1), Cells(n, 17), std::vector<float>(n, 1));
		}
		partial.squads.resize(3);
		partial.squads[0].order = ORDER_MOVE;
		partial.squads[1].order = ORDER_ATTACK;
		partial.squads[1].alive = false;
		update(0, {}, {}, {}, {});
		update(2, {}, {}, {}, {});
		update(0, {0, w - 1, n - w, n - 1, -1, n}, Cells(6, 3), Flags(6, 1), Cells(6, 21));
		update(0, {mid, mid, mid}, {0, 8, 0}, {0, 2, 1}, {12, 15, 10});
		update(0, {mid}, {0}, {1}, {10});
		update(0, {mid}, {0}, {1}, {37});
		// 近傍に道が皆無でも、孤立マス自体の区域番号が変わる。
		update(0, {mid}, {48}, {1}, {10});
		update(0, {mid}, {48}, {0}, {10});
		update(0, {mid}, {48}, {1}, {10});
		for (Battle *b : {&partial, &full}) {
			Flags sides(n, 0);
			sides[mid - 2] = 2;
			sides[mid + 1] = 4;
			b->set_traversal(sides, {3, -1, 2, 9}, {12, -1, 8, 9});
			b->set_gate_cells({mid - w, mid + w}, {0, 1});
		}
		update(0, {mid - 1, mid + 1}, {8, 0}, {1, 2}, {11, 12});
		update(2, {mid, mid, -1, n}, {}, {1, 0, 1, 1}, {4, 8, 9, 10});
		// 高台で両岸を隔て、下の面が再び左右を接続する地図を作る。
		Cells all(n), heights(n, 0);
		std::iota(all.begin(), all.end(), 0);
		for (int y = 0; y < h; ++y) heights[y * w + w / 2] = 48;
		update(0, all, heights, Flags(n, 1), Cells(n, 10));
		for (Battle *b : {&partial, &full}) {
			b->set_under_grid({mid}, {0}, 4, {1, 0, 1, 1}, {12, 10, 14, 16}, {1, 1, 1, 1});
		}
		check(full.under_merges && !full.under_edges[0].exits.empty(), "橋下試験の初期接続");
		update(0, {mid + 1}, {0}, {1}, {43});
		update(3, {mid - 1}, {}, {1}, {55});
		update(0, {mid - 1, mid + 1}, {0, 0}, {2, 2}, {10, 10});
		update(2, {mid + 1}, {}, {0}, {12});
		// 通行条件の変更後は追加層も古くなる。その後、規則だけ変えた場合も離れた斜面を照合する。
		for (Battle *b : {&partial, &full}) {
			b->set_traversal({}, {}, {});
		}
		update(0, {w * 3 + 4}, {2}, {1}, {10});
		for (Battle *b : {&partial, &full}) {
			auto rules = b->rules;
			rules.uphill_cost += 3;
			rules.max_step = 1;
			b->set_rules(rules);
		}
		update(0, {0}, {1}, {1}, {11});
		// 端・対角線・同じマスの再更新を固定順に混ぜる。
		for (int k = 0; k < 180; ++k) {
			const int i = (k * 151 + mid) % n;
			const int mt = k % 3 == 0 ? 0 : 1 + k % 3;
			update(mt, {i, (i + 1) % n, i}, {0, k % 11, k % 17},
					{1, uint8_t(k % 2), uint8_t(k % 5 == 0 ? 2 : 1)}, {11, 17, 9 + k % 21});
		}
		for (Battle *b : {&partial, &full}) b->set_under_grid({}, {}, 0, {}, {}, {});
		update(0, {mid}, {0}, {1}, {10});
		std::printf("通行表の全再計算と一致 %d 回\n", rounds);
	}
};
} // namespace vx

int main() {
	vx::BattleCheckpoint test;
	test.run();
}
