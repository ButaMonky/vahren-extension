// 飛び道具：弾・ビーム・貫通・跳ね返り・連鎖・範囲の爆発・地面に残る効果。
// ・launch_projectile：撃つ（連射は advance_projectile_volley）。
// ・弾の種類ごとに advance_*（追いかける弾・貫通・跳ね返り・連鎖・放物線・範囲・地面の効果）が1刻みに1回動かす。
// ・新しい弾の種類を足すとき：弾の入れ物（battle_core.h の Battle の配列）と advance_xxx を足し、
//   battle_core.cpp の step に「あれば動かす」の1行を足す。既存の弾の関数は変えなくてよい。
// 原作式の技の弾は別の仕組み（battle_classic.cpp と classic_core.cpp）。
// 全体の地図（どのファイルに何があるか・1刻みの順番・部品の足し方）：docs/battle-code-map.md
#include "battle_internal.h"
#include <type_traits>

namespace vx {

// 狙う相手へ飛ぶ弾の飛べる距離。発射の時に相手までの線を見て、物（blocks_shots）に止められるならそこまでにする（#3117）。
//   追いかける弾は途中で曲がるが、線は発射の時の1本だけを見る（弾ごと・刻みごとに調べない）。
//   from は撃つ兵（連鎖の弾が飛び移るときは、当たった兵）。線の高さは立つ面の高さ（橋の下 #49 なら地面）。
//   橋の下が関わる線が板などに当たるなら、相手の体に届く少し手前で終わらせる（相手の立つマスの板も相手の手前にある）。
//   stop_cell：飛べる距離の中で止められるなら止めたマス、そうでなければ −1（弾が尽きたときに止めた物へ当てるのに使う）。
float Battle::shot_reach(const Unit &from, int target, float distance, int *stop_cell) {
	if (stop_cell) *stop_cell = -1;
	if (target < 0) return distance;
	const Unit &aim = units[target];
	int cell = -1;
	double blocked = shot_block_units(from, aim, &cell);
	if (!(blocked < std::numeric_limits<double>::infinity())) return distance;
	if (has_under() && (from.lv == 2 || aim.lv == 2)) {
		blocked = std::min(blocked, std::max(0.0, (double)from.pos.distance_to(aim.pos) - aim.radius - 0.05));
	}
	if (blocked < from.pos.distance_to(aim.pos)) shots_blocked++;
	if (!(blocked < distance)) return distance;
	if (stop_cell) *stop_cell = cell;
	return (float)blocked;
}

// 弾種を選んだあと、単発も連射中の一発も同じ飛び道具を作る。
void Battle::launch_projectile(const Unit &source, int target, const UnitType &type, int profile, double angle) {
	Vec2 launch_facing = source.facing;
	ProjectileLaunchKind kind;
	if (type.homing.speed > 0) {
		HomingShot shot{source.id, target, tick, source.pos, 0, -1, -1, -1, 1, profile};
		shot.left = shot_reach(source, target, type.homing.distance, &shot.stop_cell);
		shots.push_back(shot);
		kind = ProjectileLaunchKind::homing;
	} else if (type.piercing.speed > 0 || type.ricochet.speed > 0) {
		Vec2 direction = source.facing.normalized();
		if (direction.length_sq() == 0.0f) {
			direction = {1, 0};
		}
		if (angle != 0) {
			const double c = std::cos(angle), s = std::sin(angle);
			direction = {float(direction.x * c - direction.y * s), float(direction.x * s + direction.y * c)};
			launch_facing = direction;
		}
		if (type.piercing.speed > 0) {
			PiercingShot shot{source.id, tick, source.pos, direction, 0, 0, {}, profile, nullptr};
			shot.eye = (float)shot_eye_at(source.pos, source);   // 撃った時の高さと面（橋の下 #49 なら地面）
			shot.layer = source.lv;
			if (type.piercing.rehit_distance > 0) {
				shot.cast_profile = profile < 0 ? source.type : profile;
				shot.hit_distances = std::make_unique<std::array<double, PIERCING_SHOT_MAX_HITS>>();
			}
			piercings.push_back(std::move(shot));
			kind = ProjectileLaunchKind::piercing;
		} else {
			ricochets.push_back({source.id, tick, type.ricochet.max_bounces, source.pos.x, source.pos.y,
					type.ricochet.distance, direction, profile, (float)shot_eye_at(source.pos, source), source.lv});
			kind = ProjectileLaunchKind::ricochet;
		}
	} else {
		ChainShot shot{source.id, target, tick, 0, source.pos, 0, {}, profile};
		shot.left = shot_reach(source, target, type.chain.distance, &shot.stop_cell);
		chains.push_back(shot);
		kind = ProjectileLaunchKind::chain;
	}
	if (type.projectile_muzzle || type.record_projectile_launch) {
		launches.push_back({source.id, kind, source.pos, launch_facing, profile});
	}
}

// 最後の一発または中断の刻みから、硬直と元の攻撃間隔をそれぞれ数える。
void Battle::finish_projectile_volley(Unit &source, const UnitType &type) {
	spend_skill(source, type.cooldown * source.m_cooldown);
	const int recovery = projectile_volley_ticks(type.projectile_volley.recovery, rules.tick_rate);
	if (recovery > 0) {
		source.volley.next_shot = -1;
		source.volley.remaining = 0;
		source.volley.recovery_end = tick + recovery;
	} else {
		source.volley = {};
	}
}

void Battle::advance_projectile_volley(Unit &source, const UnitType &type) {
	ProjectileVolley &volley = source.volley;
	const ProjectileVolleyDef &def = type.projectile_volley;
	while (volley.remaining > 0 && tick >= volley.next_shot) {
		const Unit *target = volley.point_aim ? nullptr : &units[volley.target];
		const bool in_reach = target ? target->alive && target->team != source.team && can_attack(source, *target, 0, false, volley.cast_profile)
				: can_aim_at(source, volley.point, volley.cast_profile);
		if (source.fixed || !in_reach) {
			finish_projectile_volley(source, type);
			return;
		}
		const Vec2 direction = (target ? target->pos : volley.point) - source.pos;
		if (direction.length_sq() > 0.0f) {
			source.set_facing(direction.normalized());
		}
		// 弾の向きだけを照準の両側へ振る。使用者の向きと射程判定は照準を使う。
		const int shot = def.count - volley.remaining;
		double arc = 0;
		if (def.fan_random) {
			arc = double(rng.randf()) - 0.5;
		} else if (def.count > 1) {
			arc = double(shot) / (def.count - 1) - 0.5;
		}
		const double angle = arc * def.fan_degrees * (3.14159265358979323846 / 180.0);
		launch_projectile(source, volley.target, type, volley.cast_profile, angle);
		// 時間差では初弾の後、一斉射では全弾が同じ発射点から出た後に動かす。
		const bool step_after_shot = def.interval == 0 ? volley.remaining == 1 : shot == 0;
		if (step_after_shot && def.launch_step != 0 && source.alive && direction.length_sq() > 0) {
			const float clearance = target ? source.radius + target->radius : 0;
			const float travel = std::min(def.launch_step, std::max(0.0f, direction.length() - clearance));
			const Vec2 goal = source.pos + source.facing * travel;
			if (lunge_path_open(source, goal) && walk[cidx(goal)] != 2) {
				source.pos = goal;
			}
		}
		if (--volley.remaining == 0) {
			finish_projectile_volley(source, type);
			return;
		}
		// 総経過時間を毎回丸め、連射間隔の丸め誤差を持ち越さない。
		const int index = def.count - volley.remaining;
		volley.next_shot = volley.start_tick + projectile_volley_ticks(def.windup + index * def.interval, rules.tick_rate);
	}
}

enum class Flight { moving, hit, expired };

static Flight fly_toward(Vec2 &pos, float &left, const Unit &target, float requested) {
	const Vec2 direction = target.pos - pos;
	const float center = direction.length();
	const float gap = std::max(0.0f, center - target.radius);
	const float travel = std::min(left, requested);
	if (gap <= travel) {
		return Flight::hit;
	}
	pos = pos + direction * (travel / center);
	left -= travel;
	return left > 0.0f ? Flight::moving : Flight::expired;
}

// 発射からの秒数で丸める。端数を含む周期を整数刻みに固定しない。
static bool flight_interval_elapsed(int age, double period) {
	return std::floor((age + 1e-7) / period) > std::floor((age - 1 + 1e-7) / period);
}

// 発射順で動かし、相手の移動が済んだ位置まで追う。消えた相手を選び直さない。
// 指定技を初めて使った人材にだけ、その技専用の派生順を持たせる。
static CastProfileCursor &profile_cursor(Unit &source, int profile) {
	for (auto &entry : source.cast_cursors) {
		if (entry.profile == profile) return entry;
	}
	source.cast_cursors.push_back({profile, {}, {}, {}});
	return source.cast_cursors.back();
}

void Battle::advance_homing_shots() {
	size_t kept = 0;
	int child_count = -1;
	const auto count_children = [&]() {
		if (child_count < 0) {
			child_count = (int)std::count_if(shots.begin(), shots.end(), [](const HomingShot &entry) {
				return entry.child_type >= 0;
			});
		}
	};
	std::vector<HomingShot> children;
	std::vector<int> victims;
	for (HomingShot shot : shots) {
		Unit &source = units[shot.source];
		Unit &target = units[shot.target];
		if (!target.alive || target.team == source.team) {
			continue;
		}
		if (shot.launched != tick) {
			const bool child = shot.child_type >= 0;
			const int type_index = child ? shot.child_type : (shot.cast_profile < 0 ? source.type : shot.cast_profile);
			const UnitType &type = types[type_index];
			const HomingChildOption *option = child ? type.child_option(shot.child_slot) : nullptr;
			const HomingChainOption *chain = shot.chain_option >= 0 ? &type.chain_options[shot.chain_option] : nullptr;
			const HomingDef &def = chain ? chain->homing : (option ? option->homing : (child ? type.homing_child : type.homing));
			Flight result = fly_toward(shot.pos, shot.left, target, def.speed * dt);
			// 物・橋の板に止められた弾（#3117 の続き。子の弾は止められない）：止まる所まで飛んで尽きたら、そこで当たったものとして扱う。
			//   相手の代わりに止めた物（体力のある物だけ）に当て、当たりで起きること（impact_radius・地面の効果・子の弾）は止まった所で起きる。
			const bool walled = result == Flight::expired && shot.stop_cell >= 0 && !child;
			const int struck = walled ? shot_struck(source, shot.stop_cell, shot.cast_profile) : target.id;
			if (walled) result = Flight::hit;
			const Vec2 landing = walled ? shot.pos : target.pos;
			if (child) {
				const float child_power = chain ? shot.chain_scale : type.child_power(shot.child_slot);
				const int effect = chain ? chain->effect : (option ? option->effect : type.homing_child_effect);
				if (result == Flight::hit) {
					const int flags = HIT_HOMING_CHILD | ((shot.child_slot + 1) << HOMING_CHILD_SLOT_SHIFT)
							| ((shot.chain_option + 1) << HOMING_CHAIN_SLOT_SHIFT);
					attack(source, target, true, child_power, flags, effect, shot.cast_profile);
					if (def.impact_radius > 0) {
						area_victims(source, landing, def.impact_radius, target.id, victims, shot.cast_profile, target.lv);
						const float factor = child_power * def.impact_factor;
						const float power = std::max(1.0f, unit_stat(source, type, STAT_ATTACK) * source.m_atk * factor);
						impacts.push_back({landing, def.impact_radius, power, -1, true});
						for (int id : victims) {
							attack(source, units[id], true, factor, HIT_SECONDARY | flags, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
						}
					}
				}
				const int profile = chain ? chain->next_profile :
						(option ? option->next_profile : type.homing_child_next_profile);
				if (profile >= 0) {
					count_children();
					const int channel = result == Flight::hit ? 0 : (result == Flight::expired ? 1 : 2);
					emit_homing_chain(shot.source, shot.child_type, shot.target, channel == 0 ? landing : shot.pos,
							profile, channel, tick - shot.launched, child_power, child_count, children, victims, shot.cast_profile);
				}
				if (result == Flight::moving) shots[kept++] = shot;
				continue;  // 子弾は親の派生を繰り返さない。
			}
			const int channel = result == Flight::hit ? 0 : (result == Flight::expired ? 1 : 2);
			const bool mixed = !type.mixed_homing[channel].order.empty();
			const int options = (int)type.homing_child_options.size();
			const double child_period = type.homing_child_interval * rules.tick_rate;
			const int age = tick - shot.launched;
			if (!mixed && result == Flight::moving && (options > 0 || type.homing_child.speed > 0)
					&& flight_interval_elapsed(age, child_period)) {
				count_children();
				if (child_count < HOMING_CHILD_LIMIT) {
					int first = -1;
					int last = -1;
					if (options > 0) {
						if (type.homing_child_mode == CHILD_TOGETHER) {
							first = 0;
							last = options - 1;
						} else {
							const int occurrence = (int)std::floor((age + 1e-7) / child_period) - 1;
							first = type.homing_child_mode == CHILD_RANDOM
									? (int)((uint64_t(rng.next_u32()) * options) >> 32) : occurrence % options;
							last = first;
						}
					}
					// 同時発射を一部だけ出さない。全候補を置ける枠がある場合だけ実行する。
					if (last - first + 1 <= HOMING_CHILD_LIMIT - child_count) {
						for (int slot = first; slot <= last; ++slot) {
							const HomingDef &next = slot < 0 ? type.homing_child : type.homing_child_options[slot].homing;
							children.push_back({shot.source, shot.target, tick, shot.pos, next.distance, type_index, slot, -1, 1, shot.cast_profile});
							++child_count;
						}
					}
				}
			}
			if (result == Flight::hit && struck >= 0) {
				attack(source, units[struck], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
			} else if (walled && !rubble_hp.empty()) {
				wear_stopping_rubble(source, shot.stop_cell, shot.cast_profile, true);   // 止めた瓦礫を削る
			}
			const GroundFieldGroup &group = type.field_groups[channel];
			if (!mixed && !group.options.empty()) {
				const double period = std::max(1.0, group.time * rules.tick_rate);
				if (channel != 2 || flight_interval_elapsed(age, period)) {
					const int count = (int)group.options.size();
					const uint32_t occurrence = channel == 2 ? (uint32_t)std::floor((age + 1e-7) / period) - 1 :
							(shot.cast_profile < 0 ? source.field_occurrences : profile_cursor(source, shot.cast_profile).fields)[channel]++;
					const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
						return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
					});
					const int needed = group.mode == CHILD_TOGETHER ? count : 1;
					if (needed <= IMPACT_FIELD_LIMIT - reserved) {
						const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
								? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
						const int start = tick + (channel != 2 && group.time > 0
								? ground_field_ticks(group.time, rules.tick_rate) : 0);
						const Vec2 center = channel == 0 ? landing : shot.pos;
						for (int slot = first; slot < first + needed; ++slot) {
							const GroundFieldOption &option = group.options[slot];
							const int expiry = start + ground_field_ticks(option.def.duration, rules.tick_rate);
							fields.push_back({source.id, start, expiry, start, 0, center, option.def,
									option.effect, channel == 1, channel == 2, slot, -1, 1, shot.cast_profile});
						}
					}
				}
			} else if (!mixed) {
				const bool range_end = result == Flight::expired && type.range_end_field.radius > 0;
				const bool legacy_trigger = type.impact_field_on_range_end ? result == Flight::expired : result == Flight::hit;
				bool in_flight = false;
				if (result == Flight::moving && type.flight_field.radius > 0) {
					const double period = type.flight_field_interval * rules.tick_rate;
					const int age = tick - shot.launched;
					in_flight = flight_interval_elapsed(age, period);
				}
				const GroundFieldDef &field = in_flight ? type.flight_field :
						(range_end ? type.range_end_field : type.impact_field);
				if ((in_flight || range_end || legacy_trigger) && field.radius > 0) {
					const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
						return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
					});
					if (reserved < IMPACT_FIELD_LIMIT) {
						const double wait = in_flight ? 0 : (range_end ? type.range_end_field_delay : type.impact_field_delay);
						const int delay = wait > 0 ? ground_field_ticks(wait, rules.tick_rate) : 0;
						const int start = tick + delay;
						const int expiry = start + ground_field_ticks(field.duration, rules.tick_rate);
						const Vec2 center = result == Flight::hit ? landing : shot.pos;
						const int effect = in_flight ? type.flight_field_effect :
								(range_end ? type.range_end_field_effect : type.impact_field_effect);
						fields.push_back({source.id, start, expiry, start, 0, center, field, effect, range_end, in_flight, -1, -1, 1, shot.cast_profile});
					}
				}
			}
			if (result == Flight::hit && def.impact_radius > 0) {
				area_victims(source, landing, def.impact_radius, struck, victims, shot.cast_profile, walled ? source.lv : target.lv);
				const float power = std::max(1.0f, unit_stat(source, type, STAT_ATTACK) * source.m_atk * def.impact_factor);
				impacts.push_back({landing, def.impact_radius, power, -1, true});
				for (int id : victims) {
					attack(source, units[id], true, def.impact_factor, HIT_SECONDARY, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				}
			}
			if (mixed) {
				if (channel != 2 || flight_interval_elapsed(age, std::max(1.0, type.mixed_homing[channel].interval * rules.tick_rate))) {
					count_children();
					emit_mixed_homing(shot, channel == 0 ? landing : shot.pos, channel, age, child_count, children, victims);
				}
			} else if (channel < 2 && !type.terminal_children[channel].options.empty()) {
				const TerminalHomingChildren &group = type.terminal_children[channel];
				const int count = (int)group.options.size();
				const int needed = group.mode == CHILD_TOGETHER ? count : 1;
				const uint32_t occurrence = group.mode == CHILD_ORDERED ? (shot.cast_profile < 0 ? source.terminal_child_occurrences :
						profile_cursor(source, shot.cast_profile).terminals)[channel]++ : 0;
				count_children();
				if (needed <= HOMING_CHILD_LIMIT - child_count) {
					const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
							? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
					const Vec2 center = channel == 0 ? landing : shot.pos;
					const float target_gap = std::max(0.0f, center.distance_to(target.pos) - target.radius);
					float fallback_range = 0;
					for (int slot = first; slot < first + needed; ++slot) {
						const float distance = group.options[slot].homing.distance;
						if (!target.alive || target_gap > distance) fallback_range = std::max(fallback_range, distance);
					}
					std::pair<float, int> fallback{std::numeric_limits<float>::infinity(), -1};
					if (fallback_range > 0) {
						area_victims(source, center, fallback_range, target.id, victims);
						for (int id : victims) {
							const Unit &other = units[id];
							const float gap = std::max(0.0f, center.distance_to(other.pos) - other.radius);
							fallback = std::min(fallback, {gap, id});
						}
					}
					for (int slot = first; slot < first + needed; ++slot) {
						const HomingDef &next = group.options[slot].homing;
						int aim = target.alive && target_gap <= next.distance ? target.id : -1;
						if (aim < 0 && fallback.first <= next.distance) aim = fallback.second;
						if (aim < 0) continue;
						const int encoded = (channel + 1) * HOMING_CHILD_OPTIONS + slot;
						children.push_back({source.id, aim, tick, center, next.distance, type_index, encoded, -1, 1, shot.cast_profile});
						++child_count;
					}
				}
			}
			if (result != Flight::moving) {
				continue;
			}
		}
		shots[kept++] = shot;
	}
	shots.resize(kept);
	shots.insert(shots.end(), children.begin(), children.end());
}

