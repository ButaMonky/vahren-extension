// 戦闘の計算の中心（C++）。Godot に頼らない普通の C++ で書く。
// Godot とのつなぎ役は native/godot/ にあり、この中身を呼ぶだけ。
//
// 守ること
//  - 同じ地図・同じ配置・同じ命令・同じ乱数の種なら、どの PC でも同じ結果になる
//      ・乱数は自前の PCG32 だけを使う
//      ・ユニット・部隊はいつも番号（id）の順に処理する
//      ・組み立てるときに浮動小数点の最適化（-ffast-math、FMA の自動使用）を切る（SConstruct）
//  - 位置はマス単位（1マス = 1.0）。高さは整数（0〜255）
#pragma once

#include <algorithm>
#include <array>
#include <functional>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

namespace vx {

struct Vec2 {
	float x = 0.0f;
	float y = 0.0f;
	Vec2() = default;
	Vec2(float p_x, float p_y) : x(p_x), y(p_y) {}
	Vec2 operator+(const Vec2 &o) const { return Vec2(x + o.x, y + o.y); }
	Vec2 operator-(const Vec2 &o) const { return Vec2(x - o.x, y - o.y); }
	Vec2 operator*(float s) const { return Vec2(x * s, y * s); }
	Vec2 operator/(float s) const { return Vec2(x / s, y / s); }
	float length_sq() const { return x * x + y * y; }
	float length() const;
	float distance_to(const Vec2 &o) const { return (*this - o).length(); }
	Vec2 normalized() const;
};

// 乱数（PCG32）。どの PC でも同じ列になる
struct Rng {
	uint64_t state = 0x853c49e6748fea9bULL;
	uint64_t inc = 0xda3e39cb94b95bdbULL;
	void seed(uint64_t s);
	uint32_t next_u32();
	float randf();                        // 0 以上 1 未満
	float range(float a, float b) { return a + (b - a) * randf(); }
};

// 効果の定義（effects.json の1つ分）。時間はすべて刻みに直してある
// 常に同じ周期処理の位置から、対象1人の値だけをLuaへ渡す。
struct EffectPulse {
	int effect, unit, tick, stacks;
	float hp, max_hp;
};
using EffectPulseHandler = std::function<float(const EffectPulse &)>;

struct EffectDef {
	int stack = 2;                        // 重なり方：0 = add（足す）、1 = max（強い方）、2 = refresh（1重のまま時間を戻す）
	// 足す方式と強い方を残す方式で許す重なりの上限。
	int max_stacks = 1;
	int duration_ticks = 0;               // 最後にかけられてから消えるまで。0 = かけ続けられている間だけ
	int period_ticks = 30;                // 体力の増減と、地形・効果範囲からかける間隔
	float hp_per_period = 0;              // 1重あたり、間隔ごとの体力の増減（負 = ダメージ）
	// 速さ・攻撃・攻撃間隔は倍率、守り・射程は加算で補正する。
	float speed_mul = 1, atk_mul = 1, cooldown_mul = 1;
	float def_add = 0, range_add = 0;
	bool fly_immune = false;              // 飛んでいるユニットには地形・効果範囲からかからない
	int resist = -1;                      // 耐性の番号（-1 = 耐性で弱まらない）
	// 踏みとどまる（合図 HA、BATTLE-HOOKS.md §5）：この状態の人は倒れる代わりに体力1で残り、この状態が1重減る。
	bool endure = false;
	// 狙われない（召喚 SA、BATTLE-SUMMON-SKILLS.md §3）：かかっている間、相手の陣営が狙いに選ばない。範囲の技は当たる。
	bool untargetable = false;
	// 状態異常の働き（「新しい状態異常を足す」ための部品）。この効果がかかっている間：
	//   stun＝行動しない（麻痺・石化と同じ）、silence＝魔力を使う技を撃てない・MP が戻らない（沈黙と同じ）、
	//   confuse＝近くの味方を狙って殴ってしまう（混乱と同じ）。効果の定義（effects.json）に true と書くだけで働く。
	bool stun = false, silence = false, confuse = false;
};

// 効果を何重かける、という1件
struct EffectApply {
	int def = 0, stacks = 1;
};

// 地形の種類ごとの「上にいるとかかる効果」と分類の印（ビット）
struct TerrainKind {
	std::vector<EffectApply> applies;
	uint32_t tags = 0;
};

// ユニットにかかっている効果1つ
struct ActiveEffect {
	int def = 0, stacks = 0, expire_tick = 0;
	// 命中通知で付いた直後の効果は、次の通常計算までは能力を変えない。
	// 途中再開後もLuaの次の命中評価より先に通常計算が通る。
	bool modifier_applied = true;
};

struct FixedStrike {
	float duration = 0, hit_start = 0, hit_end = 0, radius = 0;
	double lunge_start = 0, lunge_end = 0, lunge_hit_start = 0, lunge_hit_end = 0;
	float lunge_distance = 0;
};

struct HomingDef {
	float speed = 0, distance = 0;
	float impact_radius = 0, impact_factor = 0;
};

struct HomingShot {
	int source = 0, target = 0, launched = 0;
	Vec2 pos;
	float left = 0;
	int child_type = -1;  // 派生した時点の兵種から子弾の設定を読む。
	int child_slot = -1;
	int chain_option = -1;
	float chain_scale = 1;
	int cast_profile = -1;
	// 発射の時の線が物・橋の板に止められたマス（#3117。−1＝止められない）。飛べる距離はそこまでで、尽きたらそこで当たったものとして扱う。
	//   照合値には入れない（物・橋の板が無ければいつも −1）。途中保存は物・下を通れる橋がある戦闘だけ版35の末尾に書く。
	int stop_cell = -1;
};

struct HomingChildOption {
	HomingDef homing;
	int effect = -1, next_profile = -1;
};

constexpr int HOMING_CHILD_LIMIT = 256;
constexpr int HOMING_CHILD_OPTIONS = 8;
constexpr int HOMING_CHILD_SLOT_SHIFT = 8;
enum HomingChildMode { CHILD_ORDERED, CHILD_RANDOM, CHILD_TOGETHER };

struct TerminalHomingChildren {
	std::vector<HomingChildOption> options;
	float power = 0;
	int mode = CHILD_ORDERED;
};

constexpr int PIERCING_SHOT_MAX_HITS = 32;
struct PiercingDef {
	float speed = 0, distance = 0;
	int max_hits = 3;
	double rehit_distance = 0;
};

struct PiercingShot {
	int source, launched;
	Vec2 origin, direction;
	double traveled = 0;
	int hit_count = 0;
	std::array<int, PIERCING_SHOT_MAX_HITS> hit_ids{};
	int cast_profile = -1;
	std::unique_ptr<std::array<double, PIERCING_SHOT_MAX_HITS>> hit_distances;
	// 撃った時の線の高さと立つ面（#3117・#49）。撃った人が後で動いても、撃った時の高さで飛ぶ（battle_shot_block.cpp の頭）。
	//   照合値には入れない（物・橋の板が無ければ使わない）。途中保存は物・下を通れる橋がある戦闘だけ版35の末尾に書く。
	float eye = 0;
	int layer = 0;

