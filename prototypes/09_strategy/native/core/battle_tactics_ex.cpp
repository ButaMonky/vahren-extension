// CPU の思考の型「Ex」（既定、move_style "ex"）：今の Ex の部隊と兵の動き。説明は battle_tactics.h。
//   部隊：CPU の部隊は 60 刻みに1回（部隊ごとにずらす）、一番近い敵の部隊を選び直して攻撃の命令にする。
//         狙わない建物・狙われない隊長・つないだ範囲の外・歩いて行けない所の部隊は選ばない。
//   兵　：近く（rules.engage_radius＋技の届く距離）の敵だけを狙う。届く敵がいる間は立ち止まって技を使う。
//         近接の兵は狙った敵へ寄り、高低差が大きいときは部隊の道探しに任せて階段へ回り込む。
//         遠くへ撃つ兵は、狙いを決めるときに相手までの線を見て、物（blocks_shots）・橋の板で止まるなら
//         線の通る次に近い敵を狙う。いなければ狙わずに部隊と一緒に進む（battle_shot_block.cpp の頭）。
//         複数の技を持つ兵・原作式の技の兵も同じ（線を見る技をまとめて見る）。
//         撃てる敵がいなければ、ふつうの弓は部隊が攻める敵への線をふさぐ削れる瓦礫そのものを撃ちながら進む。
//         橋の上と下（#49）：立つ面が隊長と違う兵は、隊長の面までの道を自分で歩く（battle_under.cpp）。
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
		// 1つの技で敵を探す距離：遠くの技は届く距離、近接は突きの距離。光線は前へ・横へのずれと幅も足す。
		auto radius_of = [&b](const UnitType &p, float step) {
			float r = b.rules.engage_radius + (p.ranged ? p.reach : step);
			if (p.instant_beam.width > 0) {
				const InstantBeamDef &beam = p.instant_beam;
				r += std::max(0.0f, beam.forward) + std::abs(beam.side) + beam.width * 0.5f;
			}
			return r;
		};
		float r = radius_of(t, lunge);
		// 複数の技（#1797・#1112）：ほかの技のうち一番遠くまで届く技の距離で敵を探す。
		// #2834：ほかの技の光線・固定の突きも主技と同じ規則で数える（今までは届く距離だけで、届くのに拾えない敵があった）。
		//   突きの距離は、届くかの判定（battle_unit.cpp の update_unit）と同じ：原作式は主技の突き、新方式は技ごとの突き。
		for (int alt : t.classic_alternates) {
			r = std::max(r, radius_of(b.types[alt], lunge));
		}
		for (int alt : t.skill_alternates) {
			const UnitType &p = b.types[alt];
			r = std::max(r, radius_of(p, u.fly || p.ranged ? 0.0f : p.fixed_strike.lunge_distance));
		}
		// 遠くへ撃つ兵（#3117・#49）：一番近い敵への線が物・橋の板で止まるなら、線の通る次に近い敵にする（いなければ −1）。
		//   複数の技を持つ兵・原作式の技の兵も、線を見る技をまとめて見る（aim_lines。battle_shot_block.cpp）。
		//   線を止めたのが削れる瓦礫（体力の残る瓦礫）だけなら、線の通る敵より後に選ぶ（撃って瓦礫を削る）。
		//   線を見るのは狙いを決めるこの時だけ。止める物も下を通れる橋も無い地図では今までと同じ探し方。
		const int lines = b.shot_lines_matter() ? b.aim_lines(t) : 0;
		int tgt = lines != 0 ? b.nearest_clear_enemy(u, r, lines) : b.nearest_enemy(u, r);
		// 瓦礫そのものを狙う：CPU のふつうの弓は、瓦礫越しの敵が届かない所にいるとき・敵を選べないとき、
		//   その敵（敵がいなければ部隊が攻める敵の隊長）への線をふさぐ、届く所の削れる瓦礫を狙う（battle_shot_block.cpp の頭）。
		if (lines == Battle::AIM_LINE_STRAIGHT) tgt = b.rubble_target(u, sq, t, tgt);
		u.target = tgt;
		return tgt;
	}

	bool aims_at_rubble() const override { return true; }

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
		// 隊形の位置へ。橋の上と下（#49）では、隊長と立つ面が違う兵は隊長の面まで自分の道を歩く（battle_under.cpp）
		b.move_in_formation_ex(u, sq);
	}
};

const SquadTactics &squad_tactics_ex() {
	static const SquadTacticsEx tactics;
	return tactics;
}

} // namespace vx