bool UnitType::has_ground_expiry() const {
	if (ground_field.next_profile >= 0 || impact_field.next_profile >= 0 ||
			range_end_field.next_profile >= 0 || flight_field.next_profile >= 0) return true;
	for (const auto &group : field_groups) {
		for (const auto &option : group.options) if (option.def.next_profile >= 0) return true;
	}
	for (const auto &option : chain_options) if (option.field.next_profile >= 0) return true;
	return false;
}

bool UnitType::valid_homing_chain() const {
	if (chain_profiles.size() > HOMING_CHAIN_PROFILE_LIMIT || chain_options.size() > HOMING_CHAIN_OPTION_LIMIT) return false;
	const auto known = [&](int id) { return id == -1 || (id >= 0 && id < (int)chain_profiles.size()); };
	if (!known(homing_child_next_profile) || !known(ground_field.next_profile) ||
			!known(impact_field.next_profile) || !known(range_end_field.next_profile) || !known(flight_field.next_profile)) return false;
	for (const auto &group : field_groups) {
		for (const auto &option : group.options) if (!known(option.def.next_profile)) return false;
	}
	for (const auto &option : homing_child_options) if (!known(option.next_profile)) return false;
	for (const auto &group : terminal_children) {
		for (const auto &option : group.options) if (!known(option.next_profile)) return false;
	}
	std::array<int, HOMING_CHAIN_PROFILE_LIMIT> depth{};
	std::array<bool, HOMING_CHAIN_OPTION_LIMIT> seen{};
	for (int profile = 0; profile < (int)chain_profiles.size(); ++profile) {
		const auto &channels = chain_profiles[profile].groups;
		bool has_group = false;
		for (int channel = 0; channel < 3; ++channel) {
			if (channels[channel].size() > 2) return false;
			for (const auto &group : channels[channel]) {
				has_group = true;
				if (group.options.empty() || group.options.size() > HOMING_CHILD_OPTIONS ||
						group.mode < CHILD_ORDERED || group.mode > CHILD_TOGETHER ||
						!(channel == 2 ? group.interval >= 0.1 && group.interval <= 10 : group.interval == 0)) return false;
				for (int index : group.options) {
					if (index < 0 || index >= (int)chain_options.size() || seen[index]) return false;
					seen[index] = true;
					const auto &option = chain_options[index];
					const int next = option.homing.speed > 0 ? option.next_profile : option.field.next_profile;
					if (next < -1 || next >= profile ||
							!(option.delay >= 0 && option.delay <= 10 && (channel != 2 || option.delay == 0))) return false;
					if (option.homing.speed > 0) {
						if (!(option.power >= 0.05f && option.power <= 2 && option.homing.speed >= 0.1f && option.homing.speed <= 120
								&& option.homing.distance >= 0.1f && option.homing.distance <= 120 && option.field.radius == 0
								&& (option.homing.impact_radius == 0 || (option.homing.impact_radius >= 0.05f
								&& option.homing.impact_radius <= 8 && option.homing.impact_factor >= 0.01f
								&& option.homing.impact_factor <= 2)))) return false;
					} else if (!(option.field.radius >= 0.25f && option.field.radius <= 8 && option.field.duration >= 0.1
							&& option.field.duration <= 20 && option.field.interval >= 0.1 && option.field.interval <= 5
							&& option.field.interval <= option.field.duration && option.field.atk_factor >= 0.05f
							&& option.field.atk_factor <= 10 && option.next_profile == -1)) return false;
					depth[profile] = std::max(depth[profile], next < 0 ? 1 : 1 + depth[next]);
				}
			}
		}
		if (!has_group || depth[profile] > HOMING_CHAIN_DEPTH_LIMIT ||
				(depth[profile] == HOMING_CHAIN_DEPTH_LIMIT && profile != ground_field.next_profile)) return false;
	}
	return std::count(seen.begin(), seen.end(), true) == (int)chain_options.size();
}