	Vec2 position() const { return origin + direction * (float)traveled; }
};

struct InstantBeamDef {
	float width = 0, forward = 0, side = 0;
};

struct InstantBeam {
	int source;
	Vec2 origin, direction;
	double distance;
	float width;
	int cast_profile = -1;
	int stop_cell = -1;   // 光線を物・橋の板が切ったマス（−1＝切られない）。同じ刻みに当てるので途中保存には入らない
};

// 線分と円が最初に触れる距離を返す。接触しなければ end より大きい値を返す。
double projectile_contact(Vec2 direction, double origin_x, double origin_y,
		double start, double end, Vec2 center, double radius);

constexpr int RICOCHET_SHOT_MAX_BOUNCES = 8;
struct RicochetDef {
	float speed = 0, distance = 0;
	int max_bounces = 2;
};

struct RicochetShot {
	int source, launched, bounces_left;
	double x, y, distance_left;
	Vec2 direction;
	int cast_profile = -1;
	float eye = 0;    // 撃った時の線の高さと立つ面（PiercingShot と同じ）
	int layer = 0;
};

constexpr int CHAIN_SHOT_MAX_HOPS = 8;
struct ChainDef {
	float speed = 0, distance = 0, hop_range = 0;
	int max_hops = 2;
};

struct ChainShot {
	int source, target, launched, hop_index;
	Vec2 pos;
	float left;
	std::array<int, CHAIN_SHOT_MAX_HOPS + 1> hit_ids{};
	int cast_profile = -1;
	int stop_cell = -1;   // 今の飛び移りの線が止められたマス（HomingShot と同じ）
};

constexpr int PROJECTILE_VOLLEY_MAX_SHOTS = 8;
constexpr double PROJECTILE_VOLLEY_MAX_FAN_DEGREES = 140.0;
constexpr float PROJECTILE_VOLLEY_MAX_LAUNCH_STEP = 3.0f;
struct ProjectileVolleyDef {
	double windup = 0, interval = 0, recovery = 0;
	int count = 0;
	double fan_degrees = 0;
	bool fan_random = false;
	float move_percent = 0;
	float launch_step = 0;
	// -1 は従来の発技中の移動率を使う。明示した 0 は停止。
	float windup_move_percent = -1, recovery_move_percent = -1;
};

// 戦闘画面が発射の刻みを拾うための知らせ。弾の衝突や移動には使わない。
enum class ProjectileLaunchKind { homing = 0, piercing = 1, ricochet = 2, chain = 3 };
struct ProjectileLaunch {
	int source;
	ProjectileLaunchKind kind;
	Vec2 position, facing;
	int cast_profile = -1;
};

struct ProjectileVolley {
	int target = -1, start_tick = -1, next_shot = -1, remaining = 0, recovery_end = -1;
	Vec2 point{};
	bool point_aim = false;
	int cast_profile = -1;
	bool active() const { return target >= 0 || point_aim; }
};

struct AreaBurstDef {
	float radius = 0;
	double windup = 0;
	int pulse_count = 1;
	double pulse_interval = 0;
	float arc_height = 0;
	bool arc_drop = false;
};

struct ArcShot {
	int source, type, start_tick, impact_tick;
	Vec2 origin, landing;
	int start_height, end_height;
};

struct GroundFieldDef {
	float radius = 0;
	double duration = 0, interval = 0;
	float atk_factor = 1;
	int next_profile = -1;
	float orbit_radius = 0;
	double orbit_period = 0;
	bool is_orbiting() const { return orbit_radius > 0; }
};

struct GroundFieldOption {
	GroundFieldDef def;
	int effect = -1;
};
struct GroundFieldGroup {
	std::vector<GroundFieldOption> options;
	double time = 0;
	int mode = CHILD_ORDERED;
};
constexpr int GROUND_FIELD_SOURCE_EFFECT = -2;
constexpr int IMPACT_FIELD_LIMIT = 256;

struct MixedHomingGroup {
	// 正は設置技、負は子弾。絶対値から1を引くと各候補欄の番号になる。
	std::vector<int> order;
	double interval = 0;
	int mode = CHILD_ORDERED;
};

constexpr int HOMING_CHAIN_PROFILE_LIMIT = 16;
constexpr int HOMING_CHAIN_OPTION_LIMIT = 128;
constexpr int HOMING_CHAIN_DEPTH_LIMIT = 4;
constexpr int HOMING_CHAIN_SLOT_SHIFT = 13;

struct HomingChainOption {
	GroundFieldDef field;
	HomingDef homing;
	float power = 1;
	double delay = 0;
	int effect = -1, next_profile = -1;
};

struct HomingChainGroup {
	std::vector<int> options;
	double interval = 0;
	int mode = CHILD_ORDERED;
};

struct HomingChainProfile {
	std::array<std::vector<HomingChainGroup>, 3> groups;
};

struct GroundField {
	int source, start_tick, expire_tick, next_tick, pulse_index;
	Vec2 center;
	GroundFieldDef def;
	int effect_override = GROUND_FIELD_SOURCE_EFFECT;
	bool range_end = false;
	bool in_flight = false;
	int option_slot = -1;
	int chain_option = -1;
	float followup_power = 1;
	int cast_profile = -1;
};

struct AreaImpact {
	Vec2 center;
	float radius = 0, damage = 0;
	int area_caster = -1;  // 範囲技の術者。それ以外は -1。
	bool homing_splash = false;
	int cast_profile = -1;
};

struct SummonWave {
	int unit_type = -1, count = 0, alive_cap = 0;
	double windup = 0;
	// 召喚 SA：true なら溜めの後に出さず EV_SUMMON_DUE を出す（出すのは GDScript が summon_units で行う）
	bool deferred = false;
};

// ---- 対象選び（#1383 成長⑤）：基準 × 形 × 絞り込み × 選び方 ----
// 計算はこの形1か所だけで行う。補助の技（ally_buff）と、target の欄を書いた範囲の技・回復の技（#1792）が使う。
enum TargetBase  { TB_SELF = 0, TB_TARGET = 1, TB_IMPACT = 2, TB_PERSON = 3, TB_MARK = 4 };
enum TargetShape { TS_CIRCLE = 0, TS_FAN = 1, TS_LINE = 2, TS_AREA = 3, TS_ALL = 4 };
enum TargetSide  { SIDE_ALLY = 0, SIDE_ENEMY = 1, SIDE_BOTH = 2 };
enum TargetRole  { ROLE_LEADER = 1, ROLE_TROOP = 2, ROLE_BUILDING = 4 };
enum TargetPick  { PICK_ALL = 0, PICK_NEAREST = 1, PICK_HP_LOW = 2, PICK_HURT = 3, PICK_RANDOM = 4, PICK_LUA = 5 };
constexpr int TARGET_COUNT_MAX = 64, TARGET_LUA_CANDIDATES_MAX = 256;

// 地図の目印（名前付きの点・区域）。0 = 点、1 = 四角（両端のマスを含む）
struct TargetMark { int shape = 0; Vec2 point; int x0 = 0, y0 = 0, x1 = 0, y1 = 0; };

struct TargetSpec {
	int base = TB_SELF, base_ref = -1;          // 人材の番号か目印の番号
	int shape = TS_CIRCLE, area = -1;           // area = 目印の番号（四角）
	float radius = 0, angle = 360, length = 0, width = 0;   // radius 0 = 技の射程（reach + 射程の補正）
	int side = SIDE_ALLY, roles = ROLE_LEADER | ROLE_TROOP;
	bool include_self = true, skip_affected = false;
	std::vector<int> persons, types;            // 小さい順に並べて渡す
	// 召喚 SA：元の人材の番号（Unit::origin）で絞る。origins は小さい順。same_origin_of は「この人と同じ人物（本人以外）」
	std::vector<int> origins;
	int same_origin_of = -1;
	int in_area = -1, with_status = -1, without_status = -1;
	float hp_below = -1;                        // 負 = 使わない。0〜100
	int pick = PICK_ALL, count = 1;
	bool valid() const;
};

// 補助の技：選んだ人に状態をかける。effect < 0 なら状態はかけず通知だけ（かけたときの Lua 用）。
struct AllyBuffDef { bool enabled = false; int effect = -1, stacks = 1; bool cast_when_missing = true; float first_delay = 0; };

struct Unit;
// 「Luaで選ぶ」：候補（番号の小さい順）を渡し、選んだ番号を返してもらう。
struct TargetPickRow { int unit; float hp, max_hp, distance; bool leader; int person, type; };
using TargetPickHandler = std::function<std::vector<int>(const Unit &caster, int profile, const std::vector<TargetPickRow> &candidates)>;

// ---- 新方式（rules.combat = "vt"、BATTLE-VT-COMBAT.md §3）の能力と技の欄 ----
// 威力の元の種類（原作の str）。NONE は「書いていない」：新方式では attack×100% として読む。
enum VtStrType { VT_STR_NONE = -1, VT_STR_ATTACK = 0, VT_STR_MAGIC = 1, VT_STR_ATTACK_MAGIC = 2,
		VT_STR_ATTACK_DEXT = 3, VT_STR_MAGIC_DEXT = 4, VT_STR_FIXED = 5, VT_STR_FIXED_VT_ORIGINAL = 6 };
constexpr int VT_CONSTI_DEFAULT = 5, VT_CONSTI_MAX = 10;
// 状態異常の種類（§5、段階④）。0〜6 はユニットごとに値を持つ（負の間は掛かっている）。7〜9 は命中のときだけ働く。
enum VtStatusKind { VT_ST_POISON = 0, VT_ST_PARALYSIS = 1, VT_ST_SILENCE = 2, VT_ST_CONFUSION = 3,
		VT_ST_ILLUSION = 4, VT_ST_STONE = 5, VT_ST_FEAR = 6, VT_ST_SUCK = 7, VT_ST_MAGSUCK = 8, VT_ST_DEATH = 9 };
constexpr int VT_STATUS_COUNT = 7, VT_ADD_KIND_MAX = VT_ST_DEATH;
// 途中保存には入れない（復元時は登録し直した今の値を残す。restore_checkpoint）。
// 能力の番号（#2037）。原作の能力の表（0x68D420）と同じ並び。能力を読む所は CombatModel::stat（battle_combat.cpp）の1か所。
enum UnitStat {
	STAT_HP = 0, STAT_MP, STAT_ATTACK, STAT_DEFENSE, STAT_MAGIC, STAT_MAGDEF, STAT_SPEED, STAT_DEXT, STAT_MOVE,
	STAT_HPREC, STAT_MPREC, STAT_COUNT
};
// 回復の部品が足し引きするもの（ClassicPart::stat、原作 0x551490・表 0x68D420）。
//   −1＝体力（何も書いていない）、0〜10＝能力（UnitStat）、11〜17＝状態異常の値（VtStatusKind の順）、18＝状態異常の全部（all）、
//   19＝表に無い名前（何もしない）。HEAL_STAT_LIST が立っていれば下の 19 ビットが名前の番号の集まり（add2 の並び）で、
//   HEAL_STAT_PICK_ONE も立っていれば当たるたびに1つを乱数で選ぶ（add_all でない）。
constexpr int HEAL_STAT_STATUS = STAT_COUNT, HEAL_STAT_ALL = STAT_COUNT + VT_STATUS_COUNT, HEAL_STAT_NOTHING = HEAL_STAT_ALL + 1;
constexpr int HEAL_STAT_LIST = 1 << 24, HEAL_STAT_PICK_ONE = 1 << 25, HEAL_STAT_MASK = (1 << (HEAL_STAT_ALL + 1)) - 1;
constexpr int HEAL_STAT_MAX = HEAL_STAT_LIST | HEAL_STAT_PICK_ONE | HEAL_STAT_MASK;

struct VtStats {
	float magic = 0, magdef = 0, dext = 0;
	std::vector<int8_t> consti;           // 属性の番号ごとの耐性の段階 0〜10（無い番号は 5）
	int str_type = VT_STR_NONE;           // 技の威力の元
	float str_pct = 100;                  // 威力の元の %（0 ならダメージ 0）
	float str_ratio = -1;                 // attack_magic の攻撃側の割合 %（負 = 書いていない：A = attack＋magic）
	int attr = -1;                        // 技の属性の番号（-1 = 属性なし）
	float range_adjust = 0;               // damage_range_adjust（0 = 使わない）
	// 行動の速さ（原作の speed、§2）。負 = 書いていない：今の cooldown と同じ間隔になる値を使う（vt_action_speed）。
	float action_speed = -1;
	// 魔力と回復（§4、段階③）。mp = 魔力の最大（兵種の mp）、hprec・mprec = 行動の回ごとに足す量。
	float mp = 0, hprec = 0, mprec = 0;
	// この型の技の消費魔力（技の mp。兵種に直接書くときは skill_mp）。0 以下 = 消費なし（原作の -1 も同じ）。
	float skill_mp = 0;
	// 状態異常の掛け方（§5、段階④）：技の add（種類 VtStatusKind と、耐性を見る属性の番号の組）と add_per（発動確率%）。
	std::vector<int8_t> add_kind;
	std::vector<int> add_attr;            // add_kind と同じ長さ。-1 = 属性なし（耐性は既定の 5）
	float add_per = 100;
	// 勇敢さ（原作 brave、Unit +0x18600、0x571B70 → 0x585430、書いていなければ 50）。接敵したての先制（#2425）の確率 %。
	int brave = 50;
	// 吹き飛ばしの耐性（#1892、原作 no_knock、Unit +0x1E4DC）。技の knock_power との乱数の勝負に使う。on は 1000000。
	int no_knock = 0;
	// 吸血で戻せる体力の上限（#1894、原作 heal_max、Unit +0xD8）：最大体力 × heal_max%。0 は最大体力、負は戻らない。
	float heal_max = 0;
	// 戦闘中に上げ下げできる幅（#2037、原作の attack_max など、%。UnitStat の番号ごと）。上限＝始めの値×% ÷ 100、
	// 下限＝始めの値×2 − 上限（0 以上）。0 以下は上げ下げしない（原作は書いていなければ 0）。兵種の欄。
	std::array<int16_t, STAT_COUNT> stat_max_pct{};
	float classic_move_scale = 1.0f;    // 移動力1に対応する速さ。能力加算と上限の丸めを原作単位で行う。
	int consti_of(int a) const {
		return a >= 0 && a < (int)consti.size() ? consti[a] : VT_CONSTI_DEFAULT;
	}
};

}  // namespace vx
#include "classic_core.h"
namespace vx {

// ---- 動き方の型（move_style、#1813） ----
// 部隊・兵がどう敵へ向かうかの決まりを、型ごとに切り替える。番号は GDScript の scripts/move_styles.gd の表と同じ。
// 型を足すとき：ここに1つ、Battle::move_by_style（兵）と Battle::update_squad の切り替え（部隊）に1つずつ、
// move_styles.gd の表に1行を足す。
enum MoveStyle {
	MOVE_STYLE_EX = 0,        // 今の動き（既定。照合値を変えない）
	MOVE_STYLE_CLASSIC = 1,   // 原作の動き（解析資料 REF_SIMPLE_BATTLE_ENGINE.md §22。静的解析だけで実機の照合はまだ）
	MOVE_STYLE_COUNT = 2
};
// 型ごとの調整値。今は既定の値だけ（データから変えられるようにするのは後で）。途中保存には入れない（復元時は今の値を残す）。
// 距離は原作の px（1マス＝32px。原作式の技と同じ換算 CLASSIC_PX）、時間は原作のコマ（1秒＝100コマ）。
struct MoveStyleParams {
	struct Classic {
		int search_ticks = 0;                // 敵を探し直す間隔（刻み）。0 = rules.retarget_interval_ticks（今の間隔と同じ）
		float order_frames = 100.0f;         // CPU の部隊が狙いを見直して隊列の移動を出し直す間隔（§22.5 の 100 反復。仮）
		int order_delay_frames = 100;        // 新しい狙いへの命令の前の待ち R(0, この値−1) コマ（§22.5 の R(0, 100)）
		float chase_path_ai_px = 64.0f;      // 隊列の残りの道がこれ以下なら近接の兵が1人で追う（CPU 側、§22.4）
		float chase_path_player_px = 32.0f;  // 同じ（人が操作する側）
		float attack_range_px = -1.0f;       // 兵が1人で追い始める距離。−1 = rules.engage_radius × 32（原作の既定は未確認）
		float escape_range_px = 0.0f;        // 射撃の兵が下がり始める距離。0 = 下がらない（原作の既定は未確認）
		float escape_run_px = 64.0f;         // 下がる距離（兵種に escape_range だけ書いたときの既定。仮）
		float escape_stop_px = 32.0f;        // 下がる先の手前これ未満で止まる（§22.4 の IdleMove）
		float hand_px = 10.0f;               // 射撃の兵が「隣に敵がいる」とみなす隙間（届いていて、これ以内なら歩かない。仮）
		float keep_form_frames = 100.0f;     // keep_form の部隊がまとまりを調べる間隔（§22.5）
		float keep_form_ratio = 0.5f;        // 中心の近くにいる兵の割合がこれ未満なら組み直す（§22.5）
	} classic;
};
// 兵種ごとの動き方の欄（原作の def の欄と同じ名前、px）。負 = 書いていない（型の既定を使う）。途中保存には入れない。
struct UnitMoveTuning {
	float attack_range = -1.0f, escape_range = -1.0f, escape_run = -1.0f;
	float wake_range = 0.0f;               // 目標がこれより遠い間は動かない。0 = 使わない（§22.4）
	float cavalry_range = 0.0f;            // 狙いとの距離をこれより近づけない（騎兵など、#2425）。0 = 使わない
};
// 兵ごとの動き方の状態（classic で使う。ex では変えない）。途中保存は版35の欄。
struct UnitMoveState {
	bool chase = false;                    // 隊列を離れて自分の目標を追っている
	bool escape = false;                   // 下がる先へ向かっている
	bool woke = false;                     // wake_range を一度越えて近づいた（以後 wake_range を使わない）
	Vec2 escape_to;                        // 下がる先（マスの座標）
	// cavalry_range（#2425、原作 0x57DD10）。途中保存は版35の欄（版は上げない）。
	bool cav_stop = false;                 // 距離を保つため立ち止まっている（次の部隊の命令まで。原作の「経路を消す」）
	float hit_frames = 0.0f;               // 撃たれてからの残り（原作のコマ。原作 +0x1E55C）。正の間は距離に関係なく下がる
	int engage = 0;                        // 戦いに加わった数え（原作 +0x1A8）。軍が「戦いが始まった」かを見るのに使う
	float cav_walk = 0.0f;                 // 命令で歩き出してから、立ち止まれるまでに歩く残り（マス。原作は1歩の途中で判断しない）
	// 軍の作戦の部隊の進み方（#2425 ②、原作 0x569730 → 0x5769B0）：命令の時に、行き先（狙いの位置）に隊列の枠を作り、
	//   兵それぞれが自分の枠まで自分の道を自分の速さで歩く。途中保存には入れない（仮。巻き戻すと次の命令まで隊列に付いて行く）。
	bool marching = false;
	std::vector<Vec2> march_path;          // 自分の枠までの道（マスの座標）
	int march_i = 0;
	Vec2 march_goal;                       // 自分の枠
	bool march_waiting = false;            // 枠に着いた・追い終わった：次の命令まで立って待つ（偽なら今までどおり隊列に付いて行く）
};
// 部隊ごとの動き方（型の番号と状態）。途中保存は版35の欄。
struct SquadMoveState {
	int style = MOVE_STYLE_EX;
	bool keep_form = false;                // 隊列を保つ（§22.5。既定は切）
	int target = -1;                       // classic：CPU の部隊が向かう敵のユニット（中心の狙い）
	int delay = -1;                        // classic：命令までの残りの刻み（−1 = 予約なし）
	int timer = -1;                        // classic：次に狙いを見直すまでの刻み（−1 = まだ始めていない）
	int form_timer = -1;                   // classic：次にまとまりを調べるまでの刻み
	bool regroup = false;                  // classic：組み直し中（中心が待ち、兵は隊列の位置へ戻る）
};

constexpr int CLASSIC_GUN_KEYS = 4096;   // gun_delay の名前の種類の上限（#1980。battle_sim.gd の GUN_KEYS と同じ）

struct UnitType {
	VtStats vt;                           // 新方式の能力・技の欄（旧方式では使わない）
	UnitMoveTuning move_tuning;           // 動き方の欄（#1813）。途中保存には入れない（復元時は今の値を残す）
	// 原作式の技（#1493）：Battle::classic_book の技の番号（−1 = 使わない）。距離は原作の px（当たりの中心どうし）。
	int classic_skill = -1;
	// 入口で直接召喚する技には従来の既定を残す。後続の召喚には明示した上限のみ使う。
	bool classic_summon_max_set = false;
	bool test_special_target = false;      // 編成テストの標的だけは移動0でも自動の必殺技を試せる。
	int classic_summon_max = 12;   // 原作式の召喚：1人が戦闘中に呼べる数（原作の summon_max。既定は実機で見た 12、仮）
	// 合図 HA（BATTLE-HOOKS.md §5）：この型で技を始めたら EV_CAST を出す。途中保存には入れない（復元時に登録し直す）。
	bool notify_cast = false;
	float classic_range_min = 0, classic_check = 0;
	// 1人に複数の技（#1797）：ほかの原作式の技を持つ型（技の型）の番号を、原作の技の一覧の順に並べる（8 個まで）。
	// 攻撃するときは自分の技 → この順に見て、使える最初の技を使う（原作 0x57C180）。途中保存には入れない（準備で作り直す）。
	std::vector<int> classic_alternates;
	// 1人に複数の技（#1112、新方式の技）：ほかの技の型の番号を使う順に並べる（31 個まで）。原作式の技は classic_alternates で、
	// 両方を同じ型に持たせない。攻撃するときは自分の技 → この順に見て、届いて使える最初の技を使う（原作 §5.1 と同じ選び方）。
	// 途中保存には入れない（準備で作り直す）。
	std::vector<int> skill_alternates;
	// gun_delay（#1824、原作 §5.1）：使った後、同じ名前（番号）の技を「回数＋1」回の行動のあいだ使わない。−1＝無し。
	int classic_gun_key = -1;
	int classic_gun_delay = 0;
	bool classic_opening_summon = false;   // 自動選択で通常攻撃より先に試す、無消費の開幕召喚
	// 突撃（func charge、#1929、原作 0x571B70・0x546A30）：突撃の技を持つ技の型の番号（−1＝無し）と、
	// 地形の番号ごとの移動の型の地形の値（原作 movetype の consti。無い番号は 5）。途中保存には入れない（準備で登録し直す）。
	int classic_charge = -1;
	std::vector<int> classic_consti;
	// 押し合いの半径（マス、#1990、原作 radius_press・Unit +0x22C）。0 ＝ radius を使う（今までどおり）。
	// 当たり・目標選びは radius のまま。途中保存には入れない（準備で登録し直す）。
	float press_radius = 0;
	// HP が減ると逃げる（#1992、原作 brave・0x57DBB0）。retreat_at は逃げ始める HP の割合（0 ＝ 逃げない）、
	// retreat_speed は逃げている間の歩く速さの倍。途中保存には入れない（準備で登録し直す）。
	float retreat_at = 0, retreat_speed = 2;
	// 全軍の撤退で比べる1人の戦力（原作 UnitDef +0x1C4、0x587CC0。def の strength）。0 なら最大体力 ÷ 10（仮）。途中保存には入れない。
	float army_strength = 0;
	TargetSpec target;                    // 対象選び（補助の技、#1792 からは範囲の当たりと回復も）。途中保存には入れない
	// #1792：技に対象の指定（target の欄）がある。範囲の当たり（resolve_area_impact）と回復（resolve_ally_heals）は
	// これが真のときだけ共通の対象選びを使い、偽なら今までの決め方のまま（照合値を変えない）。途中保存には入れない。
	bool target_enabled = false;
	AllyBuffDef ally_buff;                // 補助の技。途中保存には入れない（復元時は今の型の値を残す）
	int friendly_fire = 0;                // 味方への当たり方：0=当たらない 1=味方の建物だけ 2=味方の兵と建物
	FixedStrike fixed_strike;
	HomingDef homing;
	PiercingDef piercing;
	InstantBeamDef instant_beam;
	RicochetDef ricochet;
	ChainDef chain;
	ProjectileVolleyDef projectile_volley;
	AreaBurstDef area_burst;
	GroundFieldDef ground_field;
	GroundFieldDef impact_field;
	double impact_field_delay = 0;
	int impact_field_effect = -1;
	bool impact_field_on_range_end = false;
	GroundFieldDef range_end_field;
	double range_end_field_delay = 0;
	int range_end_field_effect = -1;
	std::array<GroundFieldGroup, 3> field_groups;
	std::array<MixedHomingGroup, 3> mixed_homing;
	GroundFieldDef flight_field;
	double flight_field_interval = 0;
	int flight_field_effect = -1;
	HomingDef homing_child;
	double homing_child_interval = 0;
	float homing_child_power = 0;
	int homing_child_effect = -1;
	int homing_child_next_profile = -1;
	std::vector<HomingChildOption> homing_child_options;
	int homing_child_mode = CHILD_ORDERED;
	std::array<TerminalHomingChildren, 2> terminal_children;
	std::vector<HomingChainProfile> chain_profiles;
	std::vector<HomingChainOption> chain_options;
	bool valid_homing_chain() const;
	bool has_ground_expiry() const;

