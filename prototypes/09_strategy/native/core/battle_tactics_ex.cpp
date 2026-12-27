// CPU の思考の型「Ex」（既定、move_style "ex"）：今の Ex の部隊と兵の動き。説明は battle_tactics.h。
//   部隊：CPU の部隊は 60 刻みに1回（部隊ごとにずらす）、一番近い敵の部隊を選び直して攻撃の命令にする。
//         狙わない建物・狙われない隊長・つないだ範囲の外・歩いて行けない所の部隊は選ばない。
//   兵　：近く（rules.engage_radius＋技の届く距離）の敵だけを狙う。届く敵がいる間は立ち止まって技を使う。
//         近接の兵は狙った敵へ寄り、高低差が大きいときは部隊の道探しに任せて階段へ回り込む。
// 全体の地図：docs/battle-code-map.md
#include "battle_tactics.h"

#include <algorithm>
#include <cmath>

namespace vx {

struct SquadTacticsEx final : SquadTactics {
	const char *name() const override { return "ex"; }

	bool plan_squad(Battle &b, Squad &sq, const Unit &leader) const override {
		// CPU の部隊は、ときどき一番近い敵の部隊を選び直す
		if (b.cpu_drives(sq) && !sq.manual && !sq.hold && (b.tick + sq.id * 7) % 60 == 1) {
			int best = -1;
			float best_d = 1e30f;
			for (const Squad &o : b.squads) {
				if (!o.alive || o.team == sq.team) {
					continue;
				}
				const Unit &ol = b.units[o.leader];
				if (ol.fixed && !ol.auto_target) {
					continue;   // 狙わない建物
				}
				if (b.untargetable(ol) || (sq.leash_unit >= 0 && !b.leash_allows(leader, ol))) {
					continue;   // 狙われない隊長・つないだ範囲の外（召喚 SA）
				}
				if (b.melee_walker(leader) && !ol.fixed && !ol.fly && !b.same_region(leader, ol)) {
					continue;   // 歩いて行けない所にいる部隊は選ばない
				}
				float d = (leader.pos - b.units[o.leader].pos).length_sq();
				if (d < best_d) {
					best_d = d;
					best = o.id;
				}
			}
			if (best >= 0 && (sq.order != ORDER_ATTACK || sq.target_squad != best)) {
				sq.order = ORDER_ATTACK;
				sq.has_arrive_facing = false;
				sq.target_squad = best;
				sq.path_tick = -1000;
			}
		}
		return false;   // 命令に沿って道を引くのは本体（update_squad）が続けて行う
	}

	int choose_target(Battle &b, Unit &u, Squad &sq, const UnitType &t, float lunge) const override {
		float r = b.rules.engage_radius + (t.ranged ? t.reach : lunge);
		// 複数の技（#1797）：ほかの技のうち一番遠くまで届く技の距離で敵を探す。
		for (int alt : t.classic_alternates) {
			if (b.types[alt].ranged) r = std::max(r, b.rules.engage_radius + b.types[alt].reach);
		}
		for (int alt : t.skill_alternates) {   // 新方式のほかの技（#1112）も同じ
			if (b.types[alt].ranged) r = std::max(r, b.rules.engage_radius + b.types[alt].reach);
		}
		if (t.instant_beam.width > 0) {
			const InstantBeamDef &beam = t.instant_beam;
			r += std::max(0.0f, beam.forward) + std::abs(beam.side) + beam.width * 0.5f;
		}
		const int tgt = b.nearest_enemy(u, r);
		u.target = tgt;
		return tgt;
	}

	void move(Battle &b, Unit &u, Squad &sq, int tgt) const override {
		// 近接の兵は狙った敵へ寄る。届かなければ隊形の位置へ。
		if (tgt >= 0) {
			Unit &o = b.units[tgt];
			const UnitType &t = b.types[u.type];
			// 追従中は射程外の別の敵へ部隊を引っぱらない。
			if (!t.ranged && sq.follow_target < 0 && !sq.leash_returning) {
				if (u.fly || std::abs(u.h - o.h) <= b.rules.melee_max_height_diff) {
					b.move_to(u, o.pos, 1.0f);
					return;
				}
				// 高低差が大きいときは部隊の道探しに任せ、階段へ回り込む。
				if (b.cpu_drives(sq) && !sq.manual && !sq.hold && o.squad >= 0 && b.squads[o.squad].alive
						&& (sq.order != ORDER_ATTACK || sq.target_squad != o.squad)) {
					sq.order = ORDER_ATTACK;
					sq.has_arrive_facing = false;
					sq.target_squad = o.squad;
					sq.path_tick = -1000;
				}
			}
		}
		b.move_in_formation(u, sq, 1.0f);
	}
};

const SquadTactics &squad_tactics_ex() {
	static const SquadTacticsEx tactics;
	return tactics;
}

} // namespace vx