void Battle::emit_homing_chain(int source_id, int type_index, int target_id, Vec2 center,
		int profile, int channel, int age, float power, int &child_count,
		std::vector<HomingShot> &children, std::vector<int> &victims, int cast_profile) {
	Unit &source = units[source_id];
	const Unit *target = target_id >= 0 ? &units[target_id] : nullptr;
	const bool has_target = target && target->alive && target->team != source.team;
	const UnitType &type = types[type_index];
	const auto &groups = type.chain_profiles[profile].groups[channel];
	for (int group_index = 0; group_index < (int)groups.size(); ++group_index) {
		const auto &group = groups[group_index];
		const double period = std::max(1.0, group.interval * rules.tick_rate);
		if (channel == 2 && !flight_interval_elapsed(age, period)) continue;
		uint32_t occurrence = 0;
		if (group.mode == CHILD_ORDERED) {
			if (channel == 2) occurrence = (uint32_t)std::floor((age + 1e-7) / period) - 1;
			else {
				auto &cursors = cast_profile < 0 ? source.chain_occurrences : profile_cursor(source, cast_profile).chains;
				if (cursors.size() <= (size_t)profile) cursors.resize(profile + 1);
				occurrence = cursors[profile][channel * 2 + group_index]++;
			}
		}
		const int count = (int)group.options.size();
		const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
				? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
		const int end = group.mode == CHILD_TOGETHER ? count : first + 1;
		int field_count = 0;
		float fallback_range = 0;
		const float gap = channel == 2 || !has_target ? 0 : std::max(0.0f, center.distance_to(target->pos) - target->radius);
		for (int index = first; index < end; ++index) {
			const auto &option = type.chain_options[group.options[index]];
			if (option.field.radius > 0) ++field_count;
			else if (!has_target || gap > option.homing.distance) {
				fallback_range = std::max(fallback_range, option.homing.distance);
			}
		}
		if (end - first - field_count > HOMING_CHILD_LIMIT - child_count) continue;
		if (field_count > 0) {
			const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
				return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
			});
			if (field_count > IMPACT_FIELD_LIMIT - reserved) continue;
		}
		std::pair<float, int> fallback{std::numeric_limits<float>::infinity(), -1};
		if (fallback_range > 0) {
			area_victims(source, center, fallback_range, target_id, victims);
			for (int id : victims) {
				const Unit &other = units[id];
				fallback = std::min(fallback, {std::max(0.0f, center.distance_to(other.pos) - other.radius), id});
			}
		}
		for (int index = first; index < end; ++index) {
			const int slot = group.options[index];
			const auto &option = type.chain_options[slot];
			if (option.field.radius > 0) {
				auto def = option.field;
				def.atk_factor *= power;
				const int start = tick + int(target_id < 0) + (option.delay > 0 ? ground_field_ticks(option.delay, rules.tick_rate) : 0);
				fields.push_back({source_id, start, start + ground_field_ticks(def.duration, rules.tick_rate),
						start, 0, center, def, option.effect, channel == 1, channel == 2, -1, slot, power, cast_profile});
			} else {
				int aim = has_target && gap <= option.homing.distance ? target_id : -1;
				if (aim < 0 && fallback.first <= option.homing.distance) aim = fallback.second;
				if (aim < 0) continue;
				children.push_back({source_id, aim, tick, center, option.homing.distance,
						type_index, -1, slot, power * option.power, cast_profile});
				++child_count;
			}
		}
	}
}