	bool valid_mixed_homing(int channel) const {
		const MixedHomingGroup &group = mixed_homing[channel];
		if (group.order.empty()) return true;
		if (homing.speed <= 0 || group.order.size() > HOMING_CHILD_OPTIONS
				|| group.mode < CHILD_ORDERED || group.mode > CHILD_TOGETHER
				|| !(channel == 2 ? group.interval >= 0.1 && group.interval <= 10 : group.interval == 0)) return false;
		const int children = (int)(channel == 2 ? homing_child_options.size() : terminal_children[channel].options.size());
		const int fields = (int)field_groups[channel].options.size();
		std::array<bool, 2 * HOMING_CHILD_OPTIONS + 1> seen{};
		for (int entry : group.order) {
			if (entry == 0 || entry < -children || entry > fields
					|| entry < -HOMING_CHILD_OPTIONS || entry > HOMING_CHILD_OPTIONS
					|| seen[entry + HOMING_CHILD_OPTIONS]) return false;
			seen[entry + HOMING_CHILD_OPTIONS] = true;
		}
		return true;
	}

	const HomingChildOption *child_option(int encoded_slot) const {
		if (encoded_slot < 0 || encoded_slot >= 3 * HOMING_CHILD_OPTIONS) return nullptr;
		const int route = encoded_slot / HOMING_CHILD_OPTIONS;
		const auto &options = route == 0 ? homing_child_options : terminal_children[route - 1].options;
		const int slot = encoded_slot % HOMING_CHILD_OPTIONS;
		return slot < (int)options.size() ? &options[slot] : nullptr;
	}
	float child_power(int encoded_slot) const {
		return encoded_slot < HOMING_CHILD_OPTIONS ? homing_child_power :
				terminal_children[encoded_slot / HOMING_CHILD_OPTIONS - 1].power;
	}

	SummonWave summon_wave;
	float ally_heal_amount = 0;
	int on_hit_effect = -1;
	float hp = 1, atk = 1, def = 0, reach = 0.3f, cooldown = 1, speed = 1, radius = 0.5f;
	bool ranged = false;
	bool projectile_muzzle = false;
	bool record_projectile_launch = false;
	bool fly = false;
	int mt = 0;                           // 動き方の番号（0 = 歩き、1 = 飛行、2 以降 = 追加した動き方）
	std::vector<float> resist;            // 耐性の番号ごとの強さ（1 = 効かない、負 = 弱点）
	std::vector<std::pair<int, EffectApply>> tag_applies;   // （印の番号, 効果）：その印の地形にいる間だけかかる
};

// 追加した動き方（水上歩行・騎馬など）の、マスごとの通りやすさと、道探しの下ごしらえ
struct MoveLayer {
	int max_step = 6;                     // 登れる段差
	std::vector<uint8_t> walk;            // マスごとに入れるか
	std::vector<int> cost;                // マスごとの進む重さ（10 が普通）
	std::vector<float> speed;             // マスごとの速さの倍率
	std::vector<int> in_nb, in_cost, region;
};

struct Zone {
	int shape = 0;                        // 0 = 円、1 = 四角
	float cx = 0, cy = 0, r = 0;          // 円
	int x0 = 0, y0 = 0, x1 = 0, y1 = 0;   // 四角（両端のマスを含む）
	uint32_t effect_bit = 0;
	int effect_def = -1, stacks = 1;     // かける効果（-1 = 印だけ）
};

// 時間つきの当たり判定（災害ギミックなど）。t0 刻み目から t1 刻み目の手前まで有効。
// 中にいるユニットは、毎秒 dps のダメージを受け、push（マス/秒）の向きに押し流される
// 流れ（shape 2、#817）：path（マス単位の点の並び）をなぞって前線が t0 から front_speed（マス/秒）で進み、
// 前線が通った所の、道筋から width/2 マス以内に当たる。押す向きはいちばん近い区間の向き×strength（マス/秒）。
// tail（秒）が 0 より大きいと、前線が通ってからその秒数だけ当たる（0 = t1 まで当たり続ける）。
// front_speed が 0 以下なら道筋全体が最初から当たる。
struct Hazard {
	int shape = 0;                        // 0 = 円、1 = 四角、2 = 流れ
	float cx = 0, cy = 0, r = 0;
	int x0 = 0, y0 = 0, x1 = 0, y1 = 0;
	int t0 = 0, t1 = 0;
	float dps = 0;
	Vec2 push;
	bool hit_fly = false;                 // 飛んでいるユニットにも当たるか
	// 爆風として壁を越えない（物の爆発 break_blast）。円だけ。中心から相手への線が blocks_shots の物・橋の板に
	//   遮られたら当たらない（決まりは battle_shot_block.cpp の blast_reaches）。止める物も下を通れる橋も無い地図では見ない。
	bool walls = false;
	// 流されている間の自分の歩き（#818）。0 = 今まで通り（押されながら歩ける）、1 = 弱まる（歩きの速さ×walk_scale）、
	// 2 = 運ばれる（中にいる間は自分で歩けない。押す力だけで動く）。押す向きが 0 でも中では効く。
	int sweep = 0;
	float walk_scale = 0.3f;
	std::vector<Vec2> path;               // 流れの道筋（マス単位）
	float front_speed = 0, width = 0, strength = 0, tail = 0;
};
enum HazardSweep { SWEEP_NONE = 0, SWEEP_WEAKEN = 1, SWEEP_CARRY = 2 };
enum HazardShape { HAZARD_CIRCLE = 0, HAZARD_RECT = 1, HAZARD_FLOW = 2 };

// 部隊の自動指揮や移動の型とは独立した、個人の技選択。未指定の戦場は既存条件。
enum class AttackAI { Existing, Auto, Cautious };

struct Rules {
	int tick_rate = 30;
	int max_step = 6;
	int uphill_cost = 2;
	float uphill_speed = 0.7f;
	float downhill_speed = 1.1f;
	int melee_max_height_diff = 16;
	float high_ground_damage_per_step = 0.012f;
	int high_ground_damage_max_steps = 25;
	float ranged_range_per_step = 0.06f;
	float damage_random = 0.1f;
	int retarget_interval_ticks = 10;
	float engage_radius = 5.0f;
	int time_limit_ticks = 9000;
	// 新方式（rules.combat = "vt"）の表。途中保存には入れない（復元時は今の値を残す）。
	struct Vt {
		bool enabled = false;
		// 耐性の段階ごとの倍率。段階 0 は致死（lethal_damage）、段階 10 は 0 として別に扱う。
		std::array<float, VT_CONSTI_MAX + 1> consti_rate{0.0f, 2.5f, 2.0f, 1.5f, 1.25f, 1.0f, 0.8f, 0.6f, 0.4f, 0.2f, 0.0f};
		float damage_min = 0.8f, damage_max = 1.2f;
		float lethal_damage = 1000000.0f;
		float btl_min_damage = 1.0f;
		// 行動のゲージ（§2、段階②b）：毎刻み speed×(100÷tick_rate) を足し、この値で「行動の回」・技を使える。
		float action_border = 4000.0f;
		// 行動の回の後に戻すゲージ1の値の範囲（原作は −400〜0）。
		float action_reset_min = -400.0f, action_reset_max = 0.0f;
		// 原作の 1 秒のコマの数（#2129）。原作の戦闘は 1 コマに 1 回計算を進め、普段は 1 秒 25 コマ、高速（Z キー）で 100。
		// 行動のゲージ・原作式の弾・滑り・吹き飛び・命令の遅れのコマをこの値で秒に直す。既定 100 は今までの作品の動きのまま。
		float frames_per_sec = 100.0f;
		// 歩く速さの換算（原作の move → マス/秒）。1 = 今の速さの値そのまま。
		float move_scale = 1.0f;
		// 状態異常（§5、段階④）。状態の値の満タン・下限、1秒あたりの戻り、量の乱数の範囲（攻め側 = 原作の
		// damage_min2〜damage_max2、受け側）、耐性の段階ごとの修正値、即死の量の境目、状態 → 効果の番号（-1 = 印だけ）。
		float status_hp = 100.0f, status_floor = -500.0f, status_recover = 20.0f;
		float status_min = 0.5f, status_max = 1.0f, status_guard_min = 0.25f, status_guard_max = 0.75f;
		std::array<float, VT_CONSTI_MAX + 1> status_rate{10.0f, 2.0f, 1.75f, 1.5f, 1.2f, 1.0f, 0.8f, 0.66f, 0.57f, 0.5f, 0.0f};
		float death_threshold = 100.0f;
		// 原作式の技の状態異常（#1894）。行動の回ごとの状態の値の戻り（原作 unit_status_rec。0 なら戻さない）、
		// 幻覚で技が出ない確率%（unit_illusion_miss）、混乱で弾の狙う側が入れかわる確率%（unit_confusion_miss）。
		float status_recover_action = 0.0f;
		int illusion_miss = 50, confusion_miss = 50;
		// 毒の間、行動の回ごとに最大体力の poison_per% を減らす（原作 0x57BAD8 の unit_poison_per。0 なら減らさない）。
		float poison_per = 0.0f;
		std::array<int, VT_STATUS_COUNT> status_effect{-1, -1, -1, -1, -1, -1, -1};
		// 全軍の撤退（原作 0x447810・0x44CF80、研究 REF_BATTLE_AI_MORALE §B）。既定は切る（Ex の戦場は今までどおり）。
		//   閾値 T＝max(coe[2]/100, B − W + 2W×r)、B＝kosen×coe[1]/100、W＝B×coe[0]/100、r は 0〜1 未満（陣営ごと、戦闘の始めに決める）。
		//   army_review_frames（原作のコマ）ごとに、敵の部隊の兵の戦力 ÷ 自軍の戦力 > T なら、その陣営の兵が全員逃げ始める。
		std::array<AttackAI, 2> attack_ai{};
		int btl_unitmax = 500;   // 陣営ごとの召喚判定。原作の context で上書きできる。
		int special_use_percent = 80;   // 移植対象の unit_specialuse_per。乱数でなく対象周辺の割合。
		bool army_retreat = false;
		// 未指定の戦場は従来通り出撃地点へ戻る。指定時だけ陣営別に場外離脱を許す。
		bool has_retreat_destinations = false;
		std::array<bool, 4> retreat_destinations{};
		std::array<float, 3> army_retreat_coe{20.0f, 5.0f, 200.0f};
		float army_kosen = 50.0f;
		// 軍の作戦を見直す間隔（原作のコマ）。原作 0x44790A〜0x44792B は context の unit_keep_form が on なら 400、off なら 200
		//   （0x65C150。研究 2026-12-18）。全軍の撤退の見直しと、下の軍の作戦（army_tactics）の両方がこの間隔で動く。
		float army_review_frames = 200.0f;
		// 原作の軍の作戦（army_tactics、battle_army_tactics.cpp、研究 REF_BATTLE_AI_MORALE §Z・§AD〜§AF）。既定は切る。
		//   入れると、原作の動き（move_style "classic"）で CPU が動かす部隊は、自分で狙いを決めず、陣営ごとの作戦で狙う敵の部隊を決める。
		//   作戦 1＝敵の部隊の戦力の合計が最大（または最小）の部隊に全部隊を集める、2＝距離の近い順に散らして割り当てる、
		//   3＝部隊の狙いを外し、兵が1人ずつ敵を追う。0 は開戦直後（最初の見直しで 1 か 2 になる）。
		//   数は原作の context と同じ名前（btl_battlemode・btl_mode_coe・btl_chargemode・btl_attackmode・btl_raidback。既定は原作の既定）。
		bool army_tactics = false;
		// 接敵したての先制（#2425、原作 0x57AD56〜0x57AEAD → 0x57BBA0）：歩いてきた兵が隣の敵に新しく出会ったら、
		//   行動のゲージを待たずに近接の技で斬りかかる。原作式の技の兵だけ（battle_classic.cpp の classic_first_strike）。
		bool first_strike = true;
		// 騎兵などの距離を保つ動き（#2425、原作 0x57DD10・0x57DEE0、研究 REF_BATTLE_AI_MORALE §W・§AG）：
		//   兵種に cavalry_range（px）を書いた CPU の兵は、狙いがその距離より遠ければ立ち止まり、近づかれたり撃たれたりしたら
		//   escape_run の 2 倍下がる。軍の様子によっては使わない（update_army_cavalry）。動き方 classic の部隊だけ。
		bool cavalry_range = true;
		// 回復役（治療・回復・能力強化の兵）の CPU の相手の選び方（#2425 ⑥、原作 0x57F570・0x599330 など、研究 REF_BATTLE_AI_MORALE §O・§P）：
		//   体力は「体力の割合の低い順」（吸血の残り heal_max が尽きた人は外す）、魔力は「魔力の割合の低い順」、状態の治療は近い順に並べ、
		//   候補が5人以上なら先頭4人を混ぜてから、届く（random_space_min 以上・range 以下）最初の1人を選ぶ。
		//   切ると今までどおり（体力は失った量の多い順）。動き方 classic の CPU の部隊だけ（battle_classic.cpp の classic_support_applies）。
		bool classic_support_ai = true;
		// 突撃の駆け込み（#2425 ⑦、原作の通常戦闘 0x57E1D0・0x579290・0x550E70）：突撃の技は弾として出さず、
		//   目標へ当たりを1回すぐ与え、撃ち手が目標へ駆け込み、次の部品（next）を出す。溜めの減りは h＝max(1, height)。
		//   切ると今までどおり（突撃の技そのものを rush 回撃つ。battle_classic.cpp の try_classic_charge）。
		bool charge_dash = true;
		float army_battlemode = 100.0f, army_mode_coe = 33.0f, army_chargemode = 25.0f, army_attackmode = 100.0f;
		float army_raidback = 50.0f;
	} vt;
};

struct StrikeState {
	int start_tick = -1, target = -1;
	Vec2 point;
	bool hit = false;
	Vec2 lunge_origin, lunge_offset;
	bool lunge = false, interrupted = false;
	int cast_profile = -1;
};

struct AreaBurstState {
	int start_tick = -1, impact_tick = -1;
	Vec2 center;
	float radius = 0;
	int pulse_index = 0;
	int cast_profile = -1;
};

// 各人材の派生の順番を、普段の技と指定技の間で混ぜない。
struct CastProfileCursor {
	int profile = -1;
	std::array<uint32_t, 2> fields{}, terminals{};
	std::vector<std::array<uint32_t, 4>> chains;
};

// 原作式の技で撃ち手が滑る（slide、#1690）。距離・速さは px（原作の単位）。
struct ClassicSlide {
	Vec2 dir;                      // 滑る向き（長さ1、マスの座標）
	float out = 0;                 // これから滑る距離 px
	float back = 0;                // 戻る距離 px（滑り終わってから）
	float speed = 0;               // px/コマ
	float delay = 0;               // 滑り始めまでのコマ
	bool stamp = false;            // 滑った先に留まる
	// 突撃の駆け込み（charge_dash、#2425 ⑦）：いちばん遠い所に着いた瞬間に出す次の部品（部品の番号。−1＝なし）と、
	// その狙い（目標の兵の番号と、駆け込みを始めたときの目標の位置＝マスの座標）。途中保存は版35の終わりに足した欄。
	int pending = -1;
	int pending_target = -1;
	Vec2 pending_aim;
	bool active() const { return out > 0.0f || back > 0.0f; }
};

// 原作式の技の吹き飛ばし（#1892、原作 Unit +0x1E4E0〜+0x1E4F0）。残りがある間は行動・歩き・回復をしない。
struct ClassicKnock {
	Vec2 dir;                      // 動く向き（長さ1、マスの座標）
	float left = 0;                // 残りの距離 px
	float speed = 0;               // px/コマ
	bool active() const { return left > 0.0f; }
};

struct Unit {
	std::array<uint32_t, 2> field_occurrences{}, terminal_child_occurrences{};
	std::vector<std::array<uint32_t, 4>> chain_occurrences;
	ProjectileVolley volley;
	StrikeState strike;
	ClassicSlide classic_slide;       // 原作式の技の slide（#1690）
	ClassicKnock classic_knock;       // 原作式の技の吹き飛ばし（#1892）
	// 原作式の召喚（#1583）。classic_summon_level ≥ 0 は原作式の技で呼ばれたユニット（その強さ %）。
	// classic_summons はこの人が戦闘中に呼んだ数（倒れても減らない。原作の summon_max と比べる）。
	float classic_summon_level = -1;
	int classic_summons = 0;
	int classic_chain_summons = 0;   // 弾から出た召喚（正規兵など）で呼んだ数。上限には数えない（#2243）
	int classic_specials = 0;          // 必殺技（special、#1586）を使った回数
	std::vector<int> classic_gun_wait; // gun_delay の名前（番号）ごとの残りの回数（#1824）
	std::vector<int> classic_special_uses; // 必殺技を技（技の番号）ごとに使った回数（#2140、原作 +0x1E4C4）
	int classic_wait = 0;              // delay の待ちの残りの回数（#1862）。残っている間はどの技も使わない
	int classic_slow_time = 0;         // 技中移動力の残りの回数（#1877、原作 +0x1E54C）。残っている間は歩く速さに classic_slow_per を掛ける
	float classic_slow_per = 1.0f;     // 技中移動力の倍率（原作 +0x1E550）
	int classic_charge = 0;            // 突撃の溜め（#1929、原作 +0x1868C）。32px 歩くごとに増える（先制の「歩いてきた」にも使う）
	int classic_latch = -2;            // 前の刻みの隣の敵（原作 +0x1E570、先制の判定用）。−1＝いない、−2＝まだ見ていない（途中保存しないので、開き直した直後は先制しない）
	float classic_charge_walk = 0;     // 突撃の溜め：次の1歩までに歩いた px
	bool retreating = false;           // 逃げている（#1992、原作 +0x1867E）
	Vec2 home;                         // 出た位置（#1992。逃げる先の陣営の真ん中を出すのに使う）
	AreaBurstState area_burst;
	int summon_source = -1, summon_alive = 0;
	int summon_start = -1, summon_due = -1;
	int summon_profile = -1, summon_source_profile = -1;
	std::vector<CastProfileCursor> cast_cursors;
	int id = 0, team = 0, type = 0, squad = -1;
	Vec2 pos, facing{1, 0}, slot;         // slot = 隊列の中の位置（x = 前後、y = 左右）
	// Transient non-rig sprite mirror. Zero follows natural facing.
	int8_t classic_sprite_mirror = 0;
	int8_t classic_sprite_mirror_before_update = 0;
	bool sprite_mirrored() const { return classic_sprite_mirror != 0 ? classic_sprite_mirror < 0 : facing.x - facing.y < 0.0f; }
	void set_facing(Vec2 dir) { facing = dir; classic_sprite_mirror = 0; }
	float hp = 1, max_hp = 1, cooldown = 0, radius = 0.5f;
	bool alive = true, fly = false;
	bool defeat_anchor = false; // この戦場で戦闘不能になった地点が使える。
	int mt = 0;                           // 動き方の番号（UnitType と同じ）
	// 橋の上と下（#49、battle_under.cpp）：0 = ふつうの面、1 = 下を通れる橋のマスで橋の上、2 = 橋の下。
	//   下を通れる橋が地図に無ければいつも 0（今までと同じ）。
	uint8_t lv = 0;
	// 立つ面（橋の上か、それ以外か）が隊長と違う兵が、隊長の面へ自分で歩く道（Ex の動き方、battle_under.cpp の follow_leader_face）。
	//   下を通れる橋が地図に無ければいつも空。途中保存は版35の末尾（下の面があるときだけ）。
	std::vector<Vec2> face_path;
	int face_path_i = 0, face_path_tick = -1000;
	bool fixed = false;                   // 動かない物（城門・家・世界樹など、体力のある建物）。動かず、攻撃もしない
	bool auto_target = true;              // 敵が自分から狙うか（建物は城門など一部だけ）
	int target = -1, next_search = 0, h = 0;
	uint32_t effects = 0;                 // 今かかっている効果（ビット）
	std::vector<ActiveEffect> active;     // かかっている効果（効果の番号の順）
	float m_speed = 1, m_atk = 1, m_cooldown = 1, m_def = 0, m_range = 0;   // 効果で変わった数値
	// 個別の能力の加算（レベルの成長など。兵種の値に足す。既定 0）。set_unit_growth で置き換える
	float add_hp = 0, add_atk = 0, add_def = 0, add_speed = 0;
	// 戦闘中の能力の足し分（#2037、原作式の回復の部品の attr。原作 0x551490）。UnitStat の番号ごと。途中保存は版35の欄
	std::array<float, STAT_COUNT> stat_bonus{};
	int person = -1;                      // 隊長ユニットだけに付く人材の番号（-1 = なし）。版29で保存
	// 技を封じられている（GDScript が持つ封印の写し）。途中保存には書かない（復元で false に戻る。版29のまま）
	bool skill_sealed = false;
	// 新方式（rules.combat = "vt"）の行動のゲージ（§2）。1本目 = 行動の回、2本目 = 技。旧方式では使わない。
	// 途中保存は新方式の戦闘だけ版30で書く（旧方式の保存の中身は変えない）。
	float vt_action_gauge = 0, vt_skill_gauge = 0;
	// 新方式の今の魔力（§4、段階③）。最大は型の vt.mp。戦闘開始時は最大。途中保存は新方式の戦闘だけ版31で書く。
	float vt_mp = 0;
	// 新方式の状態異常の値（§5、段階④。VtStatusKind の 0〜6）。満タンは rules.vt.status_hp、負の間は掛かっている。
	// 途中保存は新方式の戦闘だけ版32で書く。
	std::array<float, VT_STATUS_COUNT> vt_status{};
	// 吸血で戻した体力の半分の合計（#1894、原作は +0xD8 の残りから引く）。残り＝上限 − これ。途中保存は版35の欄
	float classic_suck_used = 0;
	// 元の人材の番号（召喚 SA。人材の写しと本人に同じ番号）。途中保存に書かない（GDScript が復元のたびに入れ直す）
	int origin = -1;
	UnitMoveState mv;                     // 動き方の状態（#1813、classic で使う）。途中保存は版35の欄
};

// 設定された兵種だけ、発動直前の術者と対象の情報で作者の条件を調べる。
struct SkillCastGate {
	const uint8_t *enabled = nullptr;
	size_t count = 0;
	std::function<bool(const Unit &, const Unit *, int, int)> evaluate;

