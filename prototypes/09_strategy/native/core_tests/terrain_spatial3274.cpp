#include "../core/terrain_mesh.h"

#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <cstdio>
#include <map>

using Quad = std::array<float, 33>;
using Batches = std::vector<vx::DrawBatch>;

// 頂点・UV・色・素材のすべてを区別して四角形に番号を振る。
// 共有辺の規則は terrain_plane3258 と同じ。各画素の重なり順を一段ずつ比較する。
static void compare(const Batches &before, const Batches &after) {
	std::map<Quad, int> ids;
	std::vector<int> counts;
	constexpr int w = 1024, h = 640;
	std::vector<std::vector<int>> stacks(w * h);
	for (bool reverse : {false, true}) {
		const auto &batches = reverse ? after : before;
		for (size_t n = 0; n < batches.size(); ++n) {
			const auto &batch = batches[reverse ? batches.size() - 1 - n : n];
			assert(batch.pos.size() % 8 == 0 && batch.pos.size() == batch.uv.size() && batch.col.size() == batch.pos.size() * 2);
			for (size_t j = 0; j < batch.pos.size(); j += 8) {
				size_t i = reverse ? batch.pos.size() - 8 - j : j;
				Quad q;
				std::copy_n(batch.pos.begin() + i, 8, q.begin());
				std::copy_n(batch.uv.begin() + i, 8, q.begin() + 8);
				std::copy_n(batch.col.begin() + i * 2, 16, q.begin() + 16);
				q[32] = float(batch.tex);
				auto entry = ids.emplace(q, int(ids.size()));
				if (entry.second) counts.push_back(0);
				int id = entry.first->second;
				counts[id] += reverse ? -1 : 1;
				for (int t : {2, 4}) {
					int p[] = {0, t, t + 2, 0};
					int y0 = std::max(0, int(std::floor(std::min({q[1], q[t+1], q[t+3]}))));
					int y1 = std::min(h, int(std::ceil(std::max({q[1], q[t+1], q[t+3]}))));
					for (int y = y0; y < y1; ++y) {
						double left = w, right = 0;
						for (int k = 0; k < 3; ++k) {
							int a = p[k], b = p[k+1];
							if (q[a+1] > q[b+1]) std::swap(a,b);
							if (y+0.5 < q[a+1] || y+0.5 >= q[b+1]) continue;
							double x = q[a] + (y+0.5-q[a+1])*(q[b]-q[a])/(q[b+1]-q[a+1]);
							left = std::min(left,x);
							right = std::max(right,x);
						}
						for (int x = std::max(0, int(std::ceil(left-0.5))); x < w && x+0.5 < right; ++x) {
							auto &stack = stacks[y*w+x];
							if (!reverse) stack.push_back(id);
							else {
								assert(!stack.empty() && stack.back() == id);
								stack.pop_back();
							}
						}
					}
				}
			}
		}
	}
	assert(!counts.empty());
	for (int value : counts) assert(value == 0);
	for (const auto &stack : stacks) assert(stack.empty());
}

int main() {
	constexpr int side = 104, n = side * side;
	for (int mode = 0; mode < 4; ++mode) {
		vx::TerrainMesh mesh;
		std::vector<int> heights(n), layers(n);
		for (int i = 0; i < n; ++i) {
			int x = i % side, y = i / side;
			if (mode) heights[i] = (x/12 + y/9) % 4 * 5;
			if (mode >= 2) layers[i] = x % 21 < 4;
			if (mode == 3 && (x+y)%23 < 3) heights[i] = 255;
		}
		mesh.setup(side, side, 32, 16, 4, 2, 4, heights, layers, std::vector<uint8_t>(n), {0,1},
				std::vector<std::vector<uint8_t>>(32, std::vector<uint8_t>(32*16*4, 170)));
		for (auto size : {std::pair<int,int>{1088,704}, {4352,2816}, {4096,128}}) {
			for (int off : {-496, 0}) {
				Batches before, after;
				mesh.emit_rect(-32,-32,size.first,size.second,512,off,false,before);
				mesh.emit_rect(-32,-32,size.first,size.second,512,off,false,after,true);
				compare(before,after);
				std::printf("mode %d off %d width %d groups %zu -> %zu\n",mode,off,size.first,before.size(),after.size());
			}
		}
	}
}