void Battle::emit_mixed_homing(const HomingShot &shot, Vec2 center, int channel, int age,
		int &child_count, std::vector<HomingShot> &children, std::vector<int> &victims) {
	Unit &source = units[shot.source];
	const Unit &target = units[shot.target];
	const int type_index = shot.cast_profile < 0 ? source.type : shot.cast_profile;
	const UnitType &type = types[type_index];
	const MixedHomingGroup &group = type.mixed_homing[channel];
	const int count = (int)group.order.size();
	const double period = std::max(1.0, group.interval * rules.tick_rate);
	const uint32_t occurrence = group.mode != CHILD_ORDERED ? 0 : (channel == 2
			? (uint32_t)std::floor((age + 1e-7) / period) - 1 : (shot.cast_profile < 0 ? source.field_occurrences : profile_cursor(source, shot.cast_profile).fields)[channel]++);
	const int first = group.mode == CHILD_TOGETHER ? 0 : (group.mode == CHILD_RANDOM
			? (int)((uint64_t(rng.next_u32()) * count) >> 32) : (int)(occurrence % count));
	const int end = group.mode == CHILD_TOGETHER ? count : first + 1;
	const int field_count = (int)std::count_if(group.order.begin() + first, group.order.begin() + end, [](int entry) {
		return entry > 0;
	});
	if (end - first - field_count > HOMING_CHILD_LIMIT - child_count) return;
	if (field_count > 0) {
		const auto reserved = std::count_if(fields.begin(), fields.end(), [](const GroundField &field) {
			return field.effect_override != GROUND_FIELD_SOURCE_EFFECT;
		});
		if (field_count > IMPACT_FIELD_LIMIT - reserved) return;
	}

	const int route = channel == 2 ? 0 : channel + 1;
	const float gap = channel == 2 ? 0 : std::max(0.0f, center.distance_to(target.pos) - target.radius);
	float fallback_range = 0;
	if (channel != 2) {
		for (int index = first; index < end; ++index) {
			const int entry = group.order[index];
			if (entry > 0) continue;
			const int slot = route * HOMING_CHILD_OPTIONS - entry - 1;
			const float distance = type.child_option(slot)->homing.distance;
			if (!target.alive || gap > distance) fallback_range = std::max(fallback_range, distance);
		}
	}
	std::pair<float, int> fallback{std::numeric_limits<float>::infinity(), -1};
	if (fallback_range > 0) {
		area_victims(source, center, fallback_range, target.id, victims);
		for (int id : victims) {
			const Unit &other = units[id];
			fallback = std::min(fallback, {std::max(0.0f, center.distance_to(other.pos) - other.radius), id});
		}
	}
	for (int index = first; index < end; ++index) {
		const int entry = group.order[index];
		if (entry > 0) {
			const int slot = entry - 1;
			const GroundFieldOption &option = type.field_groups[channel].options[slot];
			fields.push_back({source.id, tick, tick + ground_field_ticks(option.def.duration, rules.tick_rate),
					tick, 0, center, option.def, option.effect, channel == 1, channel == 2, slot, -1, 1, shot.cast_profile});
		} else {
			const int slot = route * HOMING_CHILD_OPTIONS - entry - 1;
			const HomingDef &next = type.child_option(slot)->homing;
			int aim = target.alive && gap <= next.distance ? target.id : -1;
			if (aim < 0 && fallback.first <= next.distance) aim = fallback.second;
			if (aim < 0) continue;
			children.push_back({source.id, aim, tick, center, next.distance, type_index, slot, -1, 1, shot.cast_profile});
			++child_count;
		}
	}
}

// 歩く処理の区画と分け、ユニットの高さ・通常の索敵には触れない。
float Battle::prepare_projectile_grid() {
	if (projectile_grid_tick == tick) {
		return projectile_max_radius;
	}
	projectile_grid_tick = tick;
	if (projectile_head.size() != head.size()) {
		projectile_head.assign(head.size(), -1);
		projectile_cells.clear();
	}
	for (int cell : projectile_cells) {
		projectile_head[cell] = -1;
	}
	projectile_cells.clear();
	projectile_next.resize(units.size());
	projectile_max_radius = 0;
	for (const Unit &target : units) {
		if (!target.alive) {
			continue;
		}
		const int cell = cidx(target.pos);
		if (projectile_head[cell] == -1) {
			projectile_cells.push_back(cell);
		}
		projectile_next[target.id] = projectile_head[cell];
		projectile_head[cell] = target.id;
		projectile_max_radius = std::max(projectile_max_radius, target.radius);
	}
	return projectile_max_radius;
}

// 発射点から測った、線分と体の円が最初に触れる距離。縁と終点も含む。
double projectile_contact(Vec2 direction, double origin_x, double origin_y,
		double start, double end, Vec2 center, double radius) {
	const double dx = direction.x, dy = direction.y;
	const double x = (double)center.x - origin_x;
	const double y = (double)center.y - origin_y;
	const double scale = dx * dx + dy * dy;
	const double cross = x * dy - y * dx;
	const double discriminant = scale * radius * radius - cross * cross;
	if (discriminant < 0) {
		return end + 1;
	}
	const double along = x * dx + y * dy;
	const double half = std::sqrt(discriminant);
	if ((along + half) / scale < start) {
		return end + 1;
	}
	return std::max(start, (along - half) / scale);
}