	bool permits(const Unit &caster, const Unit *target, int tick, int profile = -1) const {
		if (caster.skill_sealed) return false;   // 封じられた人は、作者の条件を調べる前に止める
		const size_t type = (size_t)(profile < 0 ? caster.type : profile);
		return !enabled || type >= count || enabled[type] == 0 ||
				(evaluate && evaluate(caster, target, tick, (int)type));
	}
};

enum Order { ORDER_NONE = 0, ORDER_MOVE = 1, ORDER_ATTACK = 2 };

struct Squad {
	int form = 0;                      // 隊列の形（0 = かたまり 1 = 横一列）
	bool hold = false;                 // CPU のとき、その場を守って動かない（城壁の上の弓兵など）
	int id = 0, team = 0, leader = -1;
	std::vector<int> members;             // 隊長も含む（id の順）
	Vec2 facing{1, 0}, goal;
	int order = ORDER_NONE, target_squad = -1;
	std::vector<Vec2> path;
	int path_i = 0, path_tick = -1000;
	bool manual = false, alive = true;
	bool withdrawn = false;            // 戦闘不能と区別して生存者を戦略へ返す。
	int follow_person = -1, follow_target = -1;
	// 移動命令の「着いたときに向く向き」。右クリック長押しドラッグで決める。
	// 保存（チェックポイント）には入れない。復元すると向きの指定だけが消え、移動は続く。
	bool has_arrive_facing = false;
	Vec2 arrive_facing{1, 0};
	// 召喚 SA：つなぐ先（ユニット番号）と半径。外にいる間は敵を追わずに戻る。
	// cpu_always：陣営の auto_team に関係なく CPU が動かす。どちらも途中保存に書かない（GDScript が入れ直す）
	int leash_unit = -1;
	float leash_radius = 0;
	bool cpu_always = false;
	bool leash_returning = false;      // 今の刻みで戻っている途中か（update_squad が毎回求める。保存しない）
	SquadMoveState mv;                 // 動き方の型と状態（#1813）。途中保存は版35の欄
};

// 表示側へ渡す「この刻みに起きたこと」
// 効果による体力増減は EV_EFFECT で通知する。b は対象、value は増減量。
// EV_BUFF：a=使った人 b=かかった人 value=重ね数 cast_profile=技の型。選んだ順に1人ずつ出す。
// EV_CAST（合図 HA）：a=使った人 b=狙った相手（無ければ -1）cast_profile=技の型（本人の型でも番号を入れる）。
//   notify_cast の型だけ。技を始めた所で1回（連射は始めの1回）。
// EV_ENDURE（合図 HA）：a=踏みとどまった人 b=使った状態の番号。
// EV_SUMMON_DUE（召喚 SA）：a=使い手 cast_profile=技の型。deferred の召喚の溜めが終わった刻みに1回。
// EV_CLASSIC_SOUND（#1776）：a=撃った人 value=原作式の技の部品の音の番号。部品が出た刻みに1回。
// EV_CLASSIC_MSG（#1805）：a=撃った人 value=原作式の技の部品の台詞の番号。部品が出た刻みに1回。
// EV_CLASSIC_CUTIN（#1923）：a=撃った人 value=カットインの番号。部品が出た刻みに1回。
// EV_CLASSIC_FLASH（#1983）：a=当たった相手 value=部品の番号。flash のある部品が当たったとき（見た目だけ）。
enum EventType { EV_HIT = 0, EV_DEATH = 1, EV_PROMOTE = 2, EV_HAZARD = 3, EV_EFFECT = 4, EV_HEAL = 5, EV_BUFF = 6,
	EV_CAST = 7, EV_ENDURE = 8, EV_SUMMON_DUE = 9, EV_CLASSIC_SOUND = 10, EV_CLASSIC_MSG = 11,
	EV_CLASSIC_CUTIN = 12, EV_CLASSIC_FLASH = 13, EV_RETREAT = 14, EV_SUPPORT_ICON = 15 };  // a=対象、value=能力番号、flags=1 は低下（0 は上昇）
// 時間で切れない状態の expire_tick（合図 HA）。remove_effect では外れる。
// EV_SUPPORT_ICON only: bit 0 chooses Down; bit 1 identifies new direct stat changes.
constexpr int SUPPORT_ICON_DOWN = 1;
constexpr int SUPPORT_ICON_DIRECT = 2;
constexpr int EXPIRE_NEVER = 2147483647;
constexpr int HIT_IMPACT_FIELD = 16;  // 追尾弾から出た設置技の命中。
constexpr int HIT_HOMING_CHILD = 128;  // 親と別の追尾弾が命中。
constexpr int HIT_FLIGHT_FIELD = 64;  // 飛行中に置いた設置技の命中。
constexpr int HIT_RANGE_END_FIELD = 32;  // 射程切れ専用に指定した設置技の命中。
constexpr int HIT_SECONDARY = 8;  // 元の弾とは別の効果による命中。
constexpr int HIT_IMPACT_ONLY = 4;  // 追尾弾や範囲技は命中の光だけ出し、攻撃線は描かない。
struct Event {
	int type = 0, a = 0, b = 0, flags = 0;   // HIT: a=攻撃した b=された flags=1:飛び道具 2:高所 256 倍の桁:原作式の技の exp_per＋1（#1985）  DEATH: a  PROMOTE: a=部隊 b=新しい隊長  HAZARD: b=受けた value=ダメージ
	float value = 0;
	int cast_profile = -1;
};

struct CombatModel;   // 能力の計算の型（battle_combat.h）
struct SquadTactics;  // CPU の思考の型（battle_tactics.h）

class Battle {
public:
	// ---- 準備 ----
	void set_map(int w, int h, const std::vector<int> &heights, const std::vector<uint8_t> &walk,
			const std::vector<int> &move_cost, const std::vector<uint32_t> &terrain_effects);
	// 地面と覆いを記録して、移動・印・効果に共通に使う地形番号を返す。cells が空なら地図全体。
	std::vector<int> set_terrain_layers(const std::vector<int> &ground, const std::vector<int> &cover, const std::vector<int> &cells);
	void add_zone(const Zone &z) { zones.push_back(z); }
	void add_hazard(const Hazard &hz) { hazards.push_back(hz); }
	void set_rules(const Rules &r) { rules = r; edges_current.clear(); }
	// 新方式の表だけを入れ直す（新しく作った計算へ途中保存を戻した後に。表は途中保存に入らない）。
	void set_vt_rules(const Rules::Vt &v) { rules.vt = v; }
	// 効果の秒数を戦闘の刻みに換算するための値を返す。
	int tick_rate() const { return rules.tick_rate; }
	// ---- 効果（begin より前に定義を足す。番号は足した順） ----
	// 効果を登録し、地形や技から指定する番号を返す。
	int add_effect_def(const EffectDef &d) { effect_defs.push_back(d); has_untargetable_defs |= d.untargetable; has_ailment_defs |= d.stun || d.silence || d.confuse; return (int)effect_defs.size() - 1; }
	// 地形の効果と分類の印を組にして登録する。
	int add_terrain_kind(const TerrainKind &k) { terrain_kinds.push_back(k); return (int)terrain_kinds.size() - 1; }
	// マスの番号順に地形の種類を設定する。
	void set_cell_kinds(const std::vector<int> &kinds) { cell_kind = kinds; }
	// 地形が変化したマスだけ種類を差し替える。
	void set_cell_kinds_at(const std::vector<int> &cells, const std::vector<int> &kinds);
	// 兵種ごとに耐性を番号順に設定する。
	void set_unit_type_resist(int type, const std::vector<float> &r) { if (type >= 0 && type < (int)types.size()) types[type].resist = r; }
	// 新方式の能力・技の欄（add_unit_type の後に。旧方式の作品では呼ばない）
	// 新方式の魔力の最大（型の vt.mp）。旧方式・番号違いは 0。
	float vt_mp_max(int unit) const {
		if (!rules.vt.enabled || unit < 0 || unit >= (int)units.size()) return 0.0f;
		const int type = units[unit].type;
		return type >= 0 && type < (int)types.size() ? std::max(0.0f, types[type].vt.mp) : 0.0f;
	}
	// 能力の今の値（#2037、CombatModel::stat）。番号が範囲外なら 0。
	float unit_stat_at(int unit, int stat) const;
	bool set_unit_type_vt(int type, const VtStats &v) { if (type < 0 || type >= (int)types.size()) return false; types[type].vt = v; return true; }
	// 指定の印がある地形で兵種にかかる効果を追加する。
	void add_unit_type_tag_apply(int type, int tag, const EffectApply &a) { if (type >= 0 && type < (int)types.size()) types[type].tag_applies.push_back({tag, a}); }
	bool set_unit_type_on_hit_effect(int type, int def);
	// ---- 対象選び・補助の技（#1383） ----
	// 目印は begin より前に足す（番号は足した順）。途中保存には入れず、復元時は今の目印を残す。
	int add_target_mark(const TargetMark &m);
	bool set_unit_type_target(int type, const TargetSpec &spec);
	bool set_unit_type_ally_buff(int type, const AllyBuffDef &def);
	// 原作式の技（#1493）。部品を足して番号を受け取り、技（入口の部品）を作り、兵種に持たせる。
	// 部品の next の番号は足した部品の番号（読み込む側が「技ID#部品名」を番号に直す）。戦闘の開始前に呼ぶ。
	int add_classic_part(const ClassicPart &part);
	int add_classic_skill(int entry_part);
	bool set_classic_part_next(int part, int list, const std::vector<int> &next);
	bool set_unit_type_classic_skill(int type, int skill, float range_min_px, float check_px);
	bool set_unit_type_classic_alternates(int type, const std::vector<int> &profiles);
	bool set_unit_type_skill_alternates(int type, const std::vector<int> &profiles);
	bool set_unit_type_classic_charge(int type, int profile, const std::vector<int> &consti);
	// gun_delay（#1824）：key＝名前の番号（0〜CLASSIC_GUN_KEYS−1、#1980 で 4096 種類に）、delay＝回数（1〜10000）。key −1 で外す。
	bool set_unit_type_classic_gun_delay(int type, int key, int delay);
	// 待ちがあれば技を使わない：その技の gun_delay の待ち（#1824）か、撃ち手の delay の待ち（#1862、どの技も使わない）。
	bool classic_gun_waiting(const Unit &u, const UnitType &t) const {
		if (u.classic_wait > 0) return true;
		return t.classic_gun_key >= 0 && t.classic_gun_key < (int)u.classic_gun_wait.size() && u.classic_gun_wait[t.classic_gun_key] > 0;
	}
	// 技を使えたとき：gun_delay の待ちと、入口の部品の delay（原作 +0x20C → 撃ち手 +0x1E538 = delay + 1、#1862）。
	void classic_gun_start(Unit &u, const UnitType &t) {
		if (t.classic_skill >= 0 && t.classic_skill < (int)classic_book.skills.size()) {
			const int entry = classic_book.skills[t.classic_skill].entry;
			if (entry >= 0 && entry < (int)classic_book.parts.size() && classic_book.parts[entry].delay > 0) {
				u.classic_wait = classic_book.parts[entry].delay + 1;
			}
			// 技中移動力（#1877）：原作 0x57BE78。技の slow_time が今の残り以上なら、残りと倍率を書きかえる。
			if (entry >= 0 && entry < (int)classic_book.parts.size() && classic_book.parts[entry].slow_time >= u.classic_slow_time) {
				u.classic_slow_time = classic_book.parts[entry].slow_time;
				u.classic_slow_per = classic_book.parts[entry].slow_per * 0.01f;
			}
		}
		if (t.classic_gun_key < 0 || t.classic_gun_delay <= 0) return;
		if ((int)u.classic_gun_wait.size() <= t.classic_gun_key) u.classic_gun_wait.resize(t.classic_gun_key + 1, 0);
		u.classic_gun_wait[t.classic_gun_key] = t.classic_gun_delay + 1;
	}
	// 必殺技（special、#1586・#2140、原作 0x57BC10）：入口の部品の special が 1〜99 なら、その技は special 回まで。
	// 回数は技ごとに数える（原作はユニット +0x1E4C4 の集まりに技を足し、その技の数を比べる）。100 以上は回数を見ない。
	bool classic_special_spent(const Unit &u, int skill, int special) const {
		if (special <= 0 || special >= 100) return false;
		const int used = skill >= 0 && skill < (int)u.classic_special_uses.size() ? u.classic_special_uses[skill] : 0;
		return used >= special;
	}
	// 必殺技を使えたとき：その技の回数と、全部の合計（classic_specials）を 1 足す。
	static void classic_special_count(Unit &u, int skill, int special) {
		if (special <= 0) return;
		u.classic_specials++;
		if (special >= 100 || skill < 0) return;
		if ((int)u.classic_special_uses.size() <= skill) u.classic_special_uses.resize(skill + 1, 0);
		u.classic_special_uses[skill]++;
	}
	// 行動の回ごとに 1 減らす（原作は技を選ぶ前に減らす）。
	static void classic_gun_tick(Unit &u) {
		if (u.classic_wait > 0) u.classic_wait--;
		if (u.classic_slow_time > 0) u.classic_slow_time--;   // 技中移動力の残り（#1877）
		for (int &w : u.classic_gun_wait) if (w > 0) w--;
	}
	const std::vector<ClassicShot> &classic_shots() const { return classic.shots; }
	Vec2 classic_hitbox_axis(const ClassicShot &shot) const;
	const ClassicBook &classic_parts() const { return classic_book; }
	// Lua で作った部品（#1496）。parts の next の番号は、0 以上＝この組の中の番号、負＝登録した部品 (−n−1)。
	// 同じ key の組がもうあれば足さずにその最初の番号を返す。足せないとき −1。戦闘の途中でも呼べ、途中保存に残る（版34）。
	static constexpr int CLASSIC_LUA_PARTS_MAX = 2048;
	int add_classic_lua_graph(const std::vector<uint8_t> &key, std::vector<ClassicPart> parts);
	// 部品を持ち主から撃つ。at_unit ≥ 0 ならその人の所から出す。狙いは target（いなければ持ち主の狙い、それも無ければ向き）。
	// 魔力・待ちは使わない（技を使う条件ではなく、Lua から出す弾なので）。出した弾の数を返す。
	int fire_classic_part(int part, int owner, int target, int at_unit, bool dead_ok = false, bool death_skill = false);
	int classic_fixed_parts() const { return (int)classic_book.parts.size() - (int)classic_lua_parts.size(); }
	bool set_unit_person(int unit, int person);
	// 結果は out に入る（毎回 clear）。乱数は random のときだけ使う。
	// default_radius：spec.radius が 0（書いていない）ときの半径。負なら技の射程（reach + 射程の補正）。
	void select_targets(const Unit &caster, int profile, const TargetSpec &spec,
			Vec2 base_point, Vec2 direction, std::vector<int> &out, const TargetPickHandler *lua,
			float default_radius = -1.0f);
	// 人材が倒れた・いない、目印が無い → 偽。impact は着弾した地点（範囲の当たりの中心、#1792）。無ければ TB_IMPACT は偽。
	bool target_base_point(const Unit &caster, const TargetSpec &spec, Vec2 &point, const Vec2 *impact = nullptr) const;
	// 刻みの外（命中時の Lua など）だけで呼ぶ。pick が lua なら空。
	std::vector<int> select_for_script(int caster, const TargetSpec &spec);
	bool set_unit_type_field_option_effect(int type, int channel, int slot, int def);
	bool set_unit_type_impact_field_effect(int type, int def, int channel = 0);
	bool set_unit_type_homing_child_effect(int type, int def);
	bool set_unit_type_homing_child_slot_effect(int type, int slot, int def);
	bool set_unit_type_chain_effect(int type, int slot, int def);
	bool remove_effect(int unit, int def);
	// 技の封印の印を付け外しする（倒れた人にも付けられる）。範囲外は false。刻みの外だけで呼ぶ
	bool set_unit_skill_sealed(int unit, bool sealed);
	// 刻みの外（Lua の要求など）で体力を増減する。勝敗の後・範囲外・倒れた人・非有限の量は 0。
	// 体力を [0, 最大] に収め、0 になったら刻みの中と同じ kill で倒す。実際に変わった量を返す
	float adjust_hp(int unit, float delta);
	// 技などから1回だけかける。permanent なら時間で切れない（合図 HA）
	void apply_effect(int unit, int def, int stacks, bool permanent = false);
	// この型で技を始めたら EV_CAST を出す（合図 HA）。範囲外は false
	bool set_unit_type_notify_cast(int type, bool on);
	// 状態 def を「踏みとどまる」にする（合図 HA）。途中保存に入らないので、空の戦闘に読み込んだ後は登録し直す。範囲外は false
	bool set_effect_def_endure(int def, bool on);
	// 状態 def を「狙われない」にする（召喚 SA）。endure と同じく途中保存に入らない。範囲外は false
	bool set_effect_def_untargetable(int def, bool on);
	// ---- 召喚 SA（BATTLE-SUMMON-SKILLS.md §7）。どれも刻みの外で呼ぶ ----
	// center のまわりに types の順に出す。join が偽なら新しい部隊（先頭が隊長、陣営 team）、真なら使い手の部隊の兵。
	// 出た番号は out。部隊番号を返す。失敗 -1（勝敗の後・使い手が範囲外・team が 0〜2 の外・join で陣営違い・置き場所なし）
	int summon_units(int source, const std::vector<int> &unit_types, Vec2 center, bool join, int team, std::vector<int> &out);
	// 死亡の通知なしに外す（隊長なら部隊の次の人を隊長に）。
	bool dismiss_unit(int unit);
	bool set_unit_origin(int unit, int origin);
	// unit -1 で外す
	bool set_squad_leash(int squad, int unit, float radius);
	bool set_squad_cpu_always(int squad, bool on);
	// ---- 動き方の型（#1813） ----
	// 部隊の型（MoveStyle）と keep_form を決める。範囲外の番号・型は false（何も変えない）。戦闘の途中でも呼べる。
	bool set_squad_move_style(int squad, int style, bool keep_form);
	int squad_move_style(int squad) const { return squad >= 0 && squad < (int)squads.size() ? squads[squad].mv.style : -1; }
	MoveStyleParams move_params;          // 型ごとの調整値（途中保存に入れない。復元時は今の値を残す）
	// 戦闘の乱数で 0〜count-1。count <= 0 なら -1（乱数を引かない）
	int rng_index(int count);
	// ---- 動き方（2 以降を追加する。0 = 歩き・1 = 飛行は今まで通り） ----
	void set_traversal(const std::vector<uint8_t> &borders, const std::vector<int> &up, const std::vector<int> &down);
	void set_move_layer(int mt, int max_step, const std::vector<uint8_t> &walk, const std::vector<int> &cost, const std::vector<float> &speed);
	void set_layer_cells(int mt, const std::vector<int> &cells, const std::vector<uint8_t> &walk, const std::vector<int> &cost, const std::vector<float> &speed);
	bool independent_layers(int count) const;
	bool layer_walk_changes(int mt, const std::vector<int> &cells, const std::vector<uint8_t> &values) const;
	void update_layer_only(int mt, const std::vector<int> &cells, const std::vector<uint8_t> &walk, const std::vector<int> &cost, const std::vector<float> &speed);
	void finish_layer_changes();
	void set_unit_type_move(int type, int mt) { if (type >= 0 && type < (int)types.size()) types[type].mt = mt; }
	std::vector<int> regions_of(int mt) const;
	int add_unit_type(const UnitType &t);
	bool set_area_burst_repeat(int type, int count, double interval);
	void begin(uint64_t seed);
	int deploy_reserve(int team, int leader, Vec2 pos, Vec2 facing,
			const std::vector<int> &troops, int form, bool hold);
	int add_squad(int team, int leader_type, Vec2 pos, Vec2 facing);
	bool transform_unit(int unit, int type);
	bool switch_skill_profile(int unit, int type);
	// 個別の能力の加算を置き換える。最大体力が増えたら増えた分だけ体力も足し、減るなら体力を最大値で頭打ちにする
	bool set_unit_growth(int unit, float hp, float atk, float def, float speed);
	int add_fixed_structure(int team, int type, Vec2 pos, bool auto_target);
	bool retire_fixed_structures(const std::vector<int> &unit_ids);
	void add_troops(int squad, const std::vector<int> &types);   // 隊列を組んで兵を並べる
	// 隊列の形（add_troops の前に）。0 = かたまり（隊長の後ろに数列） 1 = 横一列（隊長の左右に並ぶ。城壁の上など）
	void set_squad_formation(int squad, int kind) { if (squad >= 0 && squad < (int)squads.size()) squads[squad].form = kind; }
	void set_unit_flags(int id, bool fixed, bool auto_target) { if (id >= 0 && id < (int)units.size()) { units[id].fixed = fixed; units[id].auto_target = auto_target; } }
	void set_squad_hold(int squad, bool on) { if (squad >= 0 && squad < (int)squads.size()) squads[squad].hold = on; }
	// 作戦の命令をやめて、CPU のふだんの動き（近くの敵を選ぶ）に戻す
	// 味方だけ通れる門のマスを丸ごと入れ替える（cells と teams は同じ長さ）
	void set_gate_cells(const std::vector<int> &cells, const std::vector<int> &teams);
	// 物が弾を止める・守る（#3117・#3118）：マスごとの値を丸ごと入れ替える（どちらも W×H の長さ。違う長さ・全部 0 なら「無し」）。
	//   block：弾を止める物の高さ（そのマスの地面の高さから上へ。0 = 止めない）。cover：遮蔽の割合 %（0〜100）。
	void set_shot_grid(const std::vector<uint8_t> &block, const std::vector<uint8_t> &cover);
	// 止められた弾が当たる物（#3117 の続き）：マスごとの耐久物のユニットの番号（−1＝いない）。空・長さ違いなら無し。
	void set_shot_owners(const std::vector<int> &owners);
	// 瓦礫の体力（#3117 の続き、battle_shot_block.cpp）：壊れた物 unit の瓦礫が止めた弾で削れる体力と守り。
	//   rubble_left は残り（−1＝瓦礫でない、0＝削れきって弾を通す）。
	void set_rubble(int unit, float hp, float armor);
	float rubble_left(int unit) const { return unit >= 0 && unit < (int)rubble_hp.size() ? rubble_hp[unit] : -1.0f; }
	// 物の爆発が中心から地面の点（景観物の足元など、ユニットでない物）に壁を越えずに届くか（scripts/scenery.gd が使う。決まりは battle_shot_block.cpp）
	bool blast_reaches_point(Vec2 center, Vec2 point) const;
	// 橋の上と下の足場（#49）：下を通れる橋のマスの「下の面」を丸ごと入れ替える（scripts/object_under.gd が作る）。
	//   cells：マス番号、heights：下の面の高さ、nm：動き方の数（2＋追加の動き方）、
	//   walk・cost・speed：マス×動き方の並び（マス k・動き方 mt の値は [k * nm + mt]）。
	//   cells が空なら「無し」で、今までと同じ計算の道を通る。決まりは battle_under.cpp の頭。
	void set_under_grid(const std::vector<int> &cells, const std::vector<int> &heights, int nm,
			const std::vector<uint8_t> &walk, const std::vector<int> &cost, const std::vector<float> &speed);
	// 橋の下の面のあるマスの数（試験・表示用）と、位置 p のマスの下の面の高さ（無ければ -1）
	int under_count() const { return (int)under_cells.size(); }
	int shots_blocked_count() const { return shots_blocked; }   // 物・橋の板に止められた弾の数（#3117・#49。数えるだけ）
	int under_height_at(Vec2 p) const {
		if (under_of.empty() || !(p.x >= 0 && p.y >= 0 && p.x < W && p.y < H)) return -1;
		const int k = under_of[(int)p.y * W + (int)p.x];
		return k >= 0 ? under_h[k] : -1;
	}
	void release_squad(int squad);
	void finish_setup();

