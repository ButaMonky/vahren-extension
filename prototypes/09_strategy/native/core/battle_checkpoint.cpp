// 完了した刻みの値だけを、版付きの形式で書き出す。
#include "battle_core.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <type_traits>
#include <utility>

namespace vx {
namespace {
constexpr uint32_t MAGIC = 0x56584243;
constexpr uint32_t VERSION = 35;
constexpr size_t MAX_BYTES = 128 * 1024 * 1024;
constexpr size_t MAX_ITEMS = 2048 * 2048;

template <class T>
using Bits = std::conditional_t<sizeof(T) == 8, uint64_t,
		std::conditional_t<sizeof(T) == 4, uint32_t, uint8_t>>;

template <class T> struct Scalar : std::bool_constant<std::is_arithmetic_v<T>> {};

// 偶発的な破損は展開や確保の前に拒否する。
uint64_t checksum_bytes(const uint8_t *data, size_t size) {
	uint64_t hash = 14695981039346656037ULL;
	for (size_t i = 0; i < size; ++i) hash = (hash ^ data[i]) * 1099511628211ULL;
	return hash;
}

bool index(int id, size_t count) {
	return id >= 0 && static_cast<size_t>(id) < count;
}
bool optional_index(int id, size_t count) {
	return id == -1 || index(id, count);
}
} // namespace

// 位置や時刻を将来追加するときは、版と対応する項目をここで更新する。
struct BattleCheckpoint {
#define CHECKPOINT_RECORD(Type, ...) \
	template <class A> static void record(A &io, const Type &v) { io(__VA_ARGS__); } \
	template <class A> static void record(A &io, Type &v) { io(__VA_ARGS__); }
#define CHECKPOINT_RECORD_V2(Type, FIELDS, EXTRA) \
	template <class A, class T> static void record_##Type(A &io, T &v) { \
		io FIELDS; \
		if (io.version >= 2) io EXTRA; \
	} \
	template <class A> static void record(A &io, const Type &v) { record_##Type(io, v); } \
	template <class A> static void record(A &io, Type &v) { record_##Type(io, v); }

	CHECKPOINT_RECORD(Vec2, v.x, v.y)
	CHECKPOINT_RECORD(Rng, v.state, v.inc)
	CHECKPOINT_RECORD(EffectDef, v.stack, v.max_stacks, v.duration_ticks, v.period_ticks,
			v.hp_per_period, v.speed_mul, v.atk_mul, v.cooldown_mul, v.def_add, v.range_add, v.fly_immune, v.resist)
	CHECKPOINT_RECORD(EffectApply, v.def, v.stacks)
	CHECKPOINT_RECORD(TerrainKind, v.applies, v.tags)
	CHECKPOINT_RECORD(ActiveEffect, v.def, v.stacks, v.expire_tick)
	CHECKPOINT_RECORD(FixedStrike, v.duration, v.hit_start, v.hit_end, v.radius,
			v.lunge_start, v.lunge_end, v.lunge_hit_start, v.lunge_hit_end, v.lunge_distance)
	CHECKPOINT_RECORD(HomingDef, v.speed, v.distance, v.impact_radius, v.impact_factor)
	template <class A, class T> static void record_child_option(A &io, T &v) {
		io(v.homing, v.effect);
		if (io.version >= 11) io(v.next_profile);
	}
	template <class A> static void record(A &io, const HomingChildOption &v) { record_child_option(io, v); }
	template <class A> static void record(A &io, HomingChildOption &v) { record_child_option(io, v); }
	CHECKPOINT_RECORD(TerminalHomingChildren, v.options, v.power, v.mode)
#define CHECKPOINT_CAST_RECORD(Type, ...) \
	template <class A, class T> static void record_cast_##Type(A &io, T &v) { \
		io(__VA_ARGS__); \
		if (io.version >= 15) io(v.cast_profile); \
	} \
	template <class A> static void record(A &io, const Type &v) { record_cast_##Type(io, v); } \
	template <class A> static void record(A &io, Type &v) { record_cast_##Type(io, v); }
	template <class A, class T> static void record_homing(A &io, T &v) {
		io(v.source, v.target, v.launched, v.pos, v.left);
		if (io.version >= 6) io(v.child_type);
		if (io.version >= 7) io(v.child_slot);
		if (io.version >= 11) io(v.chain_option, v.chain_scale);
		if (io.version >= 15) io(v.cast_profile);
	}
	template <class A> static void record(A &io, const HomingShot &v) { record_homing(io, v); }
	template <class A> static void record(A &io, HomingShot &v) { record_homing(io, v); }
	CHECKPOINT_RECORD(PiercingDef, v.speed, v.distance, v.max_hits)
	template <class A, class T> static void record_piercing(A &io, T &v) {
		io(v.source, v.launched, v.origin, v.direction, v.traveled, v.hit_count, v.hit_ids);
		if (io.version >= 15) io(v.cast_profile);
		if (io.version < 26) return;
		bool rehit = bool(v.hit_distances);
		io(rehit);
		if (!io.valid || !rehit) return;
		if (v.hit_count < 0 || v.hit_count > PIERCING_SHOT_MAX_HITS) {
			io.valid = false;
			return;
		}
		if constexpr (!std::is_const_v<T>) v.hit_distances = std::make_unique<std::array<double, PIERCING_SHOT_MAX_HITS>>();
		for (int i = 0; i < v.hit_count; ++i) io((*v.hit_distances)[i]);
	}
	template <class A> static void record(A &io, const PiercingShot &v) { record_piercing(io, v); }
	template <class A> static void record(A &io, PiercingShot &v) { record_piercing(io, v); }
	CHECKPOINT_RECORD(InstantBeamDef, v.width, v.forward, v.side)
	CHECKPOINT_RECORD(RicochetDef, v.speed, v.distance, v.max_bounces)
	CHECKPOINT_CAST_RECORD(RicochetShot, v.source, v.launched, v.bounces_left, v.x, v.y, v.distance_left, v.direction)
	CHECKPOINT_RECORD(ChainDef, v.speed, v.distance, v.hop_range, v.max_hops)
	CHECKPOINT_CAST_RECORD(ChainShot, v.source, v.target, v.launched, v.hop_index, v.pos, v.left, v.hit_ids)
	CHECKPOINT_RECORD(ProjectileVolleyDef, v.windup, v.interval, v.recovery, v.count)
	template <class A, class T> static void record_volley(A &io, T &v) {
		io(v.target, v.start_tick, v.next_shot, v.remaining, v.recovery_end);
		if (io.version >= 14) io(v.point, v.point_aim);
		if (io.version >= 15) io(v.cast_profile);
	}
	template <class A> static void record(A &io, const ProjectileVolley &v) { record_volley(io, v); }
	template <class A> static void record(A &io, ProjectileVolley &v) { record_volley(io, v); }
	CHECKPOINT_RECORD(AreaBurstDef, v.radius, v.windup, v.pulse_count, v.pulse_interval)
	// 版32：原作式の技の弾（#1493）。部品の表は保存せず、登録し直した今の表を使う。
	// 版35：原作式の技の #1495 以降の欄（動きの型と変化・slide・follow・相殺・afterdeath・召喚）。
	template <class A, class T> static void record_classic_shot(A &io, T &v) {
		io(v.id, v.part, v.skill, v.owner, v.team, v.target, v.cast, v.pos, v.dir, v.travel, v.w, v.h, v.wait, v.frame,
				v.order_cursor, v.done);
		if (io.version >= 35) {
			io(v.speed, v.alpha, v.z, v.start, v.goal, v.turn, v.radius, v.spin, v.landed, v.aligned, v.lead, v.rank, v.plain);
			io(v.stick);   // くっつく弾のずれ（#1915）
			io(v.drop_degree);   // この弾の落ちる向き（#1919）
			io(v.wave_angle, v.wave_sign);   // wave（#1588）
			io(v.image_angle);   // 絵の角度（#1956）
		}
		if (io.version >= 35) io(v.summon_phase);   // 召喚の光（#2243）
		if (io.version >= 35) io(v.death_line);     // 倒れたときの技の系統（#2244）
	}
	template <class A> static void record(A &io, const ClassicShot &v) { record_classic_shot(io, v); }
	template <class A> static void record(A &io, ClassicShot &v) { record_classic_shot(io, v); }
	CHECKPOINT_RECORD(ClassicResize, v.step, v.start, v.min, v.max)
	CHECKPOINT_RECORD(ClassicSlide, v.dir, v.out, v.back, v.speed, v.delay, v.stamp)
	CHECKPOINT_RECORD(ClassicKnock, v.dir, v.left, v.speed)
	// 版34：Lua で作った部品（#1496）。新方式の値は部品が使う4つ（威力の元・%・割合・属性）だけ。
	template <class A, class T> static void record_classic_part(A &io, T &v) {
		io(v.func, v.vt.str_type, v.vt.str_pct, v.vt.str_ratio, v.vt.attr, v.has_str, v.damage,
				v.range, v.range_min, v.check, v.speed, v.w, v.h, v.time, v.homing, v.bom, v.onehit, v.hard, v.wait_time,
				v.next_first, v.next_last, v.next_order, v.next_interval, v.rush, v.rush_interval, v.rush_degree,
				v.rush_random_degree, v.start_degree, v.start_random_degree, v.mp, v.delay, v.gun_delay, v.next);
		if (io.version >= 35) {
			io(v.allfunc, v.random_space_min, v.movetype, v.height, v.drop_degree, v.homing2, v.circle_radius,
					v.circle_spin, v.throw_max, v.alpha, v.resize_interval, v.resize_start, v.resize_reverse,
					v.resize_w, v.resize_h, v.resize_a, v.resize_s);
		}
		if (io.version >= 35) {
			io(v.slide, v.slide_speed, v.slide_delay, v.slide_stamp, v.follow, v.follow_gap, v.forward, v.offset_mode,
					v.offset_tags, v.weapon_tag, v.hard2, v.collision);
		}
		if (io.version >= 35) io(v.afterdeath, v.afterdeath_kind);   // 倒したときに出す部品（#1587）
		if (io.version >= 35) io(v.summon_type, v.summon_list, v.summon_level, v.special);   // 召喚（#1583）
		if (io.version >= 35) io(v.summon_anime_frames);   // 召喚の光（#2243）
		if (io.version >= 35) {   // wave（#1588）
			io(v.wave_mode, v.wave_rate, v.wave_hold, v.wave_interval, v.wave_oneside, v.wave_fix, v.wave_min, v.wave_max,
					v.wave_rotate);
			io(v.ray_color, v.force_ray);   // ray（#1589）
			io(v.afterhit);                 // 当たったときに出す部品（#1754）
			io(v.sound);                    // 効果音の番号（#1776）
			io(v.msg);                      // 台詞の番号（#1805）
			io(v.slow_per, v.slow_time);    // 技中移動力（#1877）
			io(v.knock, v.knock_speed, v.knock_power, v.attack_us);   // 吹き飛ばし・当たる相手（#1892）
			io(v.add_kind, v.add_attr, v.add_pick, v.add_per);         // 当たったときの状態（#1894）
			io(v.wait_time2, v.start_degree_type, v.random_space);    // 弾の出し方（#1902）
			io(v.send_target, v.joint_skill);                         // 目標を渡す（#1905）
			io(v.center_end, v.d360, v.start_degree_fix, v.start_degree_turnunit);   // 先の端から出す（#1915）
			io(v.drop_degree2);                                       // 落ちる向きの乱数（#1919）
			io(v.cutin);                                              // カットインの番号（#1923）
			io(v.vt_chain, v.vt_blank); // #2231 Luaで登録した後続選択と空き枠
			io(v.stat);                                               // 回復の弾で足し引きする能力（#2037）
		}
	}
	template <class A> static void record(A &io, const ClassicPart &v) { record_classic_part(io, v); }
	template <class A> static void record(A &io, ClassicPart &v) { record_classic_part(io, v); }
	CHECKPOINT_RECORD(ClassicLuaGraph, v.key, v.first, v.count)
	CHECKPOINT_RECORD(ArcShot, v.source, v.type, v.start_tick, v.impact_tick, v.origin, v.landing,
			v.start_height, v.end_height)
	template <class A, class T> static void record_field_def(A &io, T &v) {
		io(v.radius, v.duration, v.interval, v.atk_factor);
		if (io.version >= 12) io(v.next_profile);
	}
	template <class A> static void record(A &io, const GroundFieldDef &v) { record_field_def(io, v); }
	template <class A> static void record(A &io, GroundFieldDef &v) { record_field_def(io, v); }
	CHECKPOINT_RECORD(GroundFieldOption, v.def, v.effect)
	CHECKPOINT_RECORD(GroundFieldGroup, v.options, v.time, v.mode)
	CHECKPOINT_RECORD(MixedHomingGroup, v.order, v.interval, v.mode)
	CHECKPOINT_RECORD(HomingChainOption, v.field, v.homing, v.power, v.delay, v.effect, v.next_profile)
	CHECKPOINT_RECORD(HomingChainGroup, v.options, v.interval, v.mode)
	CHECKPOINT_RECORD(HomingChainProfile, v.groups)
	template <class A, class T> static void record_ground_field(A &io, T &v) {
		io(v.source, v.start_tick, v.expire_tick, v.next_tick, v.pulse_index, v.center, v.def);
		if (io.version >= 2) io(v.effect_override);
		if (io.version >= 4) io(v.range_end);
		if (io.version >= 5) io(v.in_flight);
		if (io.version >= 8) io(v.option_slot);
		if (io.version >= 11) io(v.chain_option);
		if (io.version >= 12) io(v.followup_power);
		if (io.version >= 15) io(v.cast_profile);
		if (io.version >= 25) io(v.def.orbit_radius, v.def.orbit_period);
	}
	template <class A> static void record(A &io, const GroundField &v) { record_ground_field(io, v); }
	template <class A> static void record(A &io, GroundField &v) { record_ground_field(io, v); }
	CHECKPOINT_RECORD(SummonWave, v.unit_type, v.count, v.alive_cap, v.windup)
	template <class A, class T> static void record_unit_type(A &io, T &v) {
		io(v.fixed_strike, v.homing, v.piercing, v.instant_beam, v.ricochet, v.chain,
				v.projectile_volley, v.area_burst, v.ground_field, v.summon_wave, v.ally_heal_amount,
				v.on_hit_effect, v.hp, v.atk, v.def, v.reach, v.cooldown, v.speed, v.radius, v.ranged,
				v.projectile_muzzle, v.record_projectile_launch, v.fly, v.mt, v.resist, v.tag_applies);
		if (io.version >= 2) io(v.impact_field, v.impact_field_delay, v.impact_field_effect);
		if (io.version >= 3) io(v.impact_field_on_range_end);
		if (io.version >= 4) io(v.range_end_field, v.range_end_field_delay, v.range_end_field_effect);
		if (io.version >= 5) io(v.flight_field, v.flight_field_interval, v.flight_field_effect);
		if (io.version >= 6) io(v.homing_child, v.homing_child_interval, v.homing_child_power, v.homing_child_effect);
		if (io.version >= 7) io(v.homing_child_options, v.homing_child_mode);
		if (io.version >= 8) io(v.field_groups);
		if (io.version >= 9) io(v.terminal_children);
		if (io.version >= 10) io(v.mixed_homing);
		if (io.version >= 11) io(v.homing_child_next_profile, v.chain_profiles, v.chain_options);
		if (io.version >= 19) io(v.projectile_volley.fan_degrees);
		if (io.version >= 20) io(v.projectile_volley.fan_random);
		if (io.version >= 21) io(v.projectile_volley.move_percent);
		if (io.version >= 22) io(v.projectile_volley.launch_step);
		if (io.version >= 23) io(v.area_burst.arc_height);
		if (io.version >= 24) io(v.area_burst.arc_drop);
		if (io.version >= 25) io(v.ground_field.orbit_radius, v.ground_field.orbit_period);
		if (io.version >= 26) io(v.piercing.rehit_distance);
		if (io.version >= 27) io(v.projectile_volley.windup_move_percent, v.projectile_volley.recovery_move_percent);
	}
	template <class A> static void record(A &io, const UnitType &v) { record_unit_type(io, v); }
	template <class A> static void record(A &io, UnitType &v) { record_unit_type(io, v); }
	CHECKPOINT_RECORD(MoveLayer, v.max_step, v.walk, v.cost, v.speed)
	CHECKPOINT_RECORD(Zone, v.shape, v.cx, v.cy, v.r, v.x0, v.y0, v.x1, v.y1,
			v.effect_bit, v.effect_def, v.stacks)
	// 版35に欄を足す（版を上げない。作者の方針 2026-12-13、#1482）：流されている間の歩き（#818）・流れ（#817）。
	template <class A, class T> static void record_hazard(A &io, T &v) {
		io(v.shape, v.cx, v.cy, v.r, v.x0, v.y0, v.x1, v.y1, v.t0, v.t1, v.dps, v.push, v.hit_fly);
		if (io.version >= 35) io(v.sweep, v.walk_scale);
		if (io.version >= 35) io(v.path, v.front_speed, v.width, v.strength, v.tail);   // 流れ（#817）
	}
	template <class A> static void record(A &io, const Hazard &v) { record_hazard(io, v); }
	template <class A> static void record(A &io, Hazard &v) { record_hazard(io, v); }
	CHECKPOINT_RECORD(Rules, v.tick_rate, v.max_step, v.uphill_cost, v.uphill_speed, v.downhill_speed,
			v.melee_max_height_diff, v.high_ground_damage_per_step, v.high_ground_damage_max_steps,
			v.ranged_range_per_step, v.damage_random, v.retarget_interval_ticks, v.engage_radius, v.time_limit_ticks)
	CHECKPOINT_CAST_RECORD(StrikeState, v.start_tick, v.target, v.point, v.hit, v.lunge_origin,
			v.lunge_offset, v.lunge, v.interrupted)
	CHECKPOINT_CAST_RECORD(AreaBurstState, v.start_tick, v.impact_tick, v.center, v.radius, v.pulse_index)
	CHECKPOINT_RECORD(CastProfileCursor, v.profile, v.fields, v.terminals, v.chains)
	// 動き方の型（#1813）。版35の欄（版を上げない。作者の方針 2026-12-13）。
	// cav_stop・hit_frames・engage は cavalry_range（#2425）。版35の欄に足しただけ（版は上げない）。
	CHECKPOINT_RECORD(UnitMoveState, v.chase, v.escape, v.woke, v.escape_to, v.cav_stop, v.hit_frames, v.engage, v.cav_walk)
	CHECKPOINT_RECORD(SquadMoveState, v.style, v.keep_form, v.target, v.delay, v.timer, v.form_timer, v.regroup)
	template <class A, class T> static void record_unit(A &io, T &v) {
		io(v.volley, v.strike, v.area_burst, v.summon_source, v.summon_alive,
			v.summon_start, v.summon_due, v.id, v.team, v.type, v.squad, v.pos, v.facing, v.slot,
			v.hp, v.max_hp, v.cooldown, v.radius, v.alive, v.fly, v.mt, v.fixed, v.auto_target,
			v.target, v.next_search, v.h, v.effects, v.active, v.m_speed, v.m_atk, v.m_cooldown, v.m_def, v.m_range);
		if (io.version >= 8) io(v.field_occurrences);
		if (io.version >= 9) io(v.terminal_child_occurrences);
		if (io.version >= 11) io(v.chain_occurrences);
		if (io.version >= 15) io(v.summon_profile, v.summon_source_profile, v.cast_cursors);
		if (io.version >= 16) io(v.defeat_anchor);
		// 版28：個別の能力の加算（古い途中保存は 0 のまま読む）。
		if (io.version >= 28) io(v.add_hp, v.add_atk, v.add_def, v.add_speed);
		// 版29：隊長ユニットの人材の番号（古い途中保存は -1 のまま読む。GDScript が付け直す）。
		if (io.version >= 29) io(v.person);
		// 版30：新方式（rules.combat = "vt"）の行動のゲージ2本（古い途中保存・旧方式の戦闘は 0 のまま読む）。
		if (io.version >= 30) io(v.vt_action_gauge, v.vt_skill_gauge);
		// 版31：新方式の今の魔力（§4、段階③）。版30以前は読み戻した後に型の最大で埋める（restore_checkpoint）。
		if (io.version >= 31) io(v.vt_mp);
		// 版33：新方式の状態異常の値（§5、段階④）。版32以前は読み戻した後に満タンで埋める（restore_checkpoint）。
		//   （版32は原作式の技の弾 #1493 が先に使った）
		if (io.version >= 33) io(v.vt_status);
		// 版35：原作式の技の slide（#1690）。
		if (io.version >= 35) io(v.classic_slide);
		// 版35：原作式の召喚（#1583）。
		if (io.version >= 35) io(v.classic_summon_level, v.classic_summons, v.classic_specials);
		if (io.version >= 35) io(v.classic_chain_summons);   // 弾から出た召喚の数（#2243）
		// 版35：動き方の状態（#1813）。
		if (io.version >= 35) io(v.mv);
		// 版35：gun_delay の残り（#1824）。
		if (io.version >= 35) io(v.classic_gun_wait);
		// 版35：delay の待ちの残り（#1862）。
		if (io.version >= 35) io(v.classic_wait);
		if (io.version >= 35) io(v.classic_slow_time, v.classic_slow_per);   // 技中移動力（#1877）
		if (io.version >= 35) io(v.classic_knock);   // 吹き飛ばし（#1892）
		if (io.version >= 35) io(v.classic_suck_used);   // 吸血で戻した量（#1894）
		if (io.version >= 35) io(v.classic_charge, v.classic_charge_walk);   // 突撃の溜め（#1929）
		if (io.version >= 35) io(v.retreating, v.home);   // 逃げる（#1992）
		if (io.version >= 35) io(v.stat_bonus);   // 戦闘中の能力の足し分（#2037）
		if (io.version >= 35) io(v.classic_special_uses);   // 必殺技の技ごとの回数（#2140）
	}
	template <class A> static void record(A &io, const Unit &v) { record_unit(io, v); }
	template <class A> static void record(A &io, Unit &v) { record_unit(io, v); }
	template <class A, class T> static void record_squad(A &io, T &v) {
		io(v.form, v.hold, v.id, v.team, v.leader, v.members,
				v.facing, v.goal, v.order, v.target_squad, v.path, v.path_i, v.path_tick, v.manual, v.alive);
		if (io.version >= 17) io(v.withdrawn);
		if (io.version >= 18) io(v.follow_person, v.follow_target);
		// 版35：動き方の型と状態（#1813）。
		if (io.version >= 35) io(v.mv);
	}
	template <class A> static void record(A &io, const Squad &v) { record_squad(io, v); }
	template <class A> static void record(A &io, Squad &v) { record_squad(io, v); }
	CHECKPOINT_RECORD(Battle::TerrainCell, v.ground, v.cover)
	template <class A, class T> static void record_summon_order(A &io, T &v) {
		io(v.caster, v.part, v.count, v.anchor, v.first_pick, v.due, v.chain);
		if (io.version >= 35) io(v.picks, v.spots);   // 発動の時に決めた兵種と場所
		if (io.version >= 35) io(v.death_line);       // 倒れたときの技の注文（#2244）
	}
	template <class A> static void record(A &io, const Battle::ClassicSummonOrder &v) { record_summon_order(io, v); }
	template <class A> static void record(A &io, Battle::ClassicSummonOrder &v) { record_summon_order(io, v); }
#undef CHECKPOINT_RECORD
#undef CHECKPOINT_RECORD_V2
#undef CHECKPOINT_CAST_RECORD

	template <class A, class B>
	static void fields(A &io, B &b) {
		io(b.W, b.H, b.tick, b.winner, b.rules, b.rng, b.auto_team[0], b.auto_team[1], b.auto_team[2]);
		io(b.hts, b.walk, b.move_cost, b.terrain_fx, b.borders, b.step_limit, b.drop_limit,
				b.terrain_cells, b.cell_kind, b.gate_team, b.extra, b.zones, b.hazards, b.types,
				b.effect_defs, b.terrain_kinds);
		io(b.units, b.squads, b.shots, b.piercings, b.ricochets, b.chains, b.fields,
				b.has_fixed_strikes, b.has_ally_healers, b.has_projectile_volleys,
				b.pending_area_bursts, b.pending_summons);
		if (io.version >= 13) io(b.deadline_override);
		if (io.version >= 16) io(b.defeated_skills_enabled);
		if (io.version >= 23) io(b.arcs);
		if (io.version >= 32) {
			io(b.classic.shots, b.classic.next_id, b.classic.next_cast, b.classic.cast_counts, b.classic.first_cast,
					b.classic.frame_count);
		}
		if (io.version >= 34) io(b.classic_lua_graphs, b.classic_lua_parts);
		if (io.version >= 35) io(b.classic_summon_orders);   // 召喚の光が着くのを待つ注文（#2243）
		// 軍の印の元になる最初の自軍の戦力（cavalry_range、#2425）。版35の末尾に足しただけ（版は上げない）。
		//   これが無い古い版35の保存は、読む量が足りず「読めない」で失敗する（残りバイトの検査）。
		if (io.version >= 35) io(b.army_cav_base);
		// 突撃の駆け込みの途中で出す次の部品の予約（charge_dash、#2425 ⑦）。版35の末尾に足しただけ（版は上げない）。
		if (io.version >= 35) {
			for (auto &u : b.units) io(u.classic_slide.pending, u.classic_slide.pending_target, u.classic_slide.pending_aim);
		}
		// 物が弾を止める・守るマス（#3117・#3118）。版35の末尾に足しただけ（版は上げない）。
		if (io.version >= 35) io(b.shot_block, b.shot_cover);
		// 橋の上と下の足場（#49）：下の面の元の値とユニットの lv。版35の末尾に足しただけ（版は上げない）。
		//   道の下ごしらえ（under_of・under_edges）は読んだ後に build_under で作り直す。
		if (io.version >= 35) {
			io(b.under_cells, b.under_h, b.under_nm, b.under_walk, b.under_cost, b.under_speed, b.under_fall_pending);
			for (auto &u : b.units) io(u.lv);
			// 隊長の面まで歩く兵の道（follow_leader_face）。下の面がある戦闘だけ書く（無い戦闘の保存の中身は変えない）。
			if (!b.under_cells.empty()) {
				for (auto &u : b.units) io(u.face_path, u.face_path_i, u.face_path_tick);
			}
		}
		// 貫通・跳ね返りの弾の、撃った時の線の高さと面（#3117・#49）。物か下を通れる橋がある戦闘だけ書く
		//   （無い戦闘の保存の中身は変えない）。版35の末尾に足しただけ（版は上げない）。
		if (io.version >= 35 && (!b.shot_block.empty() || !b.under_cells.empty())) {
			for (auto &shot : b.piercings) io(shot.eye, shot.layer);
			for (auto &shot : b.ricochets) io(shot.eye, shot.layer);
			// 原作式の弾の、撃った時の線の高さと面（同じ条件・同じ版35の末尾）
			for (auto &shot : b.classic.shots) io(shot.eye, shot.layer);
			// 止められた弾が当たる物のマス（#3117 の続き）と、追いかける弾・連鎖の弾の止められたマス（同じ条件・同じ版35の末尾）
			io(b.shot_owner);
			for (auto &shot : b.shots) io(shot.stop_cell);
			for (auto &shot : b.chains) io(shot.stop_cell);
			// 爆風が壁を越えない物の爆発の印と、瓦礫の体力・守り（#3117 の続き。同じ条件・同じ版35の末尾）
			for (auto &hazard : b.hazards) io(hazard.walls);
			io(b.rubble_hp, b.rubble_armor);
		}
	}

	struct Writer {
		std::vector<uint8_t> bytes;
		bool valid = true;
		uint32_t version = VERSION;

		template <class... T> void operator()(const T &...values) {
			(field(values), ...);
		}

		template <class T> void field(const T &value) {
			if (!valid) return;
			if constexpr (std::is_same_v<T, bool>) {
				field(static_cast<uint8_t>(value));
			} else if constexpr (Scalar<T>::value) {
				static_assert(sizeof(T) == sizeof(Bits<T>));
				if (bytes.size() > MAX_BYTES - sizeof(T)) {
					valid = false;
					return;
				}
				Bits<T> bits;
				std::memcpy(&bits, &value, sizeof(T));
				for (size_t i = 0; i < sizeof(T); ++i) {
					bytes.push_back(static_cast<uint8_t>(bits >> (i * 8)));
				}
			} else {
				record(*this, value);
			}
		}

		template <class T> void field(const std::vector<T> &values) {
			if (values.size() > MAX_ITEMS) {
				valid = false;
				return;
			}
			field(static_cast<uint32_t>(values.size()));
			for (const T &value : values) {
				if (!valid) break;
				field(value);
			}
		}
		template <class T, size_t N> void field(const std::array<T, N> &values) {
			for (const T &value : values) field(value);
		}
		template <class T, class U> void field(const std::pair<T, U> &value) {
			(*this)(value.first, value.second);
		}
	};

	struct Reader {
		const uint8_t *bytes;
		size_t remaining;
		bool valid = true;
		uint32_t version = VERSION;

		template <class... T> void operator()(T &...values) {
			(field(values), ...);
		}

		template <class T> void field(T &value) {
			if (!valid) return;
			if constexpr (std::is_same_v<T, bool>) {
				uint8_t next = 0;
				field(next);
				if (next > 1) valid = false;
				value = next != 0;
			} else if constexpr (Scalar<T>::value) {
				static_assert(sizeof(T) == sizeof(Bits<T>));
				if (remaining < sizeof(T)) {
					valid = false;
					return;
				}
				uint64_t raw = 0;
				for (size_t i = 0; i < sizeof(T); ++i) {
					raw |= static_cast<uint64_t>(bytes[i]) << (i * 8);
				}
				const Bits<T> bits = static_cast<Bits<T>>(raw);
				std::memcpy(&value, &bits, sizeof(T));
				bytes += sizeof(T);
				remaining -= sizeof(T);
				if constexpr (std::is_floating_point_v<T>) {
					valid = std::isfinite(value);
				}
			} else {
				record(*this, value);
			}
		}

		template <class T> void field(std::vector<T> &values) {
			uint32_t count = 0;
			field(count);
			if (!valid || count > MAX_ITEMS || count > remaining) {
				valid = false;
				return;
			}
			if constexpr (Scalar<T>::value) {
				if (count > remaining / sizeof(T)) {
					valid = false;
					return;
				}
				values.resize(count);
				for (T &value : values) field(value);
			} else {
				// 壊れた件数を読んだだけで巨大な配列を確保しない。
				for (uint32_t i = 0; i < count && valid; ++i) {
					T value{};
					field(value);
					if (valid) values.push_back(std::move(value));
				}
			}
		}
		template <class T, size_t N> void field(std::array<T, N> &values) {
			for (T &value : values) field(value);
		}
		template <class T, class U> void field(std::pair<T, U> &value) {
			(*this)(value.first, value.second);
		}
	};

	static bool valid_impact_field(const GroundFieldDef &field) {
		return field.radius >= 0.25f && field.radius <= 8.0f && field.duration >= 0.1 && field.duration <= 20.0
				&& field.interval >= 0.1 && field.interval <= 5.0 && field.interval <= field.duration
				&& field.atk_factor >= 0.05f && field.atk_factor <= 10.0f;
	}

	static bool valid_orbit(const GroundFieldDef &field) {
		return (field.orbit_radius == 0 && field.orbit_period == 0) ||
				(field.orbit_radius >= 0.5f && field.orbit_radius <= 12.0f &&
						field.orbit_period >= 0.2 && field.orbit_period <= 10.0 && valid_impact_field(field));
	}

	static bool validate(const Battle &b) {
		if (b.W < 1 || b.H < 1 || b.W > 2048 || b.H > 2048
				|| b.tick < 0 || b.tick > std::numeric_limits<int>::max() - 10000
				|| b.winner < -1 || b.winner > 2 || b.rules.tick_rate < 1
				|| b.rules.tick_rate > 1000 || b.rules.retarget_interval_ticks < 1
				|| b.deadline_override < -1 || b.deadline_override > std::max(b.rules.time_limit_ticks, 3600 * b.rules.tick_rate)
				|| (b.rng.inc & 1) == 0 || b.extra.size() > 40) return false;
		for (const Unit &u : b.units) {   // 突撃の駆け込みの予約（部品の番号の範囲は、部品の表を戻した後で見る）
			const ClassicSlide &s = u.classic_slide;
			if (s.pending < -1 || s.pending_target < -1 || s.pending_target >= (int)b.units.size() ||
					!std::isfinite(s.pending_aim.x) || !std::isfinite(s.pending_aim.y)) return false;
		}
		if (b.rubble_hp.size() != b.rubble_armor.size() || b.rubble_hp.size() > b.units.size()) return false;   // 瓦礫（#3117 の続き）
		for (size_t k = 0; k < b.rubble_hp.size(); k++) {
			if (!std::isfinite(b.rubble_hp[k]) || !std::isfinite(b.rubble_armor[k])) return false;
		}
		for (float base : b.army_cav_base) if (!std::isfinite(base) || base < 0.0f) return false;   // 追加の動き方は 40 まで（#1940、battle_sim.gd の MAX_MOVE_TYPES）
		const size_t cells = static_cast<size_t>(b.W) * b.H;
		auto grid = [cells](const auto &values) { return values.size() == cells; };
		auto optional_grid = [&](const auto &values) { return values.empty() || grid(values); };
		auto bad_cost = [](int cost) { return cost <= 0 || cost > 100000; };
		auto bad_height = [](int height) { return height < -65536 || height > 65536; };
		if (!grid(b.hts) || !grid(b.walk) || !grid(b.move_cost) || !grid(b.terrain_fx)
				|| !optional_grid(b.terrain_cells) || !optional_grid(b.cell_kind)
				|| !optional_grid(b.gate_team) || !optional_grid(b.borders)
				|| !optional_grid(b.shot_block) || !optional_grid(b.shot_cover)
				|| std::any_of(b.hts.begin(), b.hts.end(), bad_height)
				|| b.step_limit.size() != b.drop_limit.size()
				|| b.step_limit.size() > b.extra.size() + 2
				|| std::any_of(b.move_cost.begin(), b.move_cost.end(), bad_cost)) return false;
		// 橋の下の面（#49）：マスは昇順で重ならない・並びの長さが合う・lv は 0〜2
		const size_t under_n = b.under_cells.size();
		if (b.under_h.size() != under_n || b.under_nm < 0 || b.under_nm > 64
				|| b.under_walk.size() != under_n * (size_t)b.under_nm || b.under_cost.size() != under_walk_size(b)
				|| b.under_speed.size() != under_walk_size(b) || (under_n > 0 && b.under_nm < 1)) return false;
		for (size_t k = 0; k < under_n; k++) {
			const int c = b.under_cells[k];
			if (c < 0 || (size_t)c >= cells || (k > 0 && c <= b.under_cells[k - 1]) || bad_height(b.under_h[k])) return false;
		}
		if (std::any_of(b.under_cost.begin(), b.under_cost.end(), bad_cost)) return false;
		for (float v : b.under_speed) if (!std::isfinite(v) || v < 0.0f) return false;
		for (const Unit &u : b.units) {
			if (u.lv > 2 || u.face_path_i < 0 || u.face_path_i > (int)u.face_path.size()) return false;
		}
		for (const MoveLayer &layer : b.extra) {
			if (!grid(layer.walk) || !grid(layer.cost) || !grid(layer.speed)
					|| std::any_of(layer.cost.begin(), layer.cost.end(), bad_cost)) return false;
		}
		for (const EffectDef &effect : b.effect_defs) {
			if (effect.period_ticks < 1) return false;
		}
		const size_t kinds = b.terrain_kinds.size();
		for (const TerrainKind &kind : b.terrain_kinds) {
			for (const EffectApply &effect : kind.applies) {
				if (!index(effect.def, b.effect_defs.size())) return false;
			}
		}
		for (const Zone &zone : b.zones) {
			if (!optional_index(zone.effect_def, b.effect_defs.size())) return false;
		}
		for (const Hazard &hazard : b.hazards) {   // 流されている間の歩き（#818）・流れ（#817）
			if (hazard.sweep < SWEEP_NONE || hazard.sweep > SWEEP_CARRY || !std::isfinite(hazard.walk_scale)) return false;
			if (hazard.shape < HAZARD_CIRCLE || hazard.shape > HAZARD_FLOW) return false;
			if (!std::isfinite(hazard.front_speed) || !std::isfinite(hazard.width) || !std::isfinite(hazard.strength)
					|| !std::isfinite(hazard.tail)) return false;
			for (const Vec2 &point : hazard.path) {
				if (!std::isfinite(point.x) || !std::isfinite(point.y)) return false;
			}
		}
		for (int kind : b.cell_kind) {
			if (!optional_index(kind, kinds)) return false;
		}
		for (const auto &cell : b.terrain_cells) {
			if (!optional_index(cell.ground, kinds) || !optional_index(cell.cover, kinds)) return false;
		}
		auto valid_move_override = [](float percent) {
			return percent == -1.0f || (percent >= 0.0f && percent <= 100.0f);
		};
		for (const UnitType &type : b.types) {
			if (!index(type.mt, b.extra.size() + 2)
					|| !optional_index(type.summon_wave.unit_type, b.types.size())
					|| !optional_index(type.on_hit_effect, b.effect_defs.size())
					|| !optional_index(type.homing_child_effect, b.effect_defs.size())
					|| (type.homing_child.speed != 0 && (type.homing.speed <= 0 || type.homing_child.speed < 0.1f
					|| type.homing_child.speed > 120 || type.homing_child.distance < 0.1f || type.homing_child.distance > 120
					|| type.homing_child_interval < 0.1 || type.homing_child_interval > 10
					|| type.homing_child_power < 0.05f || type.homing_child_power > 2.0f))
					|| !optional_index(type.flight_field_effect, b.effect_defs.size())
					|| (type.flight_field.radius != 0 && (type.homing.speed <= 0 || !valid_impact_field(type.flight_field)
					|| type.flight_field_interval < 0.1 || type.flight_field_interval > 10))
					|| !optional_index(type.range_end_field_effect, b.effect_defs.size())
					|| type.range_end_field_delay < 0 || type.range_end_field_delay > 10
					|| (type.range_end_field.radius != 0 && (type.homing.speed <= 0 || !valid_impact_field(type.range_end_field)))
					|| !optional_index(type.impact_field_effect, b.effect_defs.size())
					|| type.impact_field_delay < 0 || type.impact_field_delay > 10
					|| (type.impact_field.radius != 0 && (type.homing.speed <= 0 || !valid_impact_field(type.impact_field)))
					|| type.projectile_volley.count < 0 || type.projectile_volley.count > PROJECTILE_VOLLEY_MAX_SHOTS
					|| !std::isfinite(type.projectile_volley.fan_degrees) || type.projectile_volley.fan_degrees < 0
					|| type.projectile_volley.fan_degrees > PROJECTILE_VOLLEY_MAX_FAN_DEGREES
					|| !std::isfinite(type.projectile_volley.move_percent) || type.projectile_volley.move_percent < 0
					|| type.projectile_volley.move_percent > 100
					|| !valid_move_override(type.projectile_volley.windup_move_percent)
					|| !valid_move_override(type.projectile_volley.recovery_move_percent)
					|| !std::isfinite(type.projectile_volley.launch_step)
					|| std::abs(type.projectile_volley.launch_step) > PROJECTILE_VOLLEY_MAX_LAUNCH_STEP
					|| (type.projectile_volley.fan_random && type.projectile_volley.fan_degrees == 0)
					|| (type.projectile_volley.fan_degrees > 0 && (type.homing.speed > 0
					|| (type.piercing.speed <= 0 && type.ricochet.speed <= 0)))
					|| !valid_orbit(type.ground_field) || (type.ground_field.is_orbiting() && !type.ranged)
					|| type.area_burst.arc_height < 0 || type.area_burst.arc_height > 64
					|| (type.area_burst.arc_drop && type.area_burst.arc_height < 1)
					|| (type.area_burst.arc_height > 0 && (type.area_burst.arc_height < 1
							|| type.area_burst.windup <= 0 || type.area_burst.windup > 10 || type.area_burst.pulse_count != 1
							|| type.area_burst.radius <= 0 || type.area_burst.radius > 8))
					|| (type.piercing.rehit_distance != 0 && (!type.ranged || type.piercing.rehit_distance < 0.05
							|| type.piercing.rehit_distance > 20 || type.piercing.speed < 0.1f || type.piercing.speed > 120
							|| type.piercing.distance < 0.1f || type.piercing.distance > 120))
					|| type.piercing.max_hits < 1 || type.piercing.max_hits > PIERCING_SHOT_MAX_HITS
					|| type.chain.max_hops < 0 || type.chain.max_hops > CHAIN_SHOT_MAX_HOPS) return false;
		}
		for (const UnitType &type : b.types) {
			if (!type.valid_homing_chain()) return false;
			for (const auto &option : type.chain_options) {
				if (!optional_index(option.effect, b.effect_defs.size())) return false;
			}
			for (int channel = 0; channel < 3; ++channel) {
				if (!type.valid_mixed_homing(channel)) return false;
			}
			for (size_t channel = 0; channel < type.field_groups.size(); ++channel) {
				const GroundFieldGroup &group = type.field_groups[channel];
				if (group.options.empty()) continue;
				if (type.homing.speed <= 0 || group.options.size() > HOMING_CHILD_OPTIONS
						|| !(group.time >= (channel == 2 ? 0.1 : 0) && group.time <= 10)
						|| group.mode < CHILD_ORDERED || group.mode > CHILD_TOGETHER) return false;
				for (const GroundFieldOption &option : group.options) {
					if (!valid_impact_field(option.def) || !optional_index(option.effect, b.effect_defs.size())) return false;
				}
			}
			for (const TerminalHomingChildren &group : type.terminal_children) {
				if (group.options.empty()) continue;
				if (type.homing.speed <= 0 || group.options.size() > HOMING_CHILD_OPTIONS
						|| !(group.power >= 0.05f && group.power <= 2.0f)
						|| group.mode < CHILD_ORDERED || group.mode > CHILD_TOGETHER) return false;
				for (const HomingChildOption &option : group.options) {
					const auto &def = option.homing;
					if (!(def.speed >= 0.1f && def.speed <= 120 && def.distance >= 0.1f && def.distance <= 120)
							|| !optional_index(option.effect, b.effect_defs.size())) return false;
				}
			}
			if (type.homing_child_options.empty()) continue;
			if (type.homing_child_options.size() > HOMING_CHILD_OPTIONS || type.homing.speed <= 0
					|| type.homing_child_mode < CHILD_ORDERED || type.homing_child_mode > CHILD_TOGETHER
					|| type.homing_child_interval < 0.1 || type.homing_child_interval > 10
					|| type.homing_child_power < 0.05f || type.homing_child_power > 2.0f) return false;
			for (const HomingChildOption &option : type.homing_child_options) {
				if (option.homing.speed < 0.1f || option.homing.speed > 120 || option.homing.distance < 0.1f
						|| option.homing.distance > 120 || !optional_index(option.effect, b.effect_defs.size())) return false;
			}
		}
		const size_t nu = b.units.size();
		const size_t ns = b.squads.size();
		for (const Unit &u : b.units) {
			if (u.id != &u - b.units.data() || !index(u.type, b.types.size()) || !index(u.squad, ns)
					|| u.chain_occurrences.size() > b.types[u.type].chain_profiles.size()
					|| !index(u.mt, b.extra.size() + 2) || !index(u.team, 3)
					|| (u.alive && !b.in_map(u.pos)) || u.max_hp <= 0 || u.radius < 0
					|| !std::isfinite(u.add_hp) || !std::isfinite(u.add_atk) || !std::isfinite(u.add_def) || !std::isfinite(u.add_speed)
					|| u.person < -1
					|| !std::all_of(u.stat_bonus.begin(), u.stat_bonus.end(), [](float x) { return std::isfinite(x); })
					|| (u.defeat_anchor && (!b.defeated_skills_enabled || u.alive || u.fixed || !b.in_map(u.pos)))
					|| !optional_index(u.target, nu) || !optional_index(u.volley.target, nu)
					|| !optional_index(u.strike.target, nu) || !optional_index(u.summon_source, nu)) return false;
			const size_t types = b.types.size();
			if (!optional_index(u.volley.cast_profile, types) || !optional_index(u.strike.cast_profile, types)
					|| !optional_index(u.area_burst.cast_profile, types) || !optional_index(u.summon_profile, types)
					|| !optional_index(u.summon_source_profile, types) || (u.summon_source_profile >= 0 && u.summon_source < 0)
					|| u.cast_cursors.size() > types || (u.volley.cast_profile >= 0 && !u.volley.active())
					|| (u.strike.cast_profile >= 0 && (u.strike.start_tick < 0 || u.strike.target < 0))
					|| (u.area_burst.cast_profile >= 0 && u.area_burst.start_tick < 0)
					|| (u.summon_profile >= 0 && u.summon_start < 0)) return false;
			for (const CastProfileCursor &cursor : u.cast_cursors) {
				if (!index(cursor.profile, types) ||
						cursor.chains.size() > b.types[cursor.profile].chain_profiles.size()) return false;
			}
			if (u.volley.point_aim) {
				const UnitType &type = b.types[u.volley.cast_profile < 0 ? u.type : u.volley.cast_profile];
				if (u.volley.target != -1 || !b.in_map(u.volley.point) ||
						(type.piercing.speed <= 0 && type.ricochet.speed <= 0) ||
						type.homing.speed > 0 || type.chain.speed > 0 || type.projectile_volley.count < 1 ||
						u.volley.start_tick < 0 || u.volley.start_tick > b.tick ||
						u.volley.remaining < 0 || u.volley.remaining > type.projectile_volley.count ||
						(u.volley.remaining > 0 ? u.volley.next_shot <= b.tick || u.volley.recovery_end != -1
								: u.volley.recovery_end <= b.tick || u.volley.next_shot != -1)) return false;
			}
			for (const ActiveEffect &effect : u.active) {
				if (!index(effect.def, b.effect_defs.size())) return false;
			}
			if (u.mv.escape && !b.in_map(u.mv.escape_to)) return false;
		}
		for (const Squad &sq : b.squads) {
			if (sq.id != &sq - b.squads.data() || !index(sq.team, 3) || !index(sq.leader, nu)
					|| !optional_index(sq.target_squad, ns) || sq.order < ORDER_NONE || sq.order > ORDER_ATTACK
					|| sq.path_i < 0 || static_cast<size_t>(sq.path_i) > sq.path.size()) return false;
			if (!optional_index(sq.follow_person, nu) || !optional_index(sq.follow_target, nu)
					|| (sq.follow_person < 0) != (sq.follow_target < 0)) return false;
			if (!index(sq.mv.style, MOVE_STYLE_COUNT) || !optional_index(sq.mv.target, nu) || sq.mv.delay < -1
					|| sq.mv.timer < -1 || sq.mv.form_timer < -1) return false;
			if (sq.follow_person >= 0) {
				const Squad &target = b.squads[b.units[sq.follow_target].squad];
				if (sq.members.empty() || sq.members.front() != sq.follow_person
						|| target.id == sq.id || target.members.empty() || target.members.front() != sq.follow_target
						|| !sq.manual || b.units[sq.follow_person].fixed || b.units[sq.follow_target].fixed) return false;
			}
			bool evacuated = false;
			for (int member : sq.members) {
				if (!index(member, nu) || b.units[member].squad != sq.id) return false;
				if (sq.withdrawn) {
					const Unit &u = b.units[member];
					if (u.alive || u.fixed || u.hp < 0 || u.hp > u.max_hp
							|| (u.hp > 0 && u.defeat_anchor)) return false;
					evacuated |= u.hp > 0;
				}
			}
			if (sq.withdrawn && (sq.alive || sq.team > 1 || !evacuated)) return false;
		}
		for (const ArcShot &shot : b.arcs) {
			if (!index(shot.source, nu) || !index(shot.type, b.types.size()) || shot.start_tick < 1
					|| shot.start_tick > b.tick || shot.impact_tick <= b.tick
					|| shot.impact_tick - shot.start_tick > 10 * b.rules.tick_rate
					|| !b.in_map(shot.origin) || !b.in_map(shot.landing)
					|| b.types[shot.type].area_burst.arc_height <= 0) return false;
			if (b.types[shot.type].area_burst.arc_drop && (shot.origin.x != shot.landing.x
					|| shot.origin.y != shot.landing.y || shot.start_height != shot.end_height)) return false;
		}
		int child_shots = 0;
		for (const HomingShot &shot : b.shots) {
			if (!index(shot.source, nu) || !index(shot.target, nu) || !optional_index(shot.child_type, b.types.size())
					|| !optional_index(shot.cast_profile, b.types.size())) return false;
			if (shot.chain_option < -1 || !(shot.chain_scale > 0 && shot.chain_scale <= 16)) return false;
			if (shot.child_type < 0) {
				if (shot.child_slot != -1 || shot.chain_option != -1) return false;
			} else if (shot.chain_option >= 0) {
				const auto &options = b.types[shot.child_type].chain_options;
				if (++child_shots > HOMING_CHILD_LIMIT || !index(shot.chain_option, options.size())
						|| options[shot.chain_option].homing.speed <= 0 || shot.child_slot != -1
						|| shot.child_type != (shot.cast_profile < 0 ? b.units[shot.source].type : shot.cast_profile)) return false;
			} else {
				const UnitType &type = b.types[shot.child_type];
				if (++child_shots > HOMING_CHILD_LIMIT || (shot.child_slot == -1
							? type.homing_child.speed <= 0 : type.child_option(shot.child_slot) == nullptr)) return false;
			}
		}
		// 撃った時の線の高さと面（#3117・#49）
		const auto bad_launch = [](float eye, int layer) { return !std::isfinite(eye) || layer < 0 || layer > 2; };
		for (const PiercingShot &shot : b.piercings) {
			if (!index(shot.source, nu) || !optional_index(shot.cast_profile, b.types.size()) || shot.hit_count < 0 || shot.hit_count > PIERCING_SHOT_MAX_HITS
					|| bad_launch(shot.eye, shot.layer)) return false;
			const PiercingDef *def = shot.cast_profile >= 0 ? &b.types[shot.cast_profile].piercing : nullptr;
			const bool repeated = def && def->rehit_distance > 0;
			if (repeated != bool(shot.hit_distances)) return false;
			if (!repeated) continue;
			if (shot.hit_count >= def->max_hits || shot.traveled < 0 || shot.traveled >= def->distance
					|| shot.launched < 1 || shot.launched > b.tick || !b.in_map(shot.origin)) return false;
			const auto &distances = *shot.hit_distances;
			for (int i = 0; i < shot.hit_count; ++i) {
				if (!index(shot.hit_ids[i], nu) || shot.hit_ids[i] == shot.source || distances[i] < 0
						|| distances[i] > shot.traveled || (i > 0 && distances[i] < distances[i - 1])) return false;
				for (int earlier = i - 1; earlier >= 0; --earlier) {
					if (shot.hit_ids[earlier] != shot.hit_ids[i]) continue;
					if (distances[i] < distances[earlier] + def->rehit_distance) return false;
					break;
				}
			}
		}
		for (const RicochetShot &shot : b.ricochets) {
			if (!index(shot.source, nu) || !optional_index(shot.cast_profile, b.types.size()) || shot.bounces_left < 0 || shot.bounces_left > RICOCHET_SHOT_MAX_BOUNCES
					|| bad_launch(shot.eye, shot.layer)) return false;
		}
		for (const ChainShot &shot : b.chains) {
			if (!index(shot.source, nu) || !optional_index(shot.cast_profile, b.types.size()) || !index(shot.target, nu)
					|| shot.hop_index < 0 || shot.hop_index > CHAIN_SHOT_MAX_HOPS) return false;
		}
		// 止められた弾が当たる物（#3117 の続き）：マスの数が合い、番号は −1 かユニットの番号。止められたマスは −1 か地図の中
		{
			const int cells = b.W * b.H;
			if (!b.shot_owner.empty() && (b.shot_owner.size() != (size_t)cells
					|| std::any_of(b.shot_owner.begin(), b.shot_owner.end(), [&](int v) { return v != -1 && !index(v, nu); }))) return false;
			const auto bad_cell = [cells](int c) { return c < -1 || c >= cells; };
			for (const HomingShot &shot : b.shots) if (bad_cell(shot.stop_cell)) return false;
			for (const ChainShot &shot : b.chains) if (bad_cell(shot.stop_cell)) return false;
		}
		int followups = 0;
		for (const GroundField &field : b.fields) {
			if (!index(field.source, nu) || !optional_index(field.cast_profile, b.types.size()) || field.def.interval <= 0.0 || field.def.duration <= 0.0
					|| field.pulse_index < 0 || field.expire_tick < field.start_tick
					|| !valid_orbit(field.def)
					|| (field.def.is_orbiting() && (field.cast_profile < 0 || field.option_slot != -1 || field.chain_option != -1
							|| field.effect_override != GROUND_FIELD_SOURCE_EFFECT || field.start_tick < 1 || field.start_tick > b.tick
							|| field.expire_tick <= b.tick || field.next_tick <= b.tick
							|| field.center.x < -field.def.orbit_radius || field.center.x > b.W + field.def.orbit_radius
							|| field.center.y < -field.def.orbit_radius || field.center.y > b.H + field.def.orbit_radius))
					|| (field.range_end && field.in_flight)
					|| ((field.range_end || field.in_flight) && field.effect_override == GROUND_FIELD_SOURCE_EFFECT)) return false;
			const UnitType &type = b.types[field.cast_profile < 0 ? b.units[field.source].type : field.cast_profile];
			if (field.option_slot != -1) {
				const int channel = field.in_flight ? 2 : int(field.range_end);
				const auto &options = type.field_groups[channel].options;
				if (!index(field.option_slot, options.size()) || field.effect_override == GROUND_FIELD_SOURCE_EFFECT) return false;
			}
			if (field.chain_option < -1 || !optional_index(field.def.next_profile, type.chain_profiles.size())
					|| !(field.followup_power > 0 && field.followup_power <= 16)) return false;
			if (field.chain_option >= 0) {
				const auto &options = type.chain_options;
				if (!index(field.chain_option, options.size()) || options[field.chain_option].field.radius <= 0
						|| field.option_slot != -1 || field.effect_override == GROUND_FIELD_SOURCE_EFFECT) return false;
				const auto &option = options[field.chain_option];
				if (field.def.radius != option.field.radius || field.def.duration != option.field.duration
						|| field.def.interval != option.field.interval || field.def.next_profile != option.field.next_profile
						|| field.effect_override != option.effect) return false;
			} else {
				const int channel = field.in_flight ? 2 : int(field.range_end);
				const GroundFieldDef &definition = field.option_slot >= 0 ?
						type.field_groups[channel].options[field.option_slot].def :
						(field.effect_override == GROUND_FIELD_SOURCE_EFFECT ? type.ground_field :
						(channel == 2 ? type.flight_field : (channel == 1 ? type.range_end_field : type.impact_field)));
				if (field.def.orbit_radius != definition.orbit_radius || field.def.orbit_period != definition.orbit_period) return false;
				if ((definition.next_profile >= 0 || field.def.next_profile >= 0 || field.def.is_orbiting()) &&
						(field.def.next_profile != definition.next_profile || field.def.radius != definition.radius ||
						field.def.interval != definition.interval || field.def.duration != definition.duration ||
						field.def.atk_factor != definition.atk_factor || field.followup_power != 1)) return false;
			}
			if (field.effect_override != GROUND_FIELD_SOURCE_EFFECT &&
					(!optional_index(field.effect_override, b.effect_defs.size()) || (field.chain_option < 0 ? !valid_impact_field(field.def) :
						!(field.def.atk_factor > 0 && field.def.atk_factor <= 160))
					|| field.start_tick > field.next_tick || !b.in_map(field.center) || ++followups > IMPACT_FIELD_LIMIT)) return false;
		}
		return b.pending_area_bursts >= 0 && b.pending_summons >= 0
				&& static_cast<size_t>(b.pending_area_bursts) <= nu && static_cast<size_t>(b.pending_summons) <= nu;
	}

	static void rebuild(Battle &b) {
		b.dt = 1.0f / static_cast<float>(b.rules.tick_rate);
		const int cells = b.W * b.H;
		b.head.assign(cells, -1);
		b.next.assign(b.units.size(), -1);
		for (int layer = 0; layer < static_cast<int>(b.extra.size()) + 2; ++layer) b.build_edges(layer);
		b.build_regions();
		b.a_g.assign(cells, 0);
		b.a_next.assign(cells, -1);
		b.a_seen.assign(cells, 0);
		b.build_under();   // 橋の下の面（#49）の番号・道（無ければ何もしない）
	}

	static size_t under_walk_size(const Battle &b) { return b.under_cells.size() * (size_t)std::max(0, b.under_nm); }
};

std::vector<uint8_t> Battle::capture_checkpoint() const {
	if (W < 1 || H < 1 || W > 2048 || H > 2048 || !scripted_casts.empty()) return {};
	BattleCheckpoint::Writer writer;
	// 新しい予約を使わない戦闘は従来の環境でも読み込める版のまま保存する。
	writer.version = 1;
	for (const UnitType &type : types) {
		if (!type.homing_child_options.empty()) {
			writer.version = std::max(writer.version, uint32_t(7));
		}
		if (type.homing_child.speed > 0) writer.version = std::max(writer.version, uint32_t(6));
		else if (type.flight_field.radius > 0) writer.version = std::max(writer.version, uint32_t(5));
		else if (type.range_end_field.radius > 0) writer.version = std::max(writer.version, uint32_t(4));
		else if (type.impact_field_on_range_end) writer.version = std::max(writer.version, uint32_t(3));
		else if (type.impact_field.radius > 0) writer.version = std::max(writer.version, uint32_t(2));
	}
	for (const UnitType &type : types) {
		for (const GroundFieldGroup &group : type.field_groups) {
			if (!group.options.empty()) writer.version = std::max(writer.version, uint32_t(8));
		}
		for (const TerminalHomingChildren &group : type.terminal_children) {
			if (!group.options.empty()) writer.version = std::max(writer.version, uint32_t(9));
		}
		for (const MixedHomingGroup &group : type.mixed_homing) {
			if (!group.order.empty()) writer.version = std::max(writer.version, uint32_t(10));
		}
		if (!type.chain_profiles.empty()) writer.version = std::max(writer.version, uint32_t(11));
		if (type.has_ground_expiry()) writer.version = 12;
	}
	if (deadline_override >= 0) writer.version = 13;
	for (const Unit &u : units) {
		if (u.volley.point_aim) writer.version = 14;
		if (u.volley.cast_profile >= 0 || u.strike.cast_profile >= 0 || u.area_burst.cast_profile >= 0 ||
				u.summon_profile >= 0 || u.summon_source_profile >= 0 || !u.cast_cursors.empty()) {
			writer.version = 15;
			break;
		}
	}
	const auto explicit_cast = [](const auto &entry) { return entry.cast_profile >= 0; };
	if (writer.version < 15 && (std::any_of(shots.begin(), shots.end(), explicit_cast) ||
			std::any_of(piercings.begin(), piercings.end(), explicit_cast) ||
			std::any_of(ricochets.begin(), ricochets.end(), explicit_cast) ||
			std::any_of(chains.begin(), chains.end(), explicit_cast) ||
			std::any_of(fields.begin(), fields.end(), explicit_cast))) writer.version = 15;
	if (defeated_skills_enabled) writer.version = 16;
	if (std::any_of(squads.begin(), squads.end(), [](const Squad &sq) { return sq.withdrawn; })) writer.version = 17;
	if (std::any_of(squads.begin(), squads.end(), [](const Squad &sq) { return sq.follow_target >= 0; })) writer.version = 18;
	for (const UnitType &type : types) {
		if (type.projectile_volley.launch_step != 0) {
			writer.version = 22;
			break;
		}
		if (type.projectile_volley.move_percent > 0) writer.version = 21;
		else if (type.projectile_volley.fan_random) writer.version = std::max(writer.version, uint32_t(20));
		else if (type.projectile_volley.fan_degrees > 0) writer.version = std::max(writer.version, uint32_t(19));
	}
	for (const UnitType &type : types) {
		if (type.area_burst.arc_drop) {
			writer.version = 24;
			break;
		}
		if (type.area_burst.arc_height > 0) writer.version = 23;
	}
	if (std::any_of(types.begin(), types.end(), [](const UnitType &type) { return type.ground_field.is_orbiting(); })) {
		writer.version = 25;
	}
	if (std::any_of(types.begin(), types.end(), [](const UnitType &type) { return type.piercing.rehit_distance > 0; })) {
		writer.version = 26;
	}
	if (std::any_of(types.begin(), types.end(), [](const UnitType &type) {
			return type.projectile_volley.windup_move_percent >= 0 || type.projectile_volley.recovery_move_percent >= 0;
		})) {
		writer.version = 27;
	}
	// 個別の能力の加算を使う戦闘だけ版28で保存する（使わない戦闘は従来の版のまま）。
	if (std::any_of(units.begin(), units.end(), [](const Unit &u) {
			return u.add_hp != 0.0f || u.add_atk != 0.0f || u.add_def != 0.0f || u.add_speed != 0.0f;
		})) {
		writer.version = 28;
	}
	// 人材の番号を持つユニットがいる戦闘だけ版29で保存する。
	if (std::any_of(units.begin(), units.end(), [](const Unit &u) { return u.person >= 0; })) {
		writer.version = 29;
	}
	// 原作式の技（#1493）を登録した戦闘だけ版32で保存し、動いている弾を書く。
	if (!classic_book.parts.empty()) writer.version = 32;
	// 新方式（rules.combat = "vt"）の戦闘だけ版33で保存し、行動のゲージ（版30）・魔力（版31）・状態異常の値（版33）を書く
	// （旧方式の戦闘は従来の版のまま。版33は版32の弾の欄も含む）。
	if (rules.vt.enabled) writer.version = 33;
	// Lua で作った部品（#1496）がある戦闘だけ版34で保存し、その部品を書く。
	if (!classic_lua_graphs.empty()) writer.version = 34;
	// 原作式の技の戦闘は版35で保存し、#1495 以降に足した原作式の技の欄（動きの型・撃ち手の動き・相殺・倒したときの部品・召喚）も書く。
	// 作者の方針（2026-12-13）：完成前は版を上げず、古い途中保存は読めなくてよい。原作式の技の欄を足すときは、
	// 版35の分岐の中に足すだけにする（版を上げない。互換は公開前に一度だけ固める）。
	// 陣営別の退却では離脱済みの印と出撃位置を保持する。
	if (!classic_book.parts.empty() || rules.vt.has_retreat_destinations) writer.version = 35;
	// 動き方の型（#1813）を ex 以外にした部隊・keep_form の部隊がある戦闘も版35で保存し、型と状態を書く
	// （ex だけの戦闘は従来の版のまま）。
	if (std::any_of(squads.begin(), squads.end(),
			[](const Squad &sq) { return sq.mv.style != MOVE_STYLE_EX || sq.mv.keep_form; })) {
		writer.version = 35;
	}
	// 当たり判定の流され方（#818）を none 以外にした戦闘・流れ（#817）がある戦闘も版35で保存し、その欄を書く。
	if (std::any_of(hazards.begin(), hazards.end(),
			[](const Hazard &hz) { return hz.sweep != SWEEP_NONE || hz.shape == HAZARD_FLOW; })) {
		writer.version = 35;
	}
	// 物が弾を止める・守るマス（#3117・#3118）がある戦闘も版35で保存し、その欄を書く。
	if (!shot_block.empty() || !shot_cover.empty()) writer.version = 35;
	// 橋の上と下の足場（#49）がある戦闘も版35で保存し、その欄を書く。
	if (!under_cells.empty()) writer.version = 35;
	writer(MAGIC, writer.version);
	BattleCheckpoint::fields(writer, *this);
	if (!writer.valid) return {};
	writer(checksum_bytes(writer.bytes.data(), writer.bytes.size()));
	return writer.valid ? std::move(writer.bytes) : std::vector<uint8_t>{};
}

// 途中保存に入らない、登録した型・状態の欄を from から to へ写す（先頭から型 count 個、状態 effects 個。並びは同じ前提）。
// restore_checkpoint（今の値を残す）と adopt_registered（地図切替の後の読み戻しで作る新しい計算、#2817）で同じ欄を使う。
void Battle::keep_registered(const Battle &from, size_t count, size_t effects) {
	Battle &to = *this;
	// 保存しない対象選び・補助の技・目印は、登録し直した今の値を残す。
	for (size_t i = 0; i < count; i++) {
		to.types[i].target = from.types[i].target;
		// 範囲の当たり・回復が対象の指定を使うか（#1792）も型の記録に入らないので、登録した今の値を残す。
		to.types[i].target_enabled = from.types[i].target_enabled;
		to.types[i].ally_buff = from.types[i].ally_buff;
		// friendly_fire も型の記録に入らないので、登録した今の値を残す（以前は復元で 0 に戻っていた）。
		to.types[i].friendly_fire = from.types[i].friendly_fire;
		// 新方式の能力・技の欄も型の記録に入らないので、登録した今の値を残す。
		to.types[i].vt = from.types[i].vt;
		// 動き方の欄（#1813）も型の記録に入らないので、登録した今の値を残す。
		to.types[i].move_tuning = from.types[i].move_tuning;
		// 原作式の技の番号と距離も型の記録に入らないので、登録した今の値を残す（#1493）。
		to.types[i].classic_skill = from.types[i].classic_skill;
		to.types[i].classic_range_min = from.types[i].classic_range_min;
		to.types[i].classic_check = from.types[i].classic_check;
		to.types[i].classic_summon_max = from.types[i].classic_summon_max;
		to.types[i].classic_summon_max_set = from.types[i].classic_summon_max_set;
		to.types[i].test_special_target = from.types[i].test_special_target;
		// 1人に複数の技（#1797）と gun_delay（#1824）も型の記録に入らないので、登録した今の値を残す
		//   （以前は復元でほかの技が消えていた。#1824 の試験で見つけた）。
		to.types[i].classic_alternates = from.types[i].classic_alternates;
		to.types[i].skill_alternates = from.types[i].skill_alternates;   // 新方式のほかの技（#1112）も同じ
		to.types[i].classic_gun_key = from.types[i].classic_gun_key;
		to.types[i].classic_gun_delay = from.types[i].classic_gun_delay;
		to.types[i].classic_opening_summon = from.types[i].classic_opening_summon;
		// 突撃（#1929）も型の記録に入らないので、登録した今の値を残す。
		to.types[i].classic_charge = from.types[i].classic_charge;
		to.types[i].classic_consti = from.types[i].classic_consti;
		// 押し合いの半径（#1990）も型の記録に入らないので、登録した今の値を残す。
		to.types[i].press_radius = from.types[i].press_radius;
		// 逃げる（#1992）も型の記録に入らないので、登録した今の値を残す。
		to.types[i].retreat_at = from.types[i].retreat_at;
		to.types[i].retreat_speed = from.types[i].retreat_speed;
		// 技を使った（合図 HA）も型の記録に入らないので、登録した今の値を残す。
		to.types[i].notify_cast = from.types[i].notify_cast;
		// 召喚の溜めの後に知らせだけ出す（召喚 SA の deferred）も型の記録に入らないので、登録した今の値を残す
		//   （以前は復元で false に戻り、欄 summon の技が C++ の今の道で出ていた。段階 S2 で見つけた）。
		to.types[i].summon_wave.deferred = from.types[i].summon_wave.deferred;
		// 軍の作戦で使う兵の強さ（兵種の strength）も型の記録に入らないので、登録した今の値を残す（#2817 のレビューで見つけた）。
		to.types[i].army_strength = from.types[i].army_strength;
	}
	// 踏みとどまる（合図 HA）は状態の記録に入らないので、登録した今の値を残す。
	for (size_t i = 0; i < effects; i++) to.effect_defs[i].endure = from.effect_defs[i].endure;
}

bool Battle::restore_checkpoint(const uint8_t *data, size_t size) {
	if (data == nullptr || size < 16 || size > MAX_BYTES) return false;
	const size_t payload_size = size - sizeof(uint64_t);
	BattleCheckpoint::Reader tail{data + payload_size, sizeof(uint64_t)};
	uint64_t expected = 0;
	tail(expected);
	if (checksum_bytes(data, payload_size) != expected) return false;
	BattleCheckpoint::Reader reader{data, payload_size};
	uint32_t magic = 0, version = 0;
	reader(magic, version);
	if (!reader.valid || magic != MAGIC || version < 1 || version > VERSION) return false;
	reader.version = version;
	Battle candidate;
	BattleCheckpoint::fields(reader, candidate);
	if (!reader.valid || reader.remaining != 0) return false;
	// 旧版では攻撃を中止して経路を消した後も、通過した点の番号が残っていた。
	for (Squad &sq : candidate.squads) {
		if (sq.order == ORDER_NONE && sq.path.empty() && sq.path_i > 0) sq.path_i = 0;
	}
	if (!BattleCheckpoint::validate(candidate)) return false;
	if (W > 0) {
		// 型は戦闘の途中で後ろに足せる（BATTLE-SUMMON-SKILLS §8）。保存した型の並びは今の並びの先頭と同じでなければならない。
		const size_t saved_types = candidate.types.size();
		if (saved_types > types.size()) return false;
		BattleCheckpoint::Writer before, after;
		if (saved_types == types.size()) {
			before(W, H, rules, types, effect_defs, terrain_kinds);
		} else {
			std::vector<UnitType> head(types.begin(), types.begin() + static_cast<std::ptrdiff_t>(saved_types));
			before(W, H, rules, head, effect_defs, terrain_kinds);
		}
		after(candidate.W, candidate.H, candidate.rules, candidate.types, candidate.effect_defs, candidate.terrain_kinds);
		if (!before.valid || !after.valid || before.bytes != after.bytes) return false;
		// 保存の後に足した型は、今の型をそのまま後ろに並べる（保存の状態のユニットはまだ使っていない）。
		for (size_t i = saved_types; i < types.size(); i++) candidate.types.push_back(types[i]);
		// 保存しない対象選び・補助の技・目印などは、登録し直した今の値を残す（型と状態の並びは上で一致を確かめた）。
		candidate.keep_registered(*this, types.size(), effect_defs.size());
		// 登録した部品は今の表を使い、その後ろに保存した Lua の部品を並べ直す（#1496）。
		candidate.classic_book = classic_book;
		candidate.classic_book.parts.resize(classic_fixed_parts());
		candidate.rules.vt = rules.vt;
		candidate.army_retreat_at = army_retreat_at;   // 全軍の撤退の閾値（開始時に種から決める）も途中保存に入らない（#2825）
		candidate.move_params = move_params;   // 動き方の型の調整値（#1813）も途中保存に入らない
		candidate.target_marks = target_marks;
	}
	// 版30以前の新方式の途中保存には魔力が無いので、型の最大で埋める（旧方式の戦闘では使わない値）。
	if (version < 31 && candidate.rules.vt.enabled) {
		for (Unit &u : candidate.units) {
			if (u.type >= 0 && u.type < (int)candidate.types.size()) u.vt_mp = std::max(0.0f, candidate.types[u.type].vt.mp);
		}
	}
	// 版32以前の新方式の途中保存には状態異常の値が無いので、満タン（掛かっていない）で埋める。
	if (version < 33 && candidate.rules.vt.enabled) {
		for (Unit &u : candidate.units) u.vt_status.fill(candidate.rules.vt.status_hp);
	}
	// 戦場を持たない受け手（W == 0）は、GDScript が部隊・人数を先に確かめるためだけに作る（#2530）。
	// 部品の表が無いので、表の番号に頼る飛んでいる途中の状態は確かめられない。落として残りを読む。
	// 本番の戦闘へ読み戻すとき（W > 0）は、下の確かめをそのまま行う。
	if (W <= 0) {
		candidate.classic.shots.clear();
		candidate.classic_summon_orders.clear();
		candidate.classic_lua_parts.clear();
		candidate.classic_lua_graphs.clear();
		for (Unit &u : candidate.units) u.classic_slide.pending = -1;
	}
	// Lua の部品の組の番号が、登録した部品の後ろに隙間なく並んでいるか確かめてから足す。
	{
		const int fixed = (int)candidate.classic_book.parts.size();
		const int total = fixed + (int)candidate.classic_lua_parts.size();
		if (candidate.classic_lua_parts.size() > (size_t)CLASSIC_LUA_PARTS_MAX) return false;
		int expect = fixed;
		for (const ClassicLuaGraph &g : candidate.classic_lua_graphs) {
			if (g.first != expect || g.count < 1 || g.key.empty()) return false;
			expect += g.count;
		}
		if (expect != total) return false;
		for (const ClassicPart &p : candidate.classic_lua_parts) {
			for (int i = 0; i < CLASSIC_PART_LISTS; i++) {
				for (int n : p.list(i)) {
					if (n < 0 || n >= total) return false;
				}
			}
			candidate.classic_book.parts.push_back(p);
		}
	}
	// 弾の部品・技の番号が今の表の外なら、別の戦闘の保存なので読まない。
	for (const ClassicShot &shot : candidate.classic.shots) {
		if (shot.part < 0 || shot.part >= (int)candidate.classic_book.parts.size() || shot.skill < -1 ||
				shot.skill >= (int)candidate.classic_book.skills.size() ||
				!std::isfinite(shot.eye) || shot.layer < -1 || shot.layer > 2) {   // 線の高さと面（#3117・#49。−1＝まだ決めていない）
			return false;
		}
	}
	for (const Unit &u : candidate.units) {   // 突撃の駆け込みの次の部品の予約（charge_dash）
		if (u.classic_slide.pending >= (int)candidate.classic_book.parts.size()) return false;
	}
	// 召喚の光を待つ注文（#2243）も、呼び手・部品の番号が今の表の中か確かめる。
	for (const ClassicSummonOrder &order : candidate.classic_summon_orders) {
		if (order.caster < 0 || order.caster >= (int)candidate.units.size() || order.part < 0 ||
				order.part >= (int)candidate.classic_book.parts.size() || order.count < 1 ||
				order.picks.size() != order.spots.size() || (int)order.picks.size() > order.count) {
			return false;
		}
		for (int pick : order.picks) {
			if (pick < 0 || pick >= (int)candidate.types.size()) return false;
		}
	}
	candidate.has_classic_slides = std::any_of(candidate.units.begin(), candidate.units.end(),
			[](const Unit &u) { return u.classic_slide.active(); });
	candidate.has_classic_knocks = std::any_of(candidate.units.begin(), candidate.units.end(),
			[](const Unit &u) { return u.classic_knock.active(); });
	candidate.has_ally_buffers = std::any_of(candidate.types.begin(), candidate.types.end(),
			[](const UnitType &t) { return t.ally_buff.enabled; });
	BattleCheckpoint::rebuild(candidate);
	*this = std::move(candidate);
	return true;
}

// 地図切替の後の途中保存を読むとき（#2817）、開始時の状態から作った新しい計算 this へ、今の戦闘 from が登録した
// 途中保存に入らない型・状態の欄と、規則の新方式の欄・動き方の調整値を写す。型と状態は this にある数だけ
// （開始時の並びは今の並びの先頭と同じ）。原作式の技の表（classic_book）は写さない（呼び出しを繰り返して作る、#2770）。
void Battle::adopt_registered(const Battle &from) {
	keep_registered(from, std::min(types.size(), from.types.size()), std::min(effect_defs.size(), from.effect_defs.size()));
	rules.vt = from.rules.vt;
	move_params = from.move_params;
	army_retreat_at = from.army_retreat_at;   // 全軍の撤退の閾値（#2825）
	// 目印（target_marks）は写さない。新しい計算の _register_target_select が登録し直す。
}

} // namespace vx