// 直進する軸の終点を地図内に収める。
double Battle::straight_projectile_limit(Vec2 origin, Vec2 direction, double distance) const {
	const double dx = direction.x, dy = direction.y;
	if (dx != 0) {
		distance = std::min(distance, ((dx > 0 ? W : 0) - (double)origin.x) / dx);
	}
	if (dy != 0) {
		distance = std::min(distance, ((dy > 0 ? H : 0) - (double)origin.y) / dy);
	}
	return distance;
}

// 貫通弾と光線で候補の絞り込みと接触順を共用する。光線では幅の半分を体の円に足す。
void Battle::straight_projectile_contacts(const Unit &source, Vec2 origin, Vec2 direction, double start,
		double end, double half_width, float max_radius, const PiercingShot *shot,
		std::vector<std::pair<double, int>> &contacts, bool sorted, int profile, int layer) const {
	const double dx = direction.x, dy = direction.y;
	const double x0 = origin.x + dx * start, x1 = origin.x + dx * end;
	const double y0 = origin.y + dy * start, y1 = origin.y + dy * end;
	const double extent = max_radius + half_width;
	const int left = std::clamp((int)std::floor(std::min(x0, x1) - extent), 0, W - 1);
	const int right = std::clamp((int)std::floor(std::max(x0, x1) + extent), 0, W - 1);
	const int top = std::clamp((int)std::floor(std::min(y0, y1) - extent), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(std::max(y0, y1) + extent), 0, H - 1);
	contacts.clear();
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				if (!splash_hits(source, target, profile) || deck_between(layer, target)) {
					continue;   // 橋の板の向こう（#49）の兵には当たらない
				}
				if (shot) {
					const auto hit_end = shot->hit_ids.begin() + shot->hit_count;
					if (std::find(shot->hit_ids.begin(), hit_end, id) != hit_end) {
						continue;
					}
				}
				const double contact = projectile_contact(direction, origin.x, origin.y, start, end,
						target.pos, target.radius + half_width);
				if (contact <= end) {
					contacts.emplace_back(contact, id);
				}
			}
		}
	}
	if (sorted) std::sort(contacts.begin(), contacts.end());
}

// 発動の可否と命中に同じ地図端の補正を使う。
InstantBeam Battle::make_instant_beam(const Unit &source, const UnitType &type, Vec2 heading) const {
	Vec2 direction = heading.normalized();
	if (direction.length_sq() == 0) {
		direction = {1, 0};
	}
	const Vec2 side = {-direction.y, direction.x};
	const InstantBeamDef &def = type.instant_beam;
	Vec2 origin = source.pos + direction * def.forward + side * def.side;
	origin.x = std::clamp(origin.x, 0.0f, (float)W);
	origin.y = std::clamp(origin.y, 0.0f, (float)H);
	const double distance = straight_projectile_limit(origin, direction, type.reach);
	return {source.id, origin, direction, distance, def.width};
}

// 発動時の向きと発射点を固定し、移動後の同じ刻みで判定する。
void Battle::launch_instant_beam(const Unit &source, const UnitType &type, int profile) {
	InstantBeam beam = make_instant_beam(source, type, source.facing);
	beam.cast_profile = profile;
	// 物（blocks_shots）に止められる所で光線を切る（#3117）。高さは撃った所の高さのまま。
	//   橋の下（#49）から撃つ光線は地面の高さで、板（下を通れる橋のマス）の下を通る。
	if (shot_lines_matter()) {
		const double height = shot_eye_at(beam.origin, source);
		int cell = -1;
		const double cut = shot_block_distance(beam.origin, beam.direction, beam.distance, height, height, 1, -1, source.lv == 2, &cell);
		if (cut < beam.distance) {
			shots_blocked++;
			beam.stop_cell = cell;   // 切った物に、当たる兵の後で当てる（#3117 の続き）
		}
		beam.distance = std::min(beam.distance, cut);
	}
	if (beam.distance > 0) {
		beams.push_back(beam);
	}
}

// 一本ごとに、手前から順に一体一回だけ当てる。線分は描画が読むため次の刻みまで残す。
void Battle::resolve_instant_beams() {
	const float max_radius = prepare_projectile_grid();
	std::vector<std::pair<double, int>> contacts;
	for (const InstantBeam &beam : beams) {
		Unit &source = units[beam.source];
		straight_projectile_contacts(source, beam.origin, beam.direction, 0, beam.distance,
				beam.width * 0.5, max_radius, nullptr, contacts, true, beam.cast_profile, source.lv);
		for (const auto &entry : contacts) {
			attack(source, units[entry.second], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, beam.cast_profile);
		}
		// 光線を切った物（体力のある物）にも当てる。体の円が光線に触れて今当てた物には重ねない。
		if (beam.stop_cell >= 0) {
			const int struck = shot_struck(source, beam.stop_cell, beam.cast_profile);
			const bool touched = std::any_of(contacts.begin(), contacts.end(), [struck](const auto &entry) { return entry.second == struck; });
			if (struck >= 0 && !touched) attack(source, units[struck], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, beam.cast_profile);
			else if (struck < 0 && !rubble_hp.empty()) wear_stopping_rubble(source, beam.stop_cell, beam.cast_profile, true);   // 瓦礫を削る
		}
	}
}