	// ---- 進める ----
	void step(const uint8_t *scripted_effects = nullptr, size_t scripted_count = 0,
			const EffectPulseHandler &evaluate = {}, const SkillCastGate &casts = {},
			const TargetPickHandler &picks = {});
	// 戦闘の途中で地形を変える（氾濫・土砂崩れなど）。cells はマスの番号。
	// 道の下ごしらえを作り直し、部隊の道を引き直させる
	// 戦闘の途中で地図そのものを差し替える（マップの切り替え）。positions はユニットごとの新しい位置（id の順）。
	// 地図の効果範囲・時間つきの当たり判定は消える（新しい地図のものを後から足す）
	void switch_map(int w, int h, const std::vector<int> &heights, const std::vector<uint8_t> &walk,
			const std::vector<int> &move_cost, const std::vector<uint32_t> &terrain_effects, const std::vector<Vec2> &positions);
	void set_cells(const std::vector<int> &cells, const std::vector<int> &heights, const std::vector<uint8_t> &walk,
			const std::vector<int> &move_cost, const std::vector<uint32_t> &terrain_effects,
			const std::function<bool(int, const std::function<void(int)> &)> &dispatch = {});
	void order_move(int squad, Vec2 p);
	// 移動命令に、着いたときの向きを足す。向きが 0 や非有限なら向きなしの移動命令と同じ。
	void order_move_facing(int squad, Vec2 p, Vec2 facing);
	void order_follow(int person, int target);
	void stop_follow(int person);
	void order_attack(int squad, int target);
	void queue_person_skill(int caster, int target, int profile = -1);
	void queue_person_skill_at(int caster, Vec2 point, int profile = -1);
	void enable_defeated_skills() { defeated_skills_enabled = true; }
	void queue_defeated_skill(int caster, int target, Vec2 point, int profile);
	bool auto_team[3] = {true, true, false};   // CPU が命令を出す陣営（2 = どちらでもない：建物など）