// 発射順・接触した順・同時なら番号順。前の弾で倒れた相手は次の弾で叩かない。
void Battle::advance_piercing_shots() {
	size_t kept = 0;
	float max_radius = -1;
	std::vector<std::pair<double, int>> contacts;
	for (PiercingShot &entry : piercings) {
		PiercingShot shot = std::move(entry);
		if (shot.launched == tick) {
			piercings[kept++] = std::move(shot);
			continue;
		}
		if (max_radius < 0) {
			max_radius = prepare_projectile_grid();
		}
		Unit &source = units[shot.source];
		const PiercingDef &def = types[shot.cast_profile < 0 ? source.type : shot.cast_profile].piercing;
		const double limit = straight_projectile_limit(shot.origin, shot.direction, def.distance);
		double end = std::min(limit, shot.traveled + (double)def.speed / rules.tick_rate);
		// この刻みに進む分だけ線を見て、物（blocks_shots）に止められるならそこで終わる（#3117）。
		bool stopped = false;
		int stop_cell = -1;
		if (shot_lines_matter()) {
			// 線の高さは撃った時の高さ（撃った人が後で動いても変わらない）。橋の下（#49）から撃った弾は地面の高さで板の下を通る
			const double height = shot.eye;
			const double blocked = shot.traveled + shot_block_distance(shot.origin + shot.direction * (float)shot.traveled,
					shot.direction, end - shot.traveled, height, height, 1, -1, shot.layer == 2, &stop_cell);
			if (blocked < end) {
				shots_blocked++;
				end = blocked;
				stopped = true;
			}
		}
		if (shot.hit_distances) {
			resolve_piercing_rehits(shot, source, def, end, max_radius, contacts);
		} else {
			straight_projectile_contacts(source, shot.origin, shot.direction, shot.traveled, end, 0,
					max_radius, &shot, contacts, true, shot.cast_profile, shot.layer);
			for (const auto &contact : contacts) {
				Unit &target = units[contact.second];
				attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				shot.hit_ids[shot.hit_count++] = target.id;
				if (shot.hit_count == def.max_hits) break;
			}
		}
		// 止めた物（体力のある物）にも当てる（#3117 の続き）。手前の兵で当てる数を使い切っていれば、物まで届いていない。
		//   体の円に触れて当てたことのある物には重ねない。
		if (stopped && shot.hit_count < def.max_hits) {
			const int struck = shot_struck(source, stop_cell, shot.cast_profile);
			const auto hit_end = shot.hit_ids.begin() + shot.hit_count;
			if (struck >= 0 && std::find(shot.hit_ids.begin(), hit_end, struck) == hit_end) {
				attack(source, units[struck], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
			} else if (struck < 0 && !rubble_hp.empty()) {
				wear_stopping_rubble(source, stop_cell, shot.cast_profile, true);   // 瓦礫を削る
			}
		}
		if (!stopped && shot.hit_count < def.max_hits && end < limit) {
			shot.traveled = end;
			piercings[kept++] = std::move(shot);
		}
	}
	piercings.resize(kept);
}

// 各相手について次に当たる位置だけ保持し、手前から同時なら番号順に判定する。
void Battle::resolve_piercing_rehits(PiercingShot &shot, Unit &source, const PiercingDef &def, double end,
		float max_radius, std::vector<std::pair<double, int>> &contacts) {
	straight_projectile_contacts(source, shot.origin, shot.direction, shot.traveled, end, 0,
			max_radius, nullptr, contacts, false, shot.cast_profile, shot.layer);
	auto contact_from = [&](const Unit &target, double start) {
		return projectile_contact(shot.direction, shot.origin.x, shot.origin.y, start, end, target.pos, target.radius);
	};
	auto &hit_distances = *shot.hit_distances;
	for (auto &[contact, target] : contacts) {
		for (int i = shot.hit_count - 1; i >= 0; --i) {
			if (shot.hit_ids[i] != target) continue;
			const double eligible = hit_distances[i] + def.rehit_distance;
			if (eligible > contact) contact = contact_from(units[target], eligible);
			break;
		}
	}
	const std::greater<> nearest_first;
	std::make_heap(contacts.begin(), contacts.end(), nearest_first);
	while (shot.hit_count < def.max_hits && !contacts.empty() && contacts.front().first <= end) {
		std::pop_heap(contacts.begin(), contacts.end(), nearest_first);
		const auto [distance, id] = contacts.back();
		contacts.pop_back();
		Unit &target = units[id];
		if (!target.alive) continue;
		attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
		hit_distances[shot.hit_count] = distance;
		shot.hit_ids[shot.hit_count++] = id;
		if (!target.alive || shot.hit_count == def.max_hits) continue;
		const double next = contact_from(target, distance + def.rehit_distance);
		if (next <= end) {
			contacts.emplace_back(next, id);
			std::push_heap(contacts.begin(), contacts.end(), nearest_first);
		}
	}
}

// 線が入ったマスだけを順に調べる。穴や通れないマスは止め、外周の反射とは分ける。
double Battle::ricochet_obstacle(const RicochetShot &shot, double limit, bool *by_object, int *stop_cell) const {
	const double infinity = std::numeric_limits<double>::infinity();
	const double dx = shot.direction.x, dy = shot.direction.y;
	const int step_x = dx < 0 ? -1 : 1, step_y = dy < 0 ? -1 : 1;
	auto entered_cell = [](double at, int step, int size) {
		const int cell = step < 0 ? (int)std::ceil(at) - 1 : (int)std::floor(at);
		return std::clamp(cell, 0, size - 1);
	};
	int x = entered_cell(shot.x, step_x, W), y = entered_cell(shot.y, step_y, H);
	const double stride_x = dx == 0 ? infinity : 1.0 / std::abs(dx);
	const double stride_y = dy == 0 ? infinity : 1.0 / std::abs(dy);
	double next_x = dx == 0 ? infinity : (x + (dx > 0) - shot.x) / dx;
	double next_y = dy == 0 ? infinity : (y + (dy > 0) - shot.y) / dy;
	double entered_at = 0;
	// 物（blocks_shots）・橋の板（#49）も止める（#3117）。今いるマスは見ない。線の高さは撃った時の高さ（shot.eye）。
	//   橋の下から撃った弾は、下を通れる橋のマスを板だけで決める（shot_block_distance と同じ決まり）。
	const bool lines = shot_lines_matter();
	const bool decks = shot.layer == 2 && has_under();
	const double shot_height = shot.eye;
	while (x >= 0 && x < W && y >= 0 && y < H) {
		const int cell = y * W + x;
		if (walk[cell] != 1) {
			return entered_at;
		}
		if (entered_at > 0 && lines) {
			const int block = shot_block.empty() ? 0 : shot_block[cell];
			const bool stops = decks && under_of[cell] >= 0
					? shot_height > hts[cell] - SHOT_DECK_THICK && shot_height < hts[cell] + block
					: block > 0 && shot_height < hts[cell] + block;
			if (stops) {
				if (by_object) *by_object = true;
				if (stop_cell) *stop_cell = cell;
				return entered_at;
			}
		}
		entered_at = std::min(next_x, next_y);
		if (entered_at > limit) {
			break;
		}
		// 角だけに触れた脇のマスは通らない。
		if (next_x == entered_at) {
			x += step_x;
			next_x += stride_x;
		}
		if (next_y == entered_at) {
			y += step_y;
			next_y += stride_y;
		}
	}
	return infinity;
}

int Battle::first_ricochet_target(const RicochetShot &shot, double travel, double obstacle, float max_radius) const {
	const Unit &source = units[shot.source];
	const double x1 = shot.x + shot.direction.x * travel, y1 = shot.y + shot.direction.y * travel;
	const int left = std::clamp((int)std::floor(std::min(shot.x, x1) - max_radius), 0, W - 1);
	const int right = std::clamp((int)std::floor(std::max(shot.x, x1) + max_radius), 0, W - 1);
	const int top = std::clamp((int)std::floor(std::min(shot.y, y1) - max_radius), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(std::max(shot.y, y1) + max_radius), 0, H - 1);
	std::pair<double, int> first{travel + 1, -1};
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				// 敵側の建物にはすべて当たる（#1314）。橋の板の向こう（#49）の兵には当たらない
				if (!splash_hits(source, target, -1) || deck_between(shot.layer, target)) {
					continue;
				}
				const double contact = projectile_contact(shot.direction, shot.x, shot.y, 0, travel, target.pos, target.radius);
				if (contact <= travel && contact < obstacle) {
					first = std::min(first, {contact, id});
				}
			}
		}
	}
	return first.second;
}

// 外周まで進み、余った距離を反射後の線に使う。命中や地面の障害物で弾は終わる。
void Battle::advance_ricochet_shots() {
	const double infinity = std::numeric_limits<double>::infinity();
	constexpr double corner_tolerance = 1e-9;
	size_t kept = 0;
	for (RicochetShot shot : ricochets) {
		if (shot.launched == tick) {
			ricochets[kept++] = shot;
			continue;
		}
		const float max_radius = prepare_projectile_grid();
		Unit &source = units[shot.source];
		double budget = std::min(shot.distance_left, (double)types[shot.cast_profile < 0 ? source.type : shot.cast_profile].ricochet.speed / rules.tick_rate);
		while (budget > 0) {
			const double dx = shot.direction.x, dy = shot.direction.y;
			const double edge_x = dx == 0 ? infinity : ((dx > 0 ? W : 0) - shot.x) / dx;
			const double edge_y = dy == 0 ? infinity : ((dy > 0 ? H : 0) - shot.y) / dy;
			const double edge = std::min(edge_x, edge_y);
			const double segment = std::min(budget, edge);
			bool by_object = false;
			int stop_cell = -1;
			const double obstacle = ricochet_obstacle(shot, segment, &by_object, &stop_cell);
			const int target = first_ricochet_target(shot, std::min(segment, obstacle), obstacle, max_radius);
			if (target >= 0) {
				attack(source, units[target], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				shot.distance_left = 0;
				break;
			}
			if (obstacle <= segment) {
				if (by_object) {
					shots_blocked++;   // 物・橋の板に止められた。止めた物（体力のある物）に当てる（#3117 の続き）
					//   当たるかは兵に当たるとき（first_ricochet_target）と同じく兵種の決まりで見る
					const int struck = shot_struck(source, stop_cell, -1);
					if (struck >= 0) attack(source, units[struck], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
					else if (!rubble_hp.empty()) wear_stopping_rubble(source, stop_cell, -1, true);   // 瓦礫を削る
				}
				shot.distance_left = 0;
				break;
			}
			shot.x += dx * segment;
			shot.y += dy * segment;
			budget -= segment;
			shot.distance_left -= segment;
			if (edge <= segment) {
				if (shot.bounces_left == 0) {
					shot.distance_left = 0;
					break;
				}
				shot.bounces_left--;
				if (edge_x <= edge + corner_tolerance) {
					shot.x = dx > 0 ? W : 0;
					shot.direction.x = -shot.direction.x;
				}
				if (edge_y <= edge + corner_tolerance) {
					shot.y = dy > 0 ? H : 0;
					shot.direction.y = -shot.direction.y;
				}
			}
		}
		if (shot.distance_left > 0) {
			ricochets[kept++] = shot;
		}
	}
	ricochets.resize(kept);
}

// 命中した位置から、体の縁が近い敵を探す。同距離なら番号の小さい方を選ぶ。
int Battle::next_chain_target(const ChainShot &shot, Vec2 center, float range) {
	const Unit &source = units[shot.source];
	const float extent = range + prepare_projectile_grid();
	const int left = std::clamp((int)std::floor(center.x - extent), 0, W - 1);
	const int right = std::clamp((int)std::floor(center.x + extent), 0, W - 1);
	const int top = std::clamp((int)std::floor(center.y - extent), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(center.y + extent), 0, H - 1);
	const auto hit_end = shot.hit_ids.begin() + shot.hop_index + 1;
	std::pair<float, int> best{range, std::numeric_limits<int>::max()};
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				if (!target.alive || target.team == source.team ||
						(target.fixed && !target.auto_target && !ordered_target(source, target)) ||
						std::find(shot.hit_ids.begin(), hit_end, id) != hit_end) {
					continue;
				}
				const float gap = std::max(0.0f, center.distance_to(target.pos) - target.radius);
				best = std::min(best, {gap, id});
			}
		}
	}
	return best.second == std::numeric_limits<int>::max() ? -1 : best.second;
}

void Battle::advance_chain_shots() {
	size_t kept = 0;
	for (ChainShot shot : chains) {
		Unit &source = units[shot.source];
		Unit &target = units[shot.target];
		if (!target.alive || target.team == source.team) {
			continue;
		}
		if (shot.launched != tick) {
			const ChainDef &def = types[shot.cast_profile < 0 ? source.type : shot.cast_profile].chain;
			const Flight result = fly_toward(shot.pos, shot.left, target, def.speed * dt);
			if (result == Flight::expired) {
				// 物・橋の板に止められて尽きた弾は、止めた物（体力のある物）に当てて終わる（#3117 の続き）
				if (shot.stop_cell >= 0) hit_stopping_object(source, shot.stop_cell, shot.cast_profile, true);
				continue;
			}
			if (result == Flight::hit) {
				const Vec2 landing = target.pos;
				attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, shot.cast_profile);
				if (shot.hop_index >= def.max_hops) {
					continue;
				}
				shot.hit_ids[shot.hop_index] = target.id;
				const int next = next_chain_target(shot, landing, def.hop_range);
				if (next < 0) {
					continue;
				}
				// その敵の位置から次の刻みに飛び始める。着弾を同じ刻みに重ねない。
				shot.target = next;
				shot.launched = tick;
				shot.hop_index++;
				shot.pos = landing;
				shot.left = shot_reach(target, next, def.distance, &shot.stop_cell);
			}
		}
		chains[kept++] = shot;
	}
	chains.resize(kept);
}

// 溜めの終わりに、固定した円とその刻みの体の位置を比べる。発動者も命中者も番号の順。
void Battle::advance_area_bursts() {
	for (Unit &source : units) {
		const AreaBurstState cast = source.area_burst;
		if (cast.start_tick < 0 || tick < cast.impact_tick) {
			continue;
		}
		const UnitType &type = types[cast.cast_profile < 0 ? source.type : cast.cast_profile];
		const AreaBurstDef &def = type.area_burst;
		const int next_pulse = cast.pulse_index + 1;
		if (next_pulse < def.pulse_count) {
			// 毎回、開始からの時刻を丸める。間隔の丸め誤差を次の回へ持ち越さない。
			const double seconds = def.windup + next_pulse * def.pulse_interval;
			const int offset = (int)std::ceil(seconds * rules.tick_rate - 1e-7);
			source.area_burst.impact_tick = std::max(tick + 1, cast.start_tick + offset);
			source.area_burst.pulse_index = next_pulse;
		} else {
			source.area_burst = {};
			pending_area_bursts--;
		}
		resolve_area_impact(source, cast.cast_profile, cast.center, cast.radius);
	}
}

// 山なりの弾が、途中の高い物（高さ ARC_SHOT_CLEARANCE 以上の blocks_shots）に止められる距離（#3117）。止まらなければ無限大。
//   低い物は越える。真上から落とす弾（発射点＝着弾点）は止まらない。止められた弾は止まった所で爆発する（stop_cell は止めたマス）。
double Battle::arc_shot_stop(const ArcShot &shot, int *stop_cell) const {
	const double infinity = std::numeric_limits<double>::infinity();
	if (shot_block.empty()) return infinity;
	const Vec2 delta = shot.landing - shot.origin;
	const double length = delta.length();
	if (!(length > 0)) return infinity;
	const double below = -1e9;   // 線の高さは見ない（物の高さだけで決める）
	const double stop = shot_block_distance(shot.origin, delta / (float)length, length, below, below, ARC_SHOT_CLEARANCE,
			cidx(shot.landing), false, stop_cell);
	return stop < length ? stop : infinity;
}

// 弾は発射時の地点へ飛び、途中では接触せず、穴への着弾は取り消す。
void Battle::advance_arc_shots() {
	size_t kept = 0;
	for (const ArcShot shot : arcs) {
		if (tick < shot.impact_tick) {
			arcs[kept++] = shot;
		} else if (walk[cidx(shot.landing)] != 2) {
			int cell = -1;
			const double stop = arc_shot_stop(shot, &cell);
			const float radius = types[shot.type].area_burst.radius;
			if (stop < std::numeric_limits<double>::infinity()) {
				// 高い物に止められた弾は、止まった所の少し手前で爆発する（#3117 の続き）。止めた体力のある物には必ず当たる。
				shots_blocked++;
				const Vec2 direction = (shot.landing - shot.origin) / (shot.landing - shot.origin).length();
				const Vec2 at = shot.origin + direction * (float)std::max(0.0, stop - SHOT_STOP_BACK);
				Unit &source = units[shot.source];
				const int struck = shot_struck(source, cell, shot.type);
				resolve_area_impact(source, shot.type, at, radius, struck, 1,
						struck < 0 && !rubble_hp.empty() ? rubble_struck(source, cell, shot.type) : -1);
			} else {
				resolve_area_impact(units[shot.source], shot.type, shot.landing, radius, -1, 1);   // 上から落ちる（橋の上の面）
			}
		}
	}
	arcs.resize(kept);
}

// 技が当たる相手か。敵側（建物を含む全部）には必ず当たる。味方には friendly_fire（0=当たらない 1=味方の建物だけ 2=兵も建物も）に従う。
bool Battle::splash_hits(const Unit &source, const Unit &target, int profile) const {
	if (!target.alive || target.id == source.id) return false;
	if (target.team != source.team) return true;
	const int mode = types[profile < 0 ? source.type : profile].friendly_fire;
	return mode >= 2 || (mode == 1 && target.fixed);
}