	// ---- 状態（表示側が読む） ----
	std::vector<Unit> units;
	std::vector<Squad> squads;
	std::vector<Event> events;
	const std::vector<HomingShot> &homing_shots() const { return shots; }
	const std::vector<PiercingShot> &piercing_shots() const { return piercings; }
	const std::vector<InstantBeam> &instant_beams() const { return beams; }
	const std::vector<RicochetShot> &ricochet_shots() const { return ricochets; }
	const std::vector<ChainShot> &chain_shots() const { return chains; }
	const std::vector<ProjectileLaunch> &projectile_launches() const { return launches; }
	int area_burst_count() const { return pending_area_bursts; }
	const std::vector<ArcShot> &arc_shots() const { return arcs; }
	const AreaBurstDef &arc_definition(const ArcShot &shot) const { return types[shot.type].area_burst; }
	int summon_cast_count() const { return pending_summons; }
	const std::vector<AreaImpact> &area_impacts() const { return impacts; }
	const std::vector<GroundField> &ground_fields() const { return fields; }
	bool ground_field_visible(const GroundField &field) const {
		return field.start_tick <= tick && (!field.def.is_orbiting() || (units[field.source].alive && in_map(field.center)));
	}
	// 台本で変更した後の絶対期限。従来の初期ルールは変えない。
	int deadline_override = -1;
	int deadline_ticks() const { return deadline_override < 0 ? rules.time_limit_ticks : deadline_override; }
	void change_deadline(int seconds);
	void resolve_battle(int team);
	bool withdraw_squad(int squad);
	int tick = 0;
	int winner = -1;                      // -1:続行中 0:青の勝ち 1:赤の勝ち 2:時間切れ（両軍が同じ刻みに全滅した相打ちも含む）
	int alive_count(int team) const;
	std::string checksum() const;
	std::vector<uint8_t> capture_checkpoint() const;
	bool restore_checkpoint(const uint8_t *data, size_t size);
	// 地図切替の後の読み戻しで作る新しい計算へ、途中保存に入らない登録した欄を写す（#2817、battle_checkpoint.cpp）。
	void adopt_registered(const Battle &from);
	std::vector<Vec2> find_path(int sx, int sy, int gx, int gy, bool fly);
	// Godot に各マスの歩行区域を渡すための読み取り口。
	const std::vector<int> &regions() const { return region; }

	// 測定用（マイクロ秒の合計）：グリッド・部隊・ユニット・押し合い
	double prof[4] = {0, 0, 0, 0};

	// 能力の計算の型（ステータスとダメージの式、battle_combat.h）。今は rules.vt.enabled（作品の rules.combat = "vt"）で決まる。
	const CombatModel &combat() const;
	// CPU の思考の型（部隊と兵の狙い・動き方、battle_tactics.h）。部隊の動き方の型（mv.style）で決まる。
	const SquadTactics &tactics(const Squad &sq) const;

private:
	friend struct BattleCheckpoint;
	// 能力の計算の型（battle_combat_*.cpp）。新しい型を足したら、ここに1行足す。
	friend struct CombatModel;
	friend struct CombatModelEx;
	friend struct CombatModelVt;
	// CPU の思考の型（battle_tactics_*.cpp）。新しい型を足したら、ここに1行足す。
	friend struct SquadTacticsEx;
	friend struct SquadTacticsClassic;
	int W = 0, H = 0;
	std::vector<uint8_t> borders;
	std::vector<int> step_limit, drop_limit;
	struct TerrainCell {
		int ground = -1, cover = -1;
		int effective() const { return cover >= 0 ? cover : ground; }
	};
	std::vector<TerrainCell> terrain_cells;
	std::vector<int> hts, move_cost;
	std::vector<uint8_t> walk;
	std::vector<uint32_t> terrain_fx;
	std::vector<Zone> zones;
	std::vector<Hazard> hazards;
	std::vector<UnitType> types;
	void keep_registered(const Battle &from, size_t count, size_t effects);   // 途中保存に入らない登録した欄を写す（battle_checkpoint.cpp）
	Rules rules;
	Rng rng;
	float dt = 1.0f / 30.0f;
	bool has_fixed_strikes = false;
	bool has_ally_healers = false;
	bool has_ally_buffers = false;         // 補助の技を持つ型があるか（型から求める。保存しない）
	bool has_projectile_volleys = false;
	std::vector<TargetMark> target_marks;  // 目印（足した順）。保存しない
	std::vector<HomingShot> shots;
	std::vector<PiercingShot> piercings;
	std::vector<InstantBeam> beams;
	std::vector<RicochetShot> ricochets;
	std::vector<ChainShot> chains;
	std::vector<ProjectileLaunch> launches;
	// 弾が進む刻みだけ、移動後の位置で区画を作る。
	std::vector<int> projectile_head, projectile_next, projectile_cells;
	int projectile_grid_tick = -1;
	float projectile_max_radius = 0;
	int pending_area_bursts = 0;
	int pending_summons = 0;
	std::vector<AreaImpact> impacts;
	std::vector<GroundField> fields;
	std::vector<ArcShot> arcs;
	// Fixed parts [0, checked_parts) only reference permanent parts. Not serialized.
	int checked_parts = 0;
	ClassicBook classic_book;             // 原作式の技の部品（登録した部品は途中保存に入れない。Lua の部品は後ろに並ぶ）
	std::vector<ClassicLuaGraph> classic_lua_graphs;   // Lua で作った部品の組（#1496。版34で途中保存に入れる）
	std::vector<ClassicPart> classic_lua_parts;        // classic_book.parts の後ろの Lua の部品の写し（途中保存用）
	ClassicRunner classic;                // 動いている原作式の技の弾
	struct ClassicBridge;                 // 弾の係から見た戦場（battle_core.cpp）
	bool cast_classic(Unit &u, Unit *target, Vec2 point, const UnitType &t);
	void classic_charge_walked(Unit &u, Vec2 before);
	bool update_retreat(Unit &u, const UnitType &t);
	// 全軍の撤退（rules.vt.army_retreat）。陣営ごとの閾値と、撤退中か。途中保存には入れない（閾値は読み戻しで今の値を残す #2825、撤退中かは次の見直しで決め直す。仮）。
	std::array<float, 4> army_retreat_at{1e6f, 1e6f, 1e6f, 1e6f};
	std::array<bool, 4> army_retreating{};
	// 軍の作戦（rules.vt.army_tactics、battle_army_tactics.cpp）。陣営ごとの作戦の番号（0〜3）と、魔法の兵を狙う印（btl_raidback）。
	//   途中保存には入れない（仮。巻き戻しても今の作戦のまま続ける）。
	std::array<int, 4> army_mode{};
	std::array<bool, 4> army_raid{};
	void setup_army_tactics(uint64_t seed);
	void update_army_tactics();
	int army_role(const Unit &u) const;
	// 軍全体の治療役の割り当て（原作 0x44A800、研究 REF_BATTLE_AI_MORALE §Q、#2425 ⑥）。
	//   need：需要の数（並びは CURE_ORDER と同じ。体力は「体力が半分未満の人数 × 2」、状態は「値が負の人数」）。
	//   picks：割り当てた兵と、その種類（HEAL_STAT_* の番号。体力は STAT_HP）。割り当てた順。
	//   割り当てた兵がどう動くか（原作 0x577A20 のモード3の使われ方）は未確認なので、今は動きに使わない（試験と今後のため）。
	struct CurePlan {
		std::array<int, 8> need{};
		std::vector<std::pair<int, int>> picks;
	};
	CurePlan army_cure_plan(int team) const;
	bool army_tactics_drive(const Squad &sq) const;
	void army_order(Squad &sq, int target, std::vector<int> *orders = nullptr);
	void army_mode_concentrate(int team, std::vector<int> *orders = nullptr);
	void army_mode_spread(int team, std::vector<int> *orders = nullptr);
	void army_mode_release(int team);
	static std::vector<Vec2> army_form_offsets(const std::vector<float> &step, int cols);
	int army_form_columns(int n) const;
	void army_march(Squad &sq, Vec2 centre, Vec2 facing, std::vector<int> *orders = nullptr);
	void army_march_stop(Squad &sq);
	bool army_march_step(Unit &u);
	float army_march_left(const Unit &u) const;
	// cavalry_range（#2425、battle_move_style.cpp）。陣営ごとの「距離を保つ動きを止める」印（原作 管理者 +0xAA）と、
	//   最初の自軍の戦力（原作 +0xAC）。army_cav_base は途中保存に入れる（版35の末尾）。army_cav_off は入れない（次の見直しで決め直す。それまでは止める側＝ふつうに戦う）。
	std::array<bool, 4> army_cav_off{true, true, true, true};
	std::array<float, 4> army_cav_base{};
	void update_army_cavalry();
	bool cavalry_applies(const Unit &u, const Squad &sq, const Unit &o) const;
	bool classic_cavalry(Unit &u, Squad &sq, int tgt);
	void cavalry_order(Squad &sq);
	void cavalry_hurt(Unit &o);
	void setup_army_retreat(uint64_t seed);
	void update_army_retreat();
	float army_strength_of(const Unit &u) const;
	Vec2 retreat_goal(const Unit &u) const;
	bool try_classic_charge(Unit &u, Unit &target);
	// 突撃の駆け込みの次の部品を出す（charge_dash）。part は部品の番号、aim はマスの座標。
	void fire_charge_next(Unit &u, int part, int target, Vec2 aim);
	bool classic_charge_dash(Unit &u, Unit &target, const UnitType &charge, const ClassicPart &entry, Vec2 d);
	bool classic_counts_steps(const UnitType &t) const;
	int classic_adjacent_enemy(const Unit &u) const;
	// 行動中に一人でも治療できる可能性のある状態だけを記録する。
	// 単体は負、範囲はゼロも含む。回復後もビットは残し、最終判定は個別に行う。
	std::array<unsigned, 4> cure_possible{};
	bool checking_cures = false;
	void note_cure(const Unit &u, int k) {
		if (!checking_cures || unsigned(u.team) >= cure_possible.size()) return;
		const float v = u.vt_status[k];
		if (v <= 0.0f) cure_possible[u.team] |= (v < 0.0f ? 0x101u : 0x100u) << k;
	}
	bool may_need_cure(const Unit &u, int stat, bool area) const {
		if (!checking_cures || unsigned(u.team) >= cure_possible.size()) return true;
		const unsigned bits = stat == HEAL_STAT_ALL ? (1u << VT_STATUS_COUNT) - 1 : 1u << (stat - HEAL_STAT_STATUS);
		return (cure_possible[u.team] & (bits << (area ? 8 : 0))) != 0;
	}
	// One actor, one action decision. Never kept across movement, attacks or ticks.
	struct AttackScan {
		int range_target = -1, pixel_target = -1, ally_skill = -1;
		float range = 0, pixels = 0;
		bool has_ally = false;
	};
	int classic_first_sword(const UnitType &t) const;
	bool classic_first_check(Unit &u, const Squad &sq, const UnitType &t, bool afraid);
	bool classic_first_fire(Unit &u, const UnitType &t, const SkillCastGate &casts);
	// 原作式の回復（段階3）。入口の部品が func heal の型ならその部品、そうでなければ nullptr。
	bool classic_buff_target(const Unit &ally, int stat) const;
	const ClassicPart *classic_heal_part(const UnitType &t) const;
	bool classic_heals(const UnitType &t) const;   // 自分か、ほかの技（#1797）に原作式の回復がある
	// 回復役の原作の選び方（rules.vt.classic_support_ai、#2425 ⑥）をこの兵に使うか。人が操作する部隊には使わない。
	bool classic_support_applies(const Unit &caster) const;
	// 体力の回復で戻せる残り（原作 Unit +0xD8）。最大体力 × heal_max%（0 は最大体力）から、戻した分を引いた値。
	float classic_heal_room(const Unit &u) const;
	// 1人を選ぶ回復の、原作の候補の並べ方と選び方（0x57F84B〜0x57F901）。選べなければ nullptr。
	Unit *classic_support_pick(const Unit &caster, const ClassicPart &heal);
	// ready が false なら、待ち（技の待ち時間・ゲージ・gun_delay・delay）を見ずに、魔力・届く距離などの条件だけを見る（#1866）。
	bool special_allowed(const Unit &caster, const Unit *target, const UnitType &type, const ClassicPart &entry) const;
	bool classic_choice_usable(const Unit &u, const Unit &o, int profile, float lunge, bool ready = true, bool in_range = false, AttackScan *scan = nullptr) const;
	// 待ちが明ければ o へ使える技が1つでもあるか（#1866）。無ければ立ち止まらずに歩く。
	bool classic_any_usable_later(const Unit &u, const Unit &o, float lunge, int first_reached, AttackScan *scan = nullptr) const;
	int pick_classic_profile(const Unit &u, const Unit &o, float lunge, AttackScan *scan = nullptr) const;   // −1=自分の技 −2=使える技が無い
	int pick_skill_profile(const Unit &u, const Unit &o, float lunge, const SkillCastGate &casts) const;   // 新方式の複数の技（#1112）。同上
	void resolve_classic_heal(Unit &caster, const UnitType &type, const ClassicPart &heal, std::vector<Unit *> &wounded,
			const SkillCastGate &casts);
	void start_classic_light(Unit &unit);
	void advance_classic_shots();
	void advance_classic_slides();
	void advance_classic_knocks();
	bool classic_forward(const UnitType &t) const;
	bool has_classic_slides = false;
	bool has_classic_knocks = false;
	// 原作式の召喚の注文（技を使った刻みの終わりに出す。刻みの外には残らないので保存しない）。
	struct ClassicSummonOrder {
		bool death_line = false;   // 倒れたときの技から出た注文：呼び手が倒れていても出す（#2244）
		int caster = -1, part = -1, count = 1;
		Vec2 anchor;
		int first_pick = 0;   // 連鎖で1発ずつ注文するときの next_order の開始番号
		// 出す時（原作式の技のコマ、classic.frame_count）。召喚の光が飛んで着き、time のコマが経った時（#2243、原作 0x54F667）。
		int64_t due = 0;
		bool chain = false;   // 弾から出た召喚（原作 0x54DF0D）。個人の上限 summon_max に数えない
		// 発動の時に決めた兵種と場所（原作の配置の予約 0x54F07A〜0x54F239）。光はこの場所へ飛ぶ。同じ長さ。
		std::vector<int> picks;
		std::vector<Vec2> spots;
	};
	// 注文の兵種と場所を決める（picks・spots を埋める）。置ける数を返す。
	int plan_classic_summon(ClassicSummonOrder &order, int team);
	bool classic_spot_free(Vec2 at, int team, int type) const;
	Vec2 classic_pick_spot(Vec2 anchor, int team, int type, std::vector<std::pair<Vec2, float>> &taken, bool &found) const;
	std::vector<ClassicSummonOrder> classic_summon_orders;
	int classic_summon_room(int team) const;
	bool order_classic_summon(Unit &u, Unit *target, const UnitType &t, const ClassicPart &part);
	void resolve_classic_summons();
	std::vector<Vec2> summon_positions_at(Vec2 center, int team, const UnitType &child, int count) const;