// 景観物にはダメージの基準値を渡し、敵への判定は番号順に行う。
//   struck：弾を止めた物（#3117 の続き。−1＝無し）。円の外でも当たる相手に入れる（当たるかの決まり splash_hits はほかと同じ）。
//   爆風は壁を越えない（#3117 の続き、blast_reaches）：止める物も下を通れる橋も無い地図では見ない（今までと同じ道）。
//   layer は爆発の面の手がかり（−1＝撃った人の面）。worn は円の外でも削る瓦礫（山なりの弾を止めた瓦礫）。
void Battle::resolve_area_impact(Unit &source, int profile, Vec2 center, float radius, int struck, int layer, int worn) {
	const UnitType &type = types[profile < 0 ? source.type : profile];
	const float damage = std::max(1.0f, unit_stat(source, type, STAT_ATTACK) * source.m_atk);
	impacts.push_back({center, radius, damage, source.id, false, profile});
	const bool walls = shot_lines_matter();
	const int blast = walls ? blast_layer(center, layer < 0 ? source.lv : layer) : 0;
	if (type.target_enabled) {
		// #1792：技に対象の指定（target）があれば、当てる相手を共通の対象選びで決める。
		//   基準 impact ＝ この当たりの中心。半径を書いていなければ範囲の半径。扇・線の向きは使う人から中心へ。
		//   味方の巻き込みは select_targets の中で splash_hits（friendly_fire）に従う。target の無い技は下の今までの道。
		Vec2 base;
		if (!target_base_point(source, type.target, base, &center)) return;
		const Vec2 toward = center - source.pos;
		std::vector<int> chosen;
		select_targets(source, profile, type.target, base, toward.length_sq() > 0 ? toward : source.facing,
				chosen, nullptr, radius);
		if (walls) blast_filter(center, blast, chosen);
		for (int id : chosen) {
			if (units[id].alive) attack(source, units[id], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
		}
		if (struck >= 0 && std::find(chosen.begin(), chosen.end(), struck) == chosen.end() && splash_hits(source, units[struck], profile)) {
			attack(source, units[struck], true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
		}
		if (!rubble_hp.empty()) blast_wears_rubble(source, profile, center, radius, blast, worn);
		return;
	}
	// 番号の順に当てる。止めた物があるときだけ、その物を円の外でも入れる。壁（止める物・下を通れる橋）がある地図だけ、
	//   円の中の相手に線が届くかを見る（どちらも無いときは今までと同じ道・同じ重さ）
	const auto hit_circle = [&](auto with_struck, auto with_walls) {
		for (Unit &target : units) {
			if (!splash_hits(source, target, profile)) continue;
			const float extent = radius + target.radius;
			bool hit = (target.pos - center).length_sq() <= extent * extent;
			if constexpr (decltype(with_walls)::value) hit = hit && blast_reaches(center, blast, target);
			if constexpr (decltype(with_struck)::value) hit = hit || target.id == struck;
			if (hit) attack(source, target, true, 1, 0, GROUND_FIELD_SOURCE_EFFECT, profile);
		}
	};
	if (walls) {
		if (struck >= 0) hit_circle(std::true_type{}, std::true_type{});
		else hit_circle(std::false_type{}, std::true_type{});
		if (!rubble_hp.empty()) blast_wears_rubble(source, profile, center, radius, blast, worn);
	} else if (struck >= 0) {
		hit_circle(std::true_type{}, std::false_type{});
	} else {
		hit_circle(std::false_type{}, std::false_type{});
	}
}

// 動いた後の区画から円に触れる敵を集め、効果を与える順番をそろえる。
//   当てる相手を集めるとき（profile が SPLASH_SEARCH でない）だけ、壁（止める物・下を通れる橋）のある地図では
//   中心から線の届かない相手を外す（爆風は壁を越えない、blast_reaches。layer は爆発の面の手がかり、−1＝撃った人の面）。
void Battle::area_victims(Unit &source, Vec2 center, float radius, int excluded, std::vector<int> &victims, int profile, int layer) {
	const float extent = radius + prepare_projectile_grid();
	const int left = std::clamp((int)std::floor(center.x - extent), 0, W - 1);
	const int right = std::clamp((int)std::floor(center.x + extent), 0, W - 1);
	const int top = std::clamp((int)std::floor(center.y - extent), 0, H - 1);
	const int bottom = std::clamp((int)std::floor(center.y + extent), 0, H - 1);
	victims.clear();
	for (int y = top; y <= bottom; y++) {
		for (int x = left; x <= right; x++) {
			for (int id = projectile_head[y * W + x]; id >= 0; id = projectile_next[id]) {
				const Unit &target = units[id];
				if (id == excluded) continue;
				// profile が SPLASH_SEARCH のときは次の相手を探すだけなので、従来どおり敵だけ・狙わない建物は除く。
				if (profile == SPLASH_SEARCH ? (!target.alive || target.team == source.team ||
						(target.fixed && !target.auto_target && !ordered_target(source, target)))
						: !splash_hits(source, target, profile)) {
					continue;
				}
				const float edge = radius + target.radius;
				if ((target.pos - center).length_sq() <= edge * edge) {
					victims.push_back(id);
				}
			}
		}
	}
	std::sort(victims.begin(), victims.end());
	if (profile != SPLASH_SEARCH && !victims.empty() && shot_lines_matter()) {
		blast_filter(center, blast_layer(center, layer < 0 ? source.lv : layer), victims);
	}
}

// 設置技は中心を固定する。周回技は移動後の術者を基準に、発動からの時間で中心を決める。
void Battle::advance_ground_fields() {
	size_t kept = 0;
	std::vector<int> victims;
	std::vector<GroundField> expired;
	for (GroundField field : fields) {
		Unit &source = units[field.source];
		const bool orbiting = field.def.is_orbiting();
		if (orbiting) {
			if (!source.alive) continue;
			constexpr double TAU = 6.28318530717958647692;
			const double angle = TAU * (tick - field.start_tick) / (field.def.orbit_period * rules.tick_rate);
			const Vec2 offset(static_cast<float>(std::cos(angle)), static_cast<float>(std::sin(angle)));
			field.center = source.pos + offset * field.def.orbit_radius;
		}
		const bool in_bounds = !orbiting || in_map(field.center);
		if (tick >= field.expire_tick) {
			if (field.def.next_profile >= 0 && in_bounds) expired.push_back(field);
			continue;
		}
		const bool pulse = tick == field.next_tick;
		if (pulse) {
			const double elapsed = ++field.pulse_index * field.def.interval;
			field.next_tick = std::max(tick + 1, field.start_tick + ground_field_ticks(elapsed, rules.tick_rate));
		}
		if (pulse && in_bounds) {
			const float radius = field.def.radius;
			area_victims(source, field.center, radius, -1, victims, field.cast_profile);
			const float power = std::max(1.0f, unit_stat(source, types[field.cast_profile < 0 ? source.type : field.cast_profile], STAT_ATTACK) * source.m_atk * field.def.atk_factor);
			impacts.push_back({field.center, radius, power});
			for (int id : victims) {
				const int flags = field.effect_override == GROUND_FIELD_SOURCE_EFFECT ? 0 :
						HIT_IMPACT_FIELD | (field.range_end ? HIT_RANGE_END_FIELD : 0)
						| (field.in_flight ? HIT_FLIGHT_FIELD : 0)
						| ((field.option_slot + 1) << HOMING_CHILD_SLOT_SHIFT)
						| ((field.chain_option + 1) << HOMING_CHAIN_SLOT_SHIFT);
				attack(source, units[id], true, field.def.atk_factor, flags, field.effect_override, field.cast_profile);
			}
		}
		fields[kept++] = field;
	}
	fields.resize(kept);
	if (!expired.empty()) {
		// 後から足した設置技は次の刻みから判定する。消える技と同じ配列を走査中には変更しない。
		int child_count = (int)std::count_if(shots.begin(), shots.end(), [](const HomingShot &entry) {
			return entry.child_type >= 0;
		});
		std::vector<HomingShot> children;
		for (const GroundField &field : expired) {
			const Unit &source = units[field.source];
			emit_homing_chain(field.source, field.cast_profile < 0 ? source.type : field.cast_profile,
					-1, field.center, field.def.next_profile, 1, 0, field.followup_power, child_count, children, victims, field.cast_profile);
		}
		shots.insert(shots.end(), children.begin(), children.end());
	}
}

} // namespace vx