	// 空間グリッド（1マス = 1区画）
	std::vector<int> head, next;
	// 道探しの下ごしらえ（マスごと8方向の「入って来られるマス」と重さ）
	std::vector<int> in_nb[2], in_cost[2];
	std::vector<int> a_g, a_next, a_seen;
	int a_stamp = 0;
	std::vector<int64_t> heap;
	// 効果と地形の定義を登録順に保ち、その位置を番号として使う。
	std::vector<EffectDef> effect_defs;
	std::vector<TerrainKind> terrain_kinds;
	std::vector<int> cell_kind;            // マスごとの地形の種類の番号（-1 = 効果なし）
	// この兵種が持つ対象効果への耐性を返す。未設定はゼロ。
	float resist_of(const Unit &u, const EffectDef &d) const;
	void add_stacks(Unit &u, int def, int stacks, bool ground, bool permanent = false);
	// 踏みとどまる状態があれば1重使い、体力1で残して EV_ENDURE を出す（合図 HA）。使ったら true
	bool try_endure(Unit &o);
	// notify_cast の型なら EV_CAST を出す（合図 HA）
	void note_cast(const Unit &u, int target, int cast_type);
	void update_effects(const uint8_t *scripted_effects, size_t scripted_count, const EffectPulseHandler &evaluate);
	std::vector<int> region;   // マスごとの歩行区域。歩けないマスは -1。
	std::vector<int> gate_team;  // 味方だけ通れる門のマス：通れる陣営（-1 = 門ではない）。区域を分ける壁として数え、敵は入れない
	bool gate_blocks(const Unit &u, int c) const { return !u.fly && c >= 0 && c < (int)gate_team.size() && gate_team[c] >= 0 && gate_team[c] != u.team; }
	bool is_gate(int c) const { return c >= 0 && c < (int)gate_team.size() && gate_team[c] >= 0; }
	// 物が弾を止める・守る（#3117・#3118）。どちらも空なら地図にその物が無い（今までと同じ計算の道を通る）。
	std::vector<uint8_t> shot_block;   // マスごと：弾を止める物の高さ（地面から上。0 = 止めない）
	std::vector<uint8_t> shot_cover;   // マスごと：遮蔽の割合 %（0〜100）
	// 弾の通る線の高さ＝撃つ人・狙う相手の立つマスの高さ＋これ（高さの単位。1 = 画面で 2px）。
	//   物の側は GDScript（object_shots.gd）が高さを 3 以上にして送るので、同じ高さの平地どうしなら必ず止まる。
	static constexpr int SHOT_EYE = 2;
	// 山なりの弾（arc_height のある範囲の技）は、地面からの高さがこれ以上の物（塔・大きな建物）にだけ止められる。
	static constexpr int ARC_SHOT_CLEARANCE = 20;
	// 下を通れる橋（#49）の板の厚み（高さの単位）。橋の下が関わる線は、橋の上の面からこれだけ下までを板として止まる。
	static constexpr int SHOT_DECK_THICK = 4;
	double shot_block_distance(Vec2 start, Vec2 direction, double length, double from_height, double to_height,
			int min_height, int end_cell, bool deck = false, int *stop_cell = nullptr) const;
	double shot_block_units(const Unit &from, const Unit &to, int *stop_cell = nullptr) const;
	bool shot_line_stops(const Unit &from, const Unit &to, int *stop_cell = nullptr) const;
	// 止められた弾が当たる物（#3117 の続き）。マスごと：そのマスで弾を止める体力のある物のユニットの番号（−1＝いない）。
	//   GDScript（object_shots.gd）が耐久物の番号を付けた後に送る。空なら無し（止められた弾は何にも当たらない）。
	std::vector<int> shot_owner;
	int shot_struck(const Unit &source, int cell, int profile) const;   // cell で止められた source の弾が当たる物（いなければ −1）
	void hit_stopping_object(Unit &source, int cell, int profile, bool impact_only);
	// 爆風（範囲の当たり）は壁を越えない（#3117 の続き、決まりは battle_shot_block.cpp の頭）。
	int blast_layer(Vec2 center, int hint) const;                          // 爆発の面（0 ふつう・1 橋の上・2 橋の下）
	bool blast_reaches(Vec2 center, int layer, const Unit &o) const;       // 中心から o に爆風が届くか
	void blast_filter(Vec2 center, int layer, std::vector<int> &victims) const;   // 届かない相手を外す（番号の順は保つ）
	bool classic_blast(const ClassicShot &shot, const ClassicPart &part) const;   // 原作式の弾の当たりが爆風の決まりを使うか
	// 瓦礫の体力（#3117 の続き）：壊れた後も弾を止める瓦礫（定義の broken の rubble_hp）は、止められた弾で削れ、
	//   体力が 0 になると弾を止めなくなる。ユニットの番号 → 残りの体力（空・−1＝瓦礫でない、0＝削れきった）と守り。
	//   GDScript（structures.gd）が壊れたときに set_rubble で入れる。止める物も下を通れる橋も無い戦闘では空のまま。
	std::vector<float> rubble_hp, rubble_armor;
	int rubble_struck(const Unit &source, int cell, int profile) const;    // cell で止められた弾が削る瓦礫（いなければ −1）
	template <class F> float rubble_guarded(Unit &o, F damage);           // 瓦礫の守りでダメージの式を使う
	void wear_rubble(int id, float damage);                                // 削る（0 になったら止めるマスを消す）
	void wear_stopping_rubble(Unit &source, int cell, int profile, bool impact_only);   // 止めた瓦礫をふつうの式で削る
	void blast_wears_rubble(Unit &source, int profile, Vec2 center, float radius, int layer, int forced);
	// 止められた弾が爆発する所：止まった所から少しだけ手前（撃った側）。物のマスの外・手前の側に置く。
	static constexpr double SHOT_STOP_BACK = 0.05;
	double shot_eye_at(Vec2 origin, const Unit &source) const;
	// 物・橋の板が弾を止める地図か（どちらも無ければ、線を見る処理はすべて飛ばす）
	bool shot_lines_matter() const { return !shot_block.empty() || has_under(); }
	// 狙いを決めるときに見る線（CPU の Ex の狙い、#3117）。まっすぐ飛ぶ弾は物・橋の板すべて、山なりの弾は高い物だけ。
	static constexpr int AIM_LINE_STRAIGHT = 1, AIM_LINE_ARC = 2;
	int profile_aim_line(const UnitType &t) const;   // 1つの技の型が見る線（見ないなら 0）
	int aim_lines(const UnitType &t) const;          // 兵の技（自分の技＋ほかの技・原作式の技も）が見る線を合わせたもの
	bool aim_line_clear(const Unit &u, int lines, const Unit &o) const;
	// 狙いの線の様子：AIM_CLEAR 止まらない・AIM_RUBBLE 削れる瓦礫（体力の残る瓦礫）だけに止められる・AIM_BLOCKED ほかに止められる。
	//   wear が偽なら瓦礫を見ない（AIM_RUBBLE を返さない）。
	static constexpr int AIM_CLEAR = 0, AIM_RUBBLE = 1, AIM_BLOCKED = 2;
	int aim_line_state(const Unit &u, int lines, const Unit &o, bool wear) const;
	bool wearable_rubble_at(const Unit &u, int cell, bool deck) const;   // cell で止まった u の弾が瓦礫を削れるか
	double line_past_rubble(const Unit &u, Vec2 start, Vec2 direction, double length, double from_height, double to_height,
			int min_height, int end_cell, bool deck, double stop, int cell) const;   // 削れる瓦礫の先から続きを見る
	int nearest_clear_enemy(const Unit &u, float r, int lines) const;
	// 瓦礫そのものを狙う（CPU の Ex の弓、battle_shot_block.cpp の頭）。rubble_bow：ほかの技を持たないふつうの弓・鉄砲か。
	//   rubble_in_the_way：敵 o への線をふさぐ、届く所の削れる瓦礫（その物のユニットの番号、無ければ −1）。
	//   rubble_target：Ex の狙いの続き（届かない瓦礫越しの敵・敵がいないときに、瓦礫そのものを狙うか）。
	//   rubble_aim_cell：u から瓦礫 id へ撃ったとき、最初に止まるのがその瓦礫で届くなら止まるマス（無ければ −1）。
	//   shoot_rubble：瓦礫を狙う兵の1刻み（撃てれば撃ち、部隊と一緒に進む）。
	bool rubble_bow(const UnitType &t) const;
	bool rubble_in_reach(const Unit &u, const UnitType &t, int cell, double stop) const;
	int rubble_in_the_way(const Unit &u, const Unit &o, const UnitType &t) const;
	int rubble_target(const Unit &u, const Squad &sq, const UnitType &t, int tgt) const;
	int rubble_aim_cell(const Unit &u, const UnitType &t, int id) const;
	bool keeps_rubble_target(const Unit &u, const Squad &sq, const UnitType &t, int id) const;
	void shoot_rubble(Unit &u, Squad &sq, const UnitType &t, int id, const SkillCastGate &casts);
	// 撃った時の面が layer の弾が、相手 o に当たらないか（橋の下から撃った弾は橋の上の兵に、橋の上からは橋の下の兵に当たらない）
	static bool deck_between(int layer, const Unit &o) { return (layer | o.lv) == 3; }
	// 原作式の弾（classic_core.cpp）も物・橋の板に止められる（battle_shot_block.cpp。止める物の無い地図では呼ばない）。
	int classic_shot_line(const ClassicShot &shot, const ClassicPart &part) const;   // AIM_LINE_STRAIGHT・AIM_LINE_ARC・0（見ない）
	void classic_shot_launch(ClassicShot &shot) const;   // 出た弾の線の高さと面（shot.eye・shot.layer）を決める
	bool classic_shot_stopped(ClassicShot &shot, const ClassicPart &part, Vec2 from_px, int &struck);   // このコマの動きで止められたか
	static constexpr int AIM_LINE_TRIES = 5;   // 線の通る敵を探すとき、近い順に線を見る人数（一番近い敵を含む）
	int nearest_enemies(const Unit &u, float r, int *out, int n) const;
	int shots_blocked = 0;   // 物・橋の板に止められた弾の数（数えるだけ。計算・照合値・途中保存には使わない）
	float shot_cover_factor(const Unit &attacker, const Unit &target) const;
	// 橋の上と下の足場（#49、battle_under.cpp）。under_of が空なら地図に無い（今までと同じ計算の道を通る）。
	//   途中保存に入れるのは元の値（under_cells〜under_speed・under_fall_pending）だけ。ほかは build_under で作り直す。
	std::vector<int> under_cells;          // 下の面の番号 k → マス番号（昇順）
	std::vector<int> under_h;              // k → 下の面の高さ
	int under_nm = 0;                      // 動き方の数（下の walk・cost・speed の並びの幅）
	std::vector<uint8_t> under_walk;       // [k * under_nm + mt] → 下の面に入れるか
	std::vector<int> under_cost;           // 同じ並び → 進む重さ（10 が普通）
	std::vector<float> under_speed;        // 同じ並び → 速さの倍率
	bool under_fall_pending = false;       // 下の面が変わった（橋が壊れた）。次の刻みの頭で橋の上の兵を落とす
	std::vector<int> under_of;             // マス → 下の面の番号（-1 = 無し）。空 = 地図に無い
	std::vector<uint8_t> under_near;       // マス → 下の面から出て来られる（道探しで出口を調べる印）
	struct UnderEdges {
		std::vector<int> in_nb, in_cost;           // 下の面 k に8方向から入って来られる面（[k*8+向き]、-1 = 無し）と重さ
		std::vector<std::array<int, 3>> exits;     // 下の面から外のマスへの出口 {行き先のマス, 出る面, 重さ}（行き先の順）
		// 区域（歩いて行けるまとまり）：下の面 k の区域と、ふつうの区域の番号 → 下の面でつながった後の番号
		std::vector<int> region_under, region_canon;
	};
	std::vector<UnderEdges> under_edges;   // 動き方ごと（飛ぶ 1 は空）
	bool under_merges = false;             // 下の面でつながった別々の区域がある（same_region を下の面の番号で比べる）
	bool has_under() const { return !under_of.empty(); }
	int node_cell(int n) const { return n < W * H ? n : under_cells[n - W * H]; }
	bool under_walk_at(int k, int mt) const { return under_walk[(size_t)k * under_nm + (mt < under_nm ? mt : 0)] != 0; }
	int under_cost_at(int k, int mt) const { return under_cost[(size_t)k * under_nm + (mt < under_nm ? mt : 0)]; }
	void build_under();
	bool node_step(int from, int to, int mt) const;
	int node_edge_cost(int from, int to, int mt, bool diag) const;
	int step_layer(const Unit &u, int c, int nc) const;
	int rise_to(const Unit &u, int c, int nc) const;
	// c から nc へ1歩進めるなら、進んだ後の lv（0〜2）を返す。進めなければ -1。下を通れる橋が無ければ step_ok と同じ。
	int try_step(const Unit &u, int c, int nc) const {
		// 下を通れる橋が無い・飛ぶ・どちらのマスも下を通れるマスでない：今までと同じ（lv は 0）
		if (!has_under() || u.fly || (under_of[c] < 0 && under_of[nc] < 0)) return step_ok_plain(u, c, nc) ? 0 : -1;
		return step_layer(u, c, nc);
	}
	void settle_layer(Unit &u, int g, int prev_h);
	void resolve_under_falls();
	void build_under_regions(int mt, UnderEdges &E);
	int face_region(int mt, const Unit &u) const;
	bool follow_leader_face(Unit &u, const Squad &sq);
	bool same_region_faces(const Unit &a, const Unit &b) const;
	// Ex の兵の隊形の位置への歩き（下を通れる橋が無ければ move_in_formation と同じ。橋の上と下 #49 は follow_leader_face）。
	//   橋の無い地図で余計な手間がかからないよう、どちらも呼び出しで終わる形にしてある。
	void move_in_formation_ex(Unit &u, Squad &sq) {
		if (!has_under()) return move_in_formation(u, sq, 1.0f);
		return move_in_formation_layered(u, sq);
	}
	void move_in_formation_layered(Unit &u, Squad &sq);
	[[gnu::noinline]] void move_to_leader_face(Unit &u, Squad &sq);   // まれにしか通らないので、呼ぶ側に混ぜない
	// ユニットの立つ面の高さ（橋の下なら下の面、ほかは hts）
	int floor_h(const Unit &u, int c) const { return u.lv == 2 && has_under() && under_of[c] >= 0 ? under_h[under_of[c]] : hts[c]; }
	// 近接の攻撃・押し合いができない組か（片方が橋の上、もう片方が橋の下）
	static bool split_layers(const Unit &a, const Unit &b) { return (a.lv | b.lv) == 3; }
	bool step_ok_plain(const Unit &u, int c, int nc) const { return nc == c || (ok(c, nc, u.mt) && !gate_blocks(u, nc)); }
	bool step_ok(const Unit &u, int c, int nc) const { return try_step(u, c, nc) >= 0; }
	void build_regions();
	bool same_region(const Unit &a, const Unit &b) const;
	bool melee_walker(const Unit &u) const;

	int cidx(Vec2 p) const;
	bool in_map(Vec2 p) const { return p.x >= 0 && p.y >= 0 && p.x < W && p.y < H; }
	bool ok(int a, int b, int mt) const;
	bool can_step(int ax, int ay, int bx, int by, int mt) const;
	void build_edges(int mt);
	// 地図・ルール・通行条件の一括変更後は各層の初回だけ全更新。隣接表と同じく保存対象外。
	std::vector<uint8_t> edges_current;
	bool rebuild_edges(int mt, const std::vector<int> *cells);
	std::vector<MoveLayer> extra;          // 追加した動き方（番号 2 が extra[0]）
	const MoveLayer *layer(int mt) const { return mt >= 2 && mt - 2 < (int)extra.size() ? &extra[mt - 2] : nullptr; }
	bool walkable(int c, int mt) const;
	int region_in(int mt, int c) const;
	void build_regions_mt(int mt);
	void refresh_region_edges(int mt, const std::vector<int> &cells, bool changed, const std::vector<int> *dirty = nullptr);
	bool patch_regions(int mt, const std::vector<int> &cells);
	// start_under：出発が橋の下の面か。goal_under：行き先の面（-1 = どちらでも、0 = ふつうの面、1 = 橋の下）。
	//   どちらも下を通れる橋のある地図でだけ見る（#49）。
	std::vector<Vec2> find_path_mt(int sx, int sy, int gx, int gy, int mt, int team = -1, bool start_under = false, int goal_under = -1);
	uint32_t effects_at(Vec2 p, bool fly) const;
	std::vector<Vec2> formation(int n, int kind = 0) const;
	Vec2 slot_world(const Squad &sq, Vec2 leader_pos, Vec2 slot) const;
	void build_grid();
	int nearest_enemy(const Unit &u, float r) const;
	void update_squad(Squad &sq);
	bool update_follow(Squad &sq, const Unit &leader);
	void promote(Squad &sq);
	void make_path(Squad &sq, const Unit &leader);
	bool ordered_target(const Unit &u, const Unit &o) const;
	Vec2 leader_goal(Squad &sq, const Unit &leader);
	// 次の刻みの発技予約。対象の番号がないときは地図上の点を狙う。
	struct ScriptedCast { int caster, target; Vec2 point; int profile; };
	bool defeated_skills_enabled = false;
	void update_defeated_skill(Unit &source, const SkillCastGate &casts);
	std::vector<ScriptedCast> scripted_casts;
	const ScriptedCast *scripted_cast(int caster) const;
	bool can_aim_at(const Unit &source, Vec2 point, int profile = -1) const;
	bool beam_reaches(const Unit &source, const UnitType &type, Vec2 point, float radius) const;
	void start_attack(Unit &u, Unit *target, Vec2 point, float lunge, int profile = -1);
	void update_unit(Unit &u, const SkillCastGate &casts, std::vector<int> *locked_support = nullptr);
	void resolve_fixed_strike(Unit &u);
	void advance_lunge(Unit &u, const FixedStrike &def);
	bool lunge_path_open(const Unit &u, Vec2 goal) const;
	bool can_attack(const Unit &u, const Unit &o, float reach_bonus = 0, bool current_height = false, int profile = -1, AttackScan *scan = nullptr) const;
	float vt_damage(const Unit &u, const Unit &o, const UnitType &t, float atk_factor);
	float vt_strength(const Unit &u, const UnitType &t) const;
	float vt_strength_of(const Unit &u, const VtStats &sv, bool classic = false) const;
	float vt_damage_of(const Unit &u, const Unit &o, const VtStats &sv, float skill_reach, float atk_factor, bool classic = false);
	// 行動の速さ（§2）：技を使えるか・使った後の待ち（旧方式は cooldown、新方式はゲージ2）。
	float vt_action_speed(const UnitType &t) const;
	// 能力の今の値（#2037）：今の能力の型（CombatModel::stat）に聞く。t は能力を借りる兵種（ふつうは units の型）。
	float unit_stat(const Unit &u, const UnitType &t, int stat) const;
	// 戦闘中の足し分を変える（原作 0x551490 の上限・下限で止める）。変わった量を返す。
	float add_stat_bonus(Unit &u, int stat, float amount);
	// 回復の部品の量を1つの名前（HEAL_STAT_*、並びでないもの）に足す（原作 0x551490）。戻した体力を返す。
	float classic_heal_one(Unit &o, int stat, float amount, bool show_stat_icon = true);
	// 回復の部品の量を部品の stat どおりに足す（並びなら全部か1つ）。戻した体力を返す。
	float classic_heal_apply(Unit &o, int stat, float amount, bool show_stat_icon = true);
	// 境目に届いたか。speed×(100÷tick_rate) の足し算の丸めで 4000 にわずかに届かないことがあるので、0.01 の余裕を見る。
	bool vt_border_reached(float gauge) const { return gauge + 0.01f >= rules.vt.action_border; }
	// 原作の 1 秒のコマの数（#2129、rules.vt.frames_per_sec）。1 刻みに進む原作のコマの数と、刻み t の終わりまでのコマの数。
	float classic_frames_per_tick() const { return rules.vt.frames_per_sec / (float)std::max(1, rules.tick_rate); }
	int64_t classic_frame_goal(int64_t t) const { return (int64_t)((double)t * rules.vt.frames_per_sec / (double)std::max(1, rules.tick_rate) + 1e-6); }
	// 新方式は魔力も見る（足りなければ技を始めず待つ。§4）。profile = 使う技の型（-1 = 本人の型）。
	bool skill_ready(const Unit &u, int profile = -1) const {
		return rules.vt.enabled ? vt_border_reached(u.vt_skill_gauge) && vt_mp_enough(u, profile) : u.cooldown <= 0.0f;
	}
	bool vt_mp_enough(const Unit &u, int profile) const {
		const float cost = types[profile < 0 ? u.type : profile].vt.skill_mp;
		// 沈黙の間は mp が 0 でない技を撃てない（§5、段階④。原作は負の mp も止める）。負の mp は MP を得る技なので足りる（#2092）。
		if (cost == 0.0f) return true;
		return !vt_has_status(u, VT_ST_SILENCE) && !effect_ailment(u, AIL_SILENCE) && (cost < 0.0f || u.vt_mp + 0.001f >= cost);
	}
	// 技を始めたときに魔力を減らす（新方式だけ。連射は撃ち始めの1回だけ）。
	//   技の mp が負なら MP が増える。原作（MP −= mp）と同じく最大で止めない（#2092）。
	void vt_spend_mp(Unit &u, const UnitType &t) {
		if (rules.vt.enabled && t.vt.skill_mp != 0.0f) u.vt_mp = std::max(0.0f, u.vt_mp - t.vt.skill_mp);
	}
	// MP を最大まで足す。もう最大を超えている MP（負の mp の技で貯めた分）は減らさない（#2092）。
	static float vt_mp_add_capped(float now, float amount, float max_mp) {
		return std::max(now, std::min(std::max(0.0f, max_mp), now + amount));
	}
	// 行動の回の自然回復（§3.2・§4）。毒・沈黙の判定の入口（状態異常は段階④で入れる。今は常に偽）。
	void vt_regen(Unit &u);
	void vt_recover_status_on_action(Unit &u);
	bool vt_regen_hp_blocked(const Unit &u) const { return vt_has_status(u, VT_ST_POISON); }
	bool vt_regen_mp_blocked(const Unit &u) const { return vt_has_status(u, VT_ST_SILENCE) || effect_ailment(u, AIL_SILENCE); }
	// 状態異常（§5、段階④）。値が負の間は掛かっている。旧方式は常に偽。
	bool vt_has_status(const Unit &u, int kind) const {
		return rules.vt.enabled && kind >= 0 && kind < VT_STATUS_COUNT && u.vt_status[kind] < 0.0f;
	}
	// 麻痺・石化の間は行動しない（ゲージも止める）。
	bool vt_stunned(const Unit &u) const { return vt_has_status(u, VT_ST_PARALYSIS) || vt_has_status(u, VT_ST_STONE) || effect_ailment(u, AIL_STUN); }
	// 混乱：近くの味方を狙う（原作式の技の兵は弾ごとの入れかえで扱うので、ここでは見ない）。
	bool vt_confused(const Unit &u) const { return vt_has_status(u, VT_ST_CONFUSION) || effect_ailment(u, AIL_CONFUSE); }
	// 混乱した兵の同士討ち（battle_unit.cpp）。
	int nearest_ally(const Unit &u, float radius) const;
	void confused_move_and_strike(Unit &u, Unit &ally, const UnitType &t);
	// 命中したときに技の add を掛ける（攻め側 u、受け側 o、技の型 t）。
	void vt_apply_status(Unit &u, Unit &o, const UnitType &t);
	// 原作式の技の当たりで状態を掛ける（#1894、原作 0x55119B〜0x55147A と 0x578B70）。dmg は当たりのダメージ。
	void classic_apply_status(Unit &u, Unit &o, const ClassicPart &p, float dmg);
	// 刻みごとに状態の値を戻し、負の間は対応する効果を掛け続ける。
	void vt_update_status();
	void vt_hold_effect(Unit &u, int def);
	int vt_roll(int n) { return std::min(n - 1, (int)(rng.randf() * (float)n)); }
	void spend_skill(Unit &u, float cooldown) {
		if (rules.vt.enabled) u.vt_skill_gauge = 0.0f;
		else u.cooldown = cooldown;
	}
	bool vt_walking(const Unit &u) const;
	void attack(Unit &u, Unit &o, bool impact_only = false, float atk_factor = 1.0f, int extra_flags = 0,
			int effect_override = GROUND_FIELD_SOURCE_EFFECT, int profile = -1);
	void advance_homing_shots();
	void emit_homing_chain(int source_id, int type_index, int target_id, Vec2 center,
			int profile, int channel, int age, float power, int &child_count,
			std::vector<HomingShot> &children, std::vector<int> &victims, int cast_profile);
	void emit_mixed_homing(const HomingShot &shot, Vec2 center, int channel, int age,
			int &child_count, std::vector<HomingShot> &children, std::vector<int> &victims);
	float prepare_projectile_grid();
	static constexpr int SPLASH_SEARCH = -2;   // area_victims：当てるのではなく次の相手を探す
	bool splash_hits(const Unit &source, const Unit &target, int profile) const;
	// layer：爆発の面の手がかり（blast_layer。−1＝撃った人の面）。当てる相手を集めるときだけ、壁の向こうを外す（blast_reaches）。
	void area_victims(Unit &source, Vec2 center, float radius, int excluded, std::vector<int> &victims, int profile = SPLASH_SEARCH,
			int layer = -1);
	void advance_piercing_shots();
	InstantBeam make_instant_beam(const Unit &source, const UnitType &type, Vec2 heading) const;
	void launch_instant_beam(const Unit &source, const UnitType &type, int profile);
	void resolve_instant_beams();
	double straight_projectile_limit(Vec2 origin, Vec2 direction, double distance) const;
	void straight_projectile_contacts(const Unit &source, Vec2 origin, Vec2 direction, double start,
			double end, double half_width, float max_radius, const PiercingShot *shot,
			std::vector<std::pair<double, int>> &contacts, bool sorted = true, int profile = -1, int layer = 0) const;
	void resolve_piercing_rehits(PiercingShot &shot, Unit &source, const PiercingDef &def, double end,
			float max_radius, std::vector<std::pair<double, int>> &contacts);
	double ricochet_obstacle(const RicochetShot &shot, double limit, bool *by_object = nullptr, int *stop_cell = nullptr) const;
	int first_ricochet_target(const RicochetShot &shot, double travel, double obstacle, float max_radius) const;
	void advance_ricochet_shots();
	int next_chain_target(const ChainShot &shot, Vec2 center, float range);
	void advance_chain_shots();
	void launch_projectile(const Unit &source, int target, const UnitType &type, int profile, double angle = 0);
	float shot_reach(const Unit &from, int target, float distance, int *stop_cell = nullptr);
	double arc_shot_stop(const ArcShot &shot, int *stop_cell) const;
	void advance_projectile_volley(Unit &source, const UnitType &type);
	void finish_projectile_volley(Unit &source, const UnitType &type);
	void advance_area_bursts();
	void advance_arc_shots();
	// layer：爆発の面の手がかり（blast_layer。−1＝撃った人の面）。worn：必ず削る瓦礫（山なりの弾を止めた瓦礫。−1＝無し）。
	void resolve_area_impact(Unit &source, int profile, Vec2 center, float radius, int struck = -1, int layer = -1, int worn = -1);
	void advance_ground_fields();
	void resolve_ally_heals(const SkillCastGate &casts, const std::vector<int> &locked_support = {});
	// #1792：target の欄を書いた回復の技。選んだ人のうち傷のある人を回復する。回復できたら真。
	bool resolve_target_heal(Unit &caster, int profile, const UnitType &type, const ScriptedCast *order,
			const SkillCastGate &casts);
	void resolve_ally_buffs(const SkillCastGate &casts, const TargetPickHandler *picks, const std::vector<int> &locked_support = {});
	// この技の状態をまだかけられる（かかっていない・重ねの上限未満・耐性で防がれない）か。
	bool buff_missing(const Unit &u, const AllyBuffDef &buff) const;
	bool target_role_ok(const Unit &u, int roles) const;
	void resolve_summon_waves();
	std::vector<Vec2> summon_positions(const Unit &source, const UnitType &child, int count) const;
	// center のまわりの置き場所を spots に足す（spots の半径も見て重ならないようにする）。足した数を返す
	int summon_spots(Vec2 center, int team, const UnitType &child, int count, std::vector<std::pair<Vec2, float>> &spots) const;
	// 召喚 SA：狙われない状態がかかっているか（状態の定義に untargetable が無ければすぐ偽）
	bool untargetable(const Unit &u) const;
	bool has_untargetable_defs = false;   // 状態の定義から求める（保存しない）
	bool has_ailment_defs = false;        // stun・silence・confuse を持つ効果の定義があるか（保存しない）
	enum AilmentFlag { AIL_STUN = 0, AIL_SILENCE = 1, AIL_CONFUSE = 2 };
	// その効果の働きがユニットにかかっているか（定義が無ければすぐ偽。battle_effects.cpp）
	bool effect_ailment(const Unit &u, int which) const;
	// つなぐ（召喚 SA）：つないだ先から遠ければ戻る。戻っていれば true
	bool update_leash(Squad &sq, const Unit &leader);
	// つないだ部隊が新しく狙ってよい相手か
	bool leash_allows(const Unit &u, const Unit &o) const;
	bool cpu_drives(const Squad &sq) const { return auto_team[sq.team] || sq.cpu_always; }
	// ---- 動き方の型（#1813、battle_core.cpp の終わり） ----
	// nearest_enemy と同じ決まりで、o を狙ってよいか（needs_live：倒れた相手を除く）。
	bool enemy_candidate(const Unit &u, const Unit &o, bool needs_live) const;
	bool needs_live_target(const Unit &u) const;
	int nearest_enemy_field(const Unit &u) const;           // 戦場全体でいちばん近い敵（距離の上限なし）
	// 兵の動き（攻撃しなかった刻み）を型ごとに分ける1か所。ex は今の決まり（近接は敵へ寄り、ほかは隊形へ）。
	void move_by_style(Unit &u, Squad &sq, int tgt);
	void move_classic(Unit &u, Squad &sq, int tgt);
	void classic_decide(Unit &u, Squad &sq, int tgt);       // 敵を探した刻みに、追う・下がるを決め直す
	bool classic_latched(const Unit &u, const Unit &o) const;   // 届いていて隣にいる → 行動まで歩かない
	float classic_attack_range_px(const UnitType &t) const;
	float formation_left_px(const Unit &u, const Squad &sq) const;
	bool update_squad_classic(Squad &sq, const Unit &leader);   // CPU の命令を出したら true
	void classic_issue(Squad &sq, const Unit &leader, bool force, std::vector<int> *orders = nullptr);
	bool classic_cohesive(const Squad &sq) const;
	// 原作のコマ → 刻み。1 秒のコマの数は rules.vt.frames_per_sec（#2129。迫真戦記は 25、既定 100）。
	//   以前は 1 秒＝100 コマで固定していたため、25 コマの作品では部隊の見直し・まとまりの確認が原作の 4 倍の速さだった（2026-12-18）。
	int classic_ticks(float frames) const {
		return std::max(1, (int)(frames * (float)rules.tick_rate / std::max(1.0f, rules.vt.frames_per_sec)));
	}
	void move_in_formation(Unit &u, Squad &sq, float mult);
	void move_to(Unit &u, Vec2 goal, float mult);
	void separate();
	void push_pair(Unit &a, Unit &b);
	float press_radius_of(const Unit &u) const;
	void try_move(Unit &u, Vec2 p);
	void apply_hazards();
	bool hazard_hits(const Hazard &hz, const Unit &u, Vec2 *flow_dir = nullptr) const;
	float swept_walk_scale(const Unit &u) const;   // 当たり判定の中で自分の歩きに掛ける倍率（#818。1 = そのまま）
	void kill(Unit &o);
	void check_end();
	void clear_pending_actions();
	void deactivate_unit(Unit &unit);
	int add_unit(Squad &sq, int type, Vec2 p, int summon_source = -1, bool fixed = false);
	// 兵ごとに独立した探索。地図は共有し、作業領域は同時に使わない。
	struct PathWork {
		std::vector<int> &g, &next, &seen;
		int &stamp;
		std::vector<int64_t> &queue;
	};
	std::vector<Vec2> search_path(int sx, int sy, int gx, int gy, int mt, int team, bool start_under, int goal_under, PathWork work) const;
	void resolve_marches(const std::vector<int> &orders);
	int octile(int a, int b) const;
	int nearest_open(int c, int mt) const;
	int nearest_land(int c, int mt) const;
	Vec2 landing(Vec2 p, int mt) const;
};

} // namespace vx
