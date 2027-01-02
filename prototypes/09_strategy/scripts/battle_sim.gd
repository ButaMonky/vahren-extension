# 戦闘の計算の窓口（試作06）。重い計算は C++ の BattleNative（native/ フォルダ）が行い、
# ここはデータを渡す・命令を伝える・結果を配列で受け取るだけ。
#
# 表示側は、ユニットや部隊の状態を「番号で引く配列」で読む（1体ずつのオブジェクトは作らない）
#   pos[i]・facing[i]・hp[i]・alive[i]・eff[i]（効果のビット）…毎刻み更新
#   team[i]・utype[i]（兵種の番号）・squad_of[i]・radius[i]・fly[i]・max_hp[i] …変わらない
#   squad_alive[s]・squad_leader[s]・squad_order[s]（0:なし 1:移動 2:攻撃）・squad_goal[s]・squad_team[s]・squad_members[s]
# 同じ地図・同じ配置・同じ命令・同じ乱数の種なら、同じ結果になる（命令は order_log に記録）
extends RefCounted

const DropShakeLooks := preload("res://scripts/classic_shot_looks.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const UnitStats := preload("res://scripts/unit_stats.gd")
const ClassicStatus := preload("res://scripts/classic_status.gd")
const ClassicShare := preload("res://scripts/classic_share.gd")
const ClassicLooks := preload("res://scripts/classic_shot_looks.gd")
const BattleTalk := preload("res://scripts/battle_talk.gd")
const BattleTime := preload("res://scripts/battle_time.gd")
const BattleObjectives := preload("res://scripts/battle_objectives.gd")
const GimmickRunner := preload("res://scripts/gimmick_runner.gd")
const BattleCutscene := preload("res://scripts/battle_cutscene.gd")
const EventRunner := preload("res://scripts/event_runner.gd")
const Deploy := preload("res://scripts/deploy.gd")
const Structures := preload("res://scripts/structures.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const Scenery := preload("res://scripts/scenery.gd")
const SiegeAI := preload("res://scripts/siege_ai.gd")
const MotionRig := preload("res://scripts/motion_rig.gd")
const CombatSkill := preload("res://scripts/combat_skill.gd")
const SkillHitLua := preload("res://scripts/skill_hit_lua.gd")
const TargetPickLua := preload("res://scripts/target_pick_lua.gd")
const EffectPeriodLua := preload("res://scripts/effect_period_lua.gd")
const SkillCastLua := preload("res://scripts/skill_cast_lua.gd")
const Growth := preload("res://scripts/growth.gd")
const BattleGrowth := preload("res://scripts/battle_growth.gd")
const ObjectShots := preload("res://scripts/object_shots.gd")   # 物が弾を止める・守る（#3117・#3118）
const ObjectUnder := preload("res://scripts/object_under.gd")   # 橋の上と下の足場（#49）
const HIT_IMPACT_ONLY := 4
const HIT_SECONDARY := 8
const HIT_IMPACT_FIELD := 16
const HIT_RANGE_END_FIELD := 32
const HIT_FLIGHT_FIELD := 64
const HIT_HOMING_CHILD := 128
const HOMING_CHILD_SLOT_SHIFT := 8
# Lua の unit_damage（#1468 段階D）を経験値に数えるとき、命中の行の印の欄に入れる値（GDScript だけで使う）。
#   C++ の印（0〜7 の位）・子弾の枠（8〜12 の位）・連鎖の枠（13 の位から）と重ならない 2^23（float でちょうど表せる）。
const HIT_SCRIPT := 1 << 23
const Equipment := preload("res://scripts/strategy/scenario_equipment.gd")
const CheckpointTrigger := preload("res://scripts/gimmick_trigger.gd")
const TerrainAssets := preload("res://scripts/terrain_map_assets.gd")
const CheckpointTerrainWorld := preload("res://scripts/terrain_world.gd")
const BattleRewind := preload("res://scripts/battle_rewind.gd")
const BattleTimers := preload("res://scripts/battle_timers.gd")
const BattleSummons := preload("res://scripts/battle_summons.gd")
const BattleUnitSkills := preload("res://scripts/battle_unit_skills.gd")
const TestDeathGrants := preload("res://scripts/test_death_grants.gd")
const ClassicLearn := preload("res://scripts/classic_learn.gd")
const BattleHooks := preload("res://scripts/battle_hooks.gd")
const BattleAiScript := preload("res://scripts/battle_ai_script.gd")
const PersonQuery := preload("res://scripts/person_query.gd")
const BattleWeather := preload("res://scripts/battle_weather.gd")
const MoveStyles := preload("res://scripts/move_styles.gd")
# 合図の Lua（技の欄 hooks、#1539 段階 H1）を登録するチャンネルの始まり（hooks の n 行目は 512 + n）。
#   命中 0〜191・戻る直前 256・印 257 に重ならない。
const HOOK_LUA_CHANNEL := 512
# 印の Lua（技の timer_lua、#1468 段階B）を登録するチャンネル。今の最大は連鎖の 64 + HOMING_CHAIN_OPTIONS(128) - 1 = 191
#   （旧子弾 4〜12・設置先 13〜36・終点からの子弾 37〜52）なので重ならない 257 にする（256 は段階C の rewind_lua 用に空ける）。
const TIMER_LUA_CHANNEL := 257
# 戻る直前の Lua（技の rewind_lua、#1468 段階C）のチャンネル。上と同じ理由で、連鎖の最大 191 と印の 257 に重ならない 256。
const REWIND_LUA_CHANNEL := 256
# 読める途中保存の最新の版。巻き戻しを使った戦闘だけ版6（rewound_ticks を持つ）で書き、それ以外は版5のまま（#1427）。
#   勝ち条件の占領の進みがある戦闘は版7（objective_progress を持つ。rewound_ticks は巻き戻したときだけ）。
#   合図の見張り・持ち越しがある戦闘は版9（hooks・hook_seq・hook_used・hook_queue。#1539）。
const CHECKPOINT_VERSION := 9
const CHECKPOINT_BASE_VERSION := 5
const MAX_OBJECTIVE_BITS := 16
# 1つだけ立っているビット 2^k を 37 で割った余り → k（2^0〜2^35 の余りはすべて違う）。占領の数えで使う。
const OBJECTIVE_BIT_OF: PackedInt32Array = [-1, 0, 1, 26, 2, 23, 27, 32, 3, 16, 24, 30, 28, 11, 33, 13, 4, 7, 17,
	35, 25, 22, 31, 15, 29, 10, 12, 6, 34, 21, 14, 9, 5, 20, 8, 19, 18]
const CHECKPOINT_LIMIT := 128 * 1024 * 1024
var checkpoint_problem := ""
var _checkpoint_origin := PackedByteArray()
var _checkpoint_initial: Array = []
var _checkpoint_programs: Array[Dictionary] = []
var _checkpoint_object_ids := PackedStringArray()
var _checkpoint_route: Array = []
var _checkpoint_start := {}

const EffectData := preload("res://scripts/effect_data.gd")
var map: BattleMap
var gimmicks: GimmickRunner           # マップギミックの台本のうち、計算に効く部分（地形の変化・当たり判定）
var stage_events: EventRunner         # 戦闘の設定のイベント（マップの切り替えなど）
var view_events: Array = []           # 表示側への知らせ（マップ切り替えの演出など）。表示側が読んだら空にする
var map_switches := 0                 # マップを切り替えた回数（表示側が作り直しに使う）
var structures: Structures            # 体力のある物（城門・家・世界樹など）
var siege := SiegeAI.new()            # 攻城の作戦（敵に歩いて行けないときの CPU の選択。data/battle/siege_ai.json）
var scenery := Scenery.new()           # 景観物の体力と火（部隊の計算から独立）
var _read_area_impacts := false         # 範囲技を使う戦闘だけ、景観物用の命中円を読む
var homing_splash_enabled := false      # 追尾弾に着弾の追加効果がある戦闘だけ円の表示を読む。
var area_pulses_enabled := false        # 連続する発動を戦闘画面で表示する
var classic_enabled := false            # 原作式の技を持つ型がある（#1493。弾を戦闘画面で描く）
var _read_summon_sources := false       # 召喚を使う戦闘だけ、呼び手の番号を受け取る
var object_cells_changed: Array[Vector2i] = []   # 物が壊れて変わったマス（表示側が描き直したら空にする）
var rules := {}
# 新方式（rules.combat = "vt"）の戦闘か。属性の ID・表示名 → 番号（unit_stats.gd）。
var vt_combat := false
var _vt_attr_index := {}
# 原作式の技の Lua の fire（#1496）：「技ID#部品名」→ 登録した部品の番号、作品の技の一覧（skill_part で使う）。
var _classic_ref_index := {}
var _classic_calls: Array = []   # 原作式の技を C++ に登録した呼び出し [名前, 引数]（#2770）
var _classic_skills := {}
# レベルで覚える技（#2672）。型の番号 → [[レベル, 型の番号], ...]（レベルの小さい順）。戦闘の開始時と型を足した時に作る。
var _learn_chains := {}
var _learn_diff := {}   # 覚えた後の型の番号 → {"add": 覚えた技ID, "drop": 置き換えて消えた技ID}（情報の窓用、#2786）
var _learn_floor := {}   # leader_level の無い隊長のユニット → 兵種の classic_level
# 原作式の技の部品の番号（C++ の番号）→ 部品の元の欄（絵・色など）。画面（battle_view.gd）が弾の見た目を引く（#1689 の残り）。
#   同じ技を2つ目の兵種が持ったときや、Lua の shot{...}・skill_part で足した部品も引けるよう、足すたびに書く。
#   見た目だけに使い、計算・途中保存には入れない（途中保存から読んだ後は、技を登録し直す・Lua が撃ち直すと埋まる）。
var classic_part_looks: Array = []
# 大編成では部品番号が65535を超える。飛び番で巨大な配列を確保しない。
var classic_extra_looks := {}
var classic_devour_flash_parts: Dictionary = {}
var classic_drop_landing_parts := {}
var classic_native_anime_parts := {}
var classic_ru_laser_render_parts := {}
const STAGE_LOOK_RULES := ["classic_shot_blank", "classic_shot_shadow", "classic_shake_scale", "classic_shake_by_str", "talk_mood"]   # 舞台に書けば決まりより先に使う（見た目だけ）
var _classic_fire_warned := false
var _classic_summons := false           # 原作式の召喚を持つ型がある（#1583。呼んだユニットの強さを入れる）
# 原作式の技の効果音（#1776）：部品の sound（音の設定の ID）→ 番号。番号は戦闘ごとに出てきた順。
var _classic_sound_names: Array[String] = []
var _classic_sound_numbers := {}
# 台詞（#1805）：部品の msg・兵種の death_line（「台詞@声の ID」）→ 番号。倒れたときの台詞を持つ型があるか。
var _classic_line_texts: Array[String] = []
var _classic_line_numbers := {}
# カットイン（#1923）：部品の cutin と一枚絵 → 番号。番号は戦闘ごとに出てきた順。
var _classic_cutins: Array[Dictionary] = []
var _classic_cutin_numbers := {}
var _gun_keys := {}   # gun_delay の名前 → 番号（#1824）
var _death_lines := false
# 倒れたときの技（兵種の death_skill、#2034）：型の番号 → 原作式の技の ID。倒れた所から撃つ（原作の dead_event の
#   skillTroop(…, dead_ok)。指揮官が倒れたときの士気の技など）。部品の番号は途中復元で変わりうるので毎回引く。
var _death_grants := {}  # 編成テスト。戦死時に本人のHPを調べる、切替前の型ごとの条件。
var _death_skill_types := {}
var _death_skill_bad := {}   # 撃てなかった技の ID（警告は1回だけ）
var _talk := BattleTalk.new()   # 戦況の台詞（兵種の talk、原作式。scripts/battle_talk.gd）
var _disable_unit_retreat := false  # テスト編成で個人の HP による逃走を止める
var _retreat_lines := false   # 逃げ始めたときの台詞（兵種の retreat_line、#1992）を持つ型があるか
# 当たった相手の所の光（#1983）：[相手の番号, 部品の番号] を表示側が読んで空にする。読まれなければ古いものから捨てる。
var classic_hit_flashes: Array = []
var support_images := {}
var _direct_support_icons := false
var support_icons: Array = []
var _classic_flash_parts := false
var play_classic_sounds := false        # 表示側（main.gd）が真にすると、効果音の知らせを view_events に積む
var _classic_growth_rules := {}
var _classic_leader_levels: Array = []  # 出撃した部隊ごとの leader_level（呼び手のレベル、成長の無い戦闘）
var native                            # BattleNative（C++）
var dt := 1.0 / 30.0
var tick := 0                         # 物語の時計（巻き戻しても戻らない）。イベント・ギミック・会話・表示・経験値の倍率が使う
var native_tick := 0                  # C++ の刻み（巻き戻しで戻る）。時間制限・C++ へ渡す刻みに使う（#1427）
var _rewound_ticks := 0               # 巻き戻した刻みの合計。tick == native_tick + _rewound_ticks
var _rewind: BattleRewind = null      # 巻き戻しの保存の係。技の Lua に rewind_save( がある戦闘だけ作る（#1447）
var _rewind_loaded_used := 0          # 途中保存から読んだ巻き戻しの回数
var _timers := BattleTimers.new()      # 時限の印の係（#1468 段階B）。巻き戻しで戻らない。途中保存の版8に入る
# 天気の種類と強さ（#1558。battle_weather.gd）。物語の時計で進むので巻き戻しで戻らない。途中保存では版を上げずに欄 weather を足す。
# 編成画面・シナリオから渡された表示設定。戦闘計算には使わない。
# 戦闘上は無降水でも、日差しは明示した晴天だけに表示する。
var sunny_sky := false
var _sunny_start := false
var field_light := "day"
var fog_density := 1.0
var weather := BattleWeather.new()
var season := ""   # 季節の id（spring・summer・autumn・winter。戦略の戦闘が渡す。無ければ地図の season）
var _weather_start := {}              # 戦闘の始めの天気（途中保存に欄 weather が無いときに使う）
var _hooks := BattleHooks.new()        # 合図の係（#1539 段階 H1）。見張りは巻き戻しで戻らない。途中保存の版9に入る
var _hook_own_ons := {}                # 型の hooks に書かれた常に効く合図の ID の集合（戦闘の始めに作る）
var _hook_damage: Array = []           # Lua の unit_damage が作った出来事 [当てた人, 受けた人, 量, 倒れたか]（次の合図の処理が読む）
var _hook_levelups: Array = []         # レベルが上がった [人, 新しいレベル]（同上）
var _hook_warned_carry := false        # 持ち越しの上限を超えた警告を出したか（途中保存には入れない。読み込むと偽に戻る）
var _hook_units := {}                  # 今の刻みで見張られている人（watch の対象と、常に効く合図を持つ型の人）の集合
# 様子の合図（段階 H2）。「前の刻み」の記録は見張られている人だけ取り、途中保存には入れない（戻った後・読み込んだ後に今の状態から取り直す）。
var _hook_prev := {}                   # ユニット → 前の刻みの記録 {"pct", "st"（状態ID→重ね数）, "areas"（区域名→中か）, "touch"（登録の鍵→触れている相手の集合）}
var _hook_own_state := {}              # 型番号 → 型の hooks の様子の合図の行 [[行の番号, 合図ID, 条件の表], ...]
var _hook_state_tick := -10            # 前の刻みの記録を最後に取った C++ の刻み（前の刻みでなければ記録は古い）
var _hook_state_seq := 0               # この通し番号以上の watch は、まだ前の刻みの記録を取っていない（その刻みは出さない）
var _hook_touch_budget := 0            # この刻みにまだ比べられる「触れた」の組の数
var _hook_warned_touch := false
var _hook_warned_areas := {}
# 段階 H3（#1539 §1・§5）：技を使った・踏みとどまった・常にかかる状態。
const EV_CAST := 7
const EV_ENDURE := 8
const LINE_FRAMES := 50       # 台詞の窓が出ている長さの既定（原作の btl_msgtime の既定、#1818）
const EV_CLASSIC_MSG := 11    # 原作式の技の部品が出た（a＝撃った人、value＝台詞の番号。#1805）
const EV_RETREAT := 14  # 逃げ始めた（value＝1）・止めた（value＝0）（a＝人。#1992）
const EV_SUPPORT_ICON := 15   # a=対象、value=上昇した能力。数値の適用は発射時。
const SUPPORT_ICON_DOWN := 1
const SUPPORT_ICON_DIRECT := 2
const EV_CLASSIC_FLASH := 13  # 光る部品が当たった（a＝当たった相手、value＝部品の番号。#1983）
const EV_CLASSIC_CUTIN := 12  # 原作式の技の部品が出た（a＝撃った人、value＝カットインの番号。#1923）
const EV_CLASSIC_SOUND := 10  # 原作式の技の部品が出た（a＝撃った人、value＝音の番号。#1776）
const EV_SUMMON_DUE := 9      # 欄 summon の召喚の技の溜めが終わった（a＝使い手。出すのは GDScript。召喚 SA）
var _hook_cast_on := false             # 技の型に「技を使った」を出させているか（必要になった時に付ける。途中保存に入れない）
var _hook_native_cursor := 0           # 合図が読んだ C++ の出来事の件数（Lua の体力の変更で後から足された「踏みとどまった」を拾うため）
var _hook_native_warned := false       # 古い戦闘ライブラリの警告を出したか
# 戦闘のイベントの入口（#1603 段階 H4、docs/codex/tasks/BATTLE-HOOKS.md §4）。
#   合図の Lua の battle_event("名前") で戦闘を止め、外へ知らせる。途中保存の版9に入る（待っている要求だけ）。
signal battle_event_requested(request: Dictionary)   # {"seq", "name", "unit", "watcher", "skill", "origin", "tick"}
var auto_finish_battle_events := true                # 画面の無い戦闘（おまかせ・試験・戦略の自動戦闘）はすぐ終える
var _battle_events: Array[Dictionary] = []           # 待っている要求（seq の順。最大 BattleHooks.EVENT_LIMIT 件）
var _battle_event_fresh: Array[Dictionary] = []      # まだ知らせていない要求
var _battle_event_new: Array[Dictionary] = []        # この刻みの合図の処理で出た要求（刻みの合図の最後に列へ入れる）
var _battle_event_seq := 0                           # 次に使う通し番号（戦闘の中で増えるだけ）
var _battle_event_warned_wait := false
var _battle_event_warned_full := false
var _skill_seals := {}                 # 技を封じた人の番号 → true（#1468 段階D）。巻き戻しで戻らない。途中保存の版8に入る
var _native_seal_hp := false           # 戦闘ライブラリに封印と体力の変更（段階A）があるか。試験は false にして古いライブラリを真似る
var _seal_hp_warned := false           # 古いライブラリで封印・体力の要求を捨てた警告を出したか（1戦闘1回）
var _rewind_units := 0                # 前の刻みの最後のユニット数・部隊数（増えたら区切る）
var _rewind_squads := 0
var rewind_capture_calls := 0         # 巻き戻しの保存で C++ の capture_checkpoint を呼んだ回数（試験用）
var winner := -1
var auto_teams := [true, true]
var types: Array = []                 # 兵種の番号 → 定義（units.json の中身）
var type_ids: Array[String] = []
var motion_rigs := {}   # 兵種番号 → モーションと素材の基準パス
var effect_names: Array[String] = []  # 効果のビットの番号 → 名前
var effect_defs := {}                # 効果の名前 → 定義（v2）。空なら効果の計算はしない
var effect_ids: Array[String] = []   # C++ の効果の番号 → 名前（名前の文字の順）
var _untargetable_defs := {}   # 狙われない状態の C++ の効果の番号 → true（段階 S4。古いライブラリでは空）
var resist_ids: Array[String] = []   # 耐性の番号 → 名前（名前の文字の順）
var tag_ids: Array[String] = []      # 印の番号 → 名前（名前の文字の順、32 個まで）
var _kind_index := {}                # 地形の名前 → C++ の地形の種類の番号（今の地図のもの）
var _terrain_ids: Array[String] = []  # この地図の地形番号 → 名前
var _terrain_numbers := {}           # 名前 → 地形番号
var _selected := PackedInt32Array()  # C++ が地面・覆いから選んだ地形番号
var move_defs := {}                  # 動き方の名前 → 定義（move_types.json）
var move_ids: Array[String] = []     # 追加した動き方の名前（C++ の番号 2, 3, … の順。名前の文字の順）
var order_log: Array = []
var events: Array = []                # この刻みに起きたこと {"type","from","to","ranged","high"} など（want_events のときだけ作る）
var _period_lua_runner: EffectPeriodLua
var _period_lua_mask := PackedByteArray()
var _period_lua_sources: Array[Array] = []
var _period_lua_issues := {}
var _period_lua_status_ids := {}
var _period_lua_status_queue: Array[Vector2i] = []

var _cast_lua_runner: SkillCastLua
var _cast_lua_mask := PackedByteArray()
var _cast_lua_sources: Array[Array] = []
var _cast_lua_programs := {}
var _cast_lua_compile_issues: Array[int] = []
var _cast_lua_runtime_issues := {}
var _cast_lua_compiled := {}   # 本文 → 鍵（同じ本文は1回だけ組み立てる。後から足した型も使う）

var _skill_hit_runner: SkillHitLua
var _skill_hit_sources: Array[Array] = []
var _skill_hit_programs := {}
var _skill_hit_effects: Array[String] = []
var _exp_steal_types := {}  # 兵種番号 → 技の欄 exp_steal（当てるたびに奪う量、成長④ #1362）
var _skill_hit_problems := {}
var _skill_hit_compiled := {}  # 本文 → 鍵（後から足した型も使う）
var want_events := false              # 表示の光る・攻撃の線は C++ の SpriteBatcher が直接読むので、ふだんは作らない

var n := 0
var pos := PackedVector2Array()
var facing := PackedVector2Array()
var hp := PackedFloat32Array()
var max_hp := PackedFloat32Array()
var alive := PackedByteArray()
var eff := PackedInt32Array()
var team := PackedInt32Array()
var utype := PackedInt32Array()
var squad_of := PackedInt32Array()
var radius := PackedFloat32Array()
var fly := PackedByteArray()
var summon_sources := PackedInt32Array()  # ユニットの番号 → 呼び手の番号。元のユニットは -1

var squad_n := 0
var squad_alive := PackedInt32Array()
var squad_leader := PackedInt32Array()
var squad_order := PackedInt32Array()
var squad_team := PackedInt32Array()
var squad_goal := PackedVector2Array()
var squad_members: Array[PackedInt32Array] = []
var _battle_person_slots := {}
# 技の Lua の人材の写し（#1721 段階Q4）：stage._person_snapshot の行（無い・壊れているときは出撃枠の人材）と ID → 行。
var _person_rows: Array = []
var _person_snapshot_by_id := {}
var _person_query_warned := {}
var person_query_warnings: Array[String] = []   # 人材の写し・find_persons の警告（戦闘ごとに同じ文は1回だけ）
# 補助の技と対象選び（#1383 成長⑤）。人材の番号＝この戦闘の人材IDを文字の順に並べた位置、目印＝地図の地点・区域の番号。
var _target_person_numbers := {}
var _target_points := {}
var _target_areas := {}
var _ally_buff_types: Array[int] = []
var _target_skill_types: Array[int] = []  # target の欄を書いた範囲の技・回復の技の型（#1792）
var _target_by_script := false            # 命中時・かけたときの Lua に select_units がある（人材の番号と目印を登録する）
var _target_pick_runner: TargetPickLua = null   # 「Luaで選ぶ」（#1383 ⑤d）
var _target_pick_mask := PackedByteArray()      # 型の番号 → 1 なら「Luaで選ぶ」を呼ぶ
var _target_pick_programs := {}                 # 型の番号 → 組み立てた本文の鍵
var _target_pick_problems := {}                 # 実行の誤りを警告した本文（戦闘で1回だけ）
var _target_pick_compiled := {}                 # 本文 → 鍵（後から足した型も使う）
var _target_person_ids := PackedStringArray()   # 人材の番号 → 人材ID
var target_warnings: Array[String] = []   # 名前が無いなどの警告（戦闘ごとに同じ文は1回だけ）
var _battle_chapter_values := {} # 出撃を決めた時点の章の記録
var _reserves := {}
var _arrived_reserves := {}
var _reserve_growth := {}      # 遅れて出る部隊 → 出撃時に渡すレベルの能力の材料（途中保存の照合には入れない）
var growth: BattleGrowth = null  # 戦闘中の経験値（作品に growth があるときだけ。stage の _growth_on）
var _unit_levels := {}          # ユニット → 強さを入れたときのレベル（兵・召喚されたユニットも。召喚の summon_level の元、#2526）
var _unit_stat_growth := {}     # ユニット → C++ に渡したレベルの能力の加算（Lua の unit_stat が読む。#1582）
var _unit_stat_attr_index := {} # 旧方式の戦闘で Lua の unit_stat(u, "consti", 属性) が使う属性の名前 → 番号（初めて読むときに作る）
var scripted_squad_holds := {}  # 攻城AIにも適用する台本の待機。
var player_locked_squads := {}
var _initial_squad_count := 0
var awakening_types := {}
var awakening_keeps_bonuses := false
var _awakening_bonuses_by_person := {}
var _persistent_awakening_forms := {} # 台本で許可された [人材ID, 兵種ID, 技ID]。
var _battle_signals: Dictionary[String, bool] = {}
var _lasting_awakenings := {}         # 人材ID → 最後に成功した引き継ぎ対象の変身。
var _scripted_skill_types := {} # [術者の現在の兵種番号, 作品の技ID] → 発技だけに使う型。
var _automatic_awakening_map := -1
var _automatic_awakening_seen := 0
var _automatic_awakening_pending: Array[Dictionary] = []
var _attack_team := 0
# 戦闘の途中で足す型（召喚・技の付与・変身の共通の土台。BATTLE-SUMMON-SKILLS §8、段階 S1）。
signal types_added(first: int, count: int)   # 型が増えた（表示が絵を読み足す）
signal unit_form_changed(unit: int)          # 技の付け替え・Lua の変身・巻き戻しで姿が替わった（表示が絵を替える。段階 S5）
const LATE_TYPE_LIMIT := 128                 # 1戦闘で足せる件数
var _late_types: Array = []                  # 足した順の [兵種ID, 技ID, 人材ID, 足した型の番号]（途中保存の late_types）
var _late_keys := {}                         # 型の鍵 [兵種ID, 技ID, (補正のある人材ID)] → 型の番号
var _late_warned := false
var _late_source := {}                       # 型を作るための兵種・技・効果の表（_setup_rest で入れる）
# 人材を呼ぶ（写し。BATTLE-SUMMON-SKILLS §2、段階 S3）：人材ID → 元の人材の番号（C++ の Unit.origin）と、本人の隊長のユニット。
#   番号は人材の写しの並び（無ければ出撃枠）の順、その後は初めて要った順。origin は C++ の保存に入らないので入れ直す。
var _origin_numbers := {}
var _person_origin_units := {}               # 本人の隊長のユニット番号 → 人材ID（出撃した時の隊長）
var _copy_squads := {}                       # 人材ID → 写しの型を作る仮の部隊（作った分の覚え）
var _checkpoint_type_count := 0              # 途中保存の準備をした時の型の数（足した型の番号はこれ以上）
var _late_base := 0                          # 途中保存の準備の前（開始時）に足した型の数。人材の常に効く技の型など（段階 S6）
var _late_base_keys := {}                    # その時の _late_keys（地図切替を通し直す候補へ渡す）
# 召喚の係（BATTLE-SUMMON-SKILLS §1.2、段階 S2）：欄 summon の技と Lua の summon_unit が出した召喚物。
var summons := BattleSummons.new()
var unit_skills := BattleUnitSkills.new()     # 戦闘の中の技の持ち方（段階 S5。型の姿の記録と Lua のずっと残る変身）
# 戦闘の AI の台本の係（#2438、BATTLE-AI-SCRIPT.md）。戦闘データの ai_scripts で軍ごとに Lua の台本を1つ持つ。
var ai_scripts := BattleAiScript.new()
var _summon_due := false                     # 欄 summon の技（溜めの後に知らせだけ出す型）がある戦闘
var _growth_rules_all := {}                  # 成長の決まり（成長の無い戦闘でも召喚物の強さに使う）
var _squad_leader_levels := {}               # 部隊の番号 → 出撃時の隊長のレベル（成長の無い戦闘の召喚物の強さ）
var _scripted_winner := -1
var objectives: Array = []                # 勝ち条件（battle_objectives.gd）。どれか1つで決着
var _objective_marks := {}                # 目印の名前 → 戦闘設定の部隊の並び
var _objective_progress := PackedInt32Array()  # 条件ごとの占領の進み（take・hold の刻み数。ほかは 0）
var _objective_targets: Array = []        # 条件ごとの今の地図での対象（_bind_objectives で作る）
var _objective_cells := PackedInt32Array()  # マス番号 → そこを範囲に含む take・hold の条件のビット（最大16件）
var _objective_fixed := PackedByteArray()   # ユニットの番号 → 耐久物のユニットなら 1（占領の数に入れない）
var _objective_zone_count := 0            # take・hold で範囲を持つ条件の数（0 なら数えない）
var objective_warnings := PackedStringArray()  # 存在しない名前の警告（試験で数える。表示には使わない）
var objective_result := {}                # 勝ち条件で決着したとき {"index", "kind"}。それ以外は空
var stage_squad_ids := PackedInt32Array()  # 戦闘設定の並び → 実際の部隊番号。配置できなかった部隊は -1
var _given_lines := {}   # 原作式のリーダー・アシストスキルで付いた技（#2126）：{戦闘設定の部隊の番号: {"leader", "leader_lines", "troops": {兵種 ID: 行}}}


# マス i の [歩けるか(0/1), 進む重さ, 地形の効果のビット]
func cell_props(i: int, terrain_id: String = "") -> Array:
	if not map.void_cells.is_empty() and map.void_cells[i]: return [2,10,0]
	var td: Dictionary = map.terrain_defs[terrain_id] if terrain_id != "" else map.terrain_def(Vector2i(i % map.width, i / map.width))
	var w := 1 if bool(td.get("passable", true)) and map.blocked[i] == 0 else 0
	var weight: int = map.obj_cost[i] if i < map.obj_cost.size() else 0   # 茂み・瓦礫など物で決めた重さ
	if i < map.obj_walk.size() and map.obj_walk[i] == 1:
		return [1, maxi(10, weight), 0]   # 足場の物の上：下の地形に関係なく歩ける。地形の効果もかからない
	var bits := 0
	for e in td.get("effects", []):
		bits |= 1 << _effect_bit(String(e["id"]) if e is Dictionary else String(e))
	return [w, maxi(int(td["move_cost"]), weight), bits]


# 同じ地形の通常マスでは、通行・費用・効果をまとめて再利用する。
func _fill_cell_properties(walk: PackedByteArray, cost: PackedInt32Array, tfx: PackedInt32Array) -> void:
	var cells := map.width * map.height
	walk.resize(cells)
	cost.resize(cells)
	tfx.resize(cells)
	var plain := {}
	for i in cells:
		var id: String = _terrain_ids[_selected[i]]
		var props: Array
		if map.blocked[i] or (i < map.obj_walk.size() and map.obj_walk[i]) or (i < map.obj_cost.size() and map.obj_cost[i] > 0) or (not map.void_cells.is_empty() and map.void_cells[i]):
			props = cell_props(i, id)
		else:
			if not plain.has(id): plain[id] = cell_props(i, id)
			props = plain[id]
		walk[i] = props[0]
		cost[i] = props[1]
		tfx[i] = props[2]


# 地図全体または変更分の地面と覆いを渡し、各判定が参照する番号をそろえる。
func _select_terrains(cells: PackedInt32Array = PackedInt32Array()) -> void:
	var whole := cells.is_empty()
	if whole:
		_terrain_ids.assign(map.terrain_defs.keys())
		_terrain_ids.sort()
		_terrain_numbers.clear()
		for k in _terrain_ids.size():
			_terrain_numbers[_terrain_ids[k]] = k
	var count := map.terrain.size() if whole else cells.size()
	var ground := PackedInt32Array()
	ground.resize(count)
	var cover := PackedInt32Array()
	if not map.cover.is_empty():
		cover.resize(count)
	for k in count:
		var i := k if whole else cells[k]
		ground[k] = _terrain_numbers[map.terrain[i]]
		if not cover.is_empty():
			cover[k] = _terrain_numbers.get(map.cover.get(i, ""), -1)
	var selected: PackedInt32Array = native.set_terrain_layers(ground, cover, cells)
	if whole:
		_selected = selected
	else:
		for k in count:
			_selected[cells[k]] = selected[k]


# 覆いの塗り替えを、戦闘中の道探しと表示の両方に知らせる。
func _on_cover_changed(cell: Vector2i) -> void:
	update_cell_kinds(PackedInt32Array([map.idx(cell)]))
	gimmicks.changed.append(cell)


# p_effects：効果の定義（effects.json の中身。v1 でも v2 でもよい）。空なら効果の計算はしない
# p_move_types：動き方の定義（move_types.json の中身）。空なら歩きと飛行だけ
# freeze_objects：編集用の地図をそのまま表示・下見するときだけ false にする。
func setup(p_map: BattleMap, stage: Dictionary, unit_defs: Dictionary, p_rules: Dictionary, p_seed: int, p_gimmicks: Array = [], p_effects: Dictionary = {}, p_move_types: Dictionary = {}, freeze_objects := true) -> void:
	if map != null and map.cover_changed.is_connected(_on_cover_changed):
		map.cover_changed.disconnect(_on_cover_changed)
	_checkpoint_origin.clear()
	_checkpoint_initial.clear()
	_checkpoint_programs.clear()
	_checkpoint_object_ids.clear()
	_checkpoint_route.clear()
	_checkpoint_start.clear()
	map = p_map
	# 本番の戦闘では門を閉じる（壊れるまで誰も通れない）。エディターの下見（freeze_objects=false）では開けたまま
	if freeze_objects and not map.gates_closed:
		map.gates_closed = true
		map.rebuild_objects()
	scenery = Scenery.new()
	if freeze_objects:
		map.freeze_auto_objects()
		scenery.setup(map)
	rules = p_rules
	var limit := BattleTime.authored_seconds(stage.get(BattleTime.RULE_FIELD))
	if limit > 0:
		rules = p_rules.duplicate()
		rules[BattleTime.RULE_FIELD] = limit
	dt = 1.0 / float(rules["tick_rate"])
	native = ClassDB.instantiate("BattleNative")
	if native == null:
		push_error("C++ の部品（BattleNative）が読み込めません。bin フォルダの .dll / .so と battle.gdextension を確かめてください")
		return
	# 地図：高さ・歩けるか・進む重さ・地形の効果（ビット）
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	var tfx := PackedInt32Array()
	effect_names.clear()
	_select_terrains()
	_fill_cell_properties(walk, cost, tfx)
	native.set_map(map.width, map.height, map.surface_heights(), walk, cost, tfx)
	# 原作と同じ能力の名前（attack・defense・move）も、計算で使う名前にそろえてから渡す（unit_stats.gd）。
	var vt := UnitStats.vt_combat(stage) or UnitStats.vt_combat(rules)
	_setup_vt_combat(vt, stage)
	# 原作の 1 秒のコマの数（#2129）を、弾の絵のコマ送り・揺れ・光にも使う。
	ClassicLooks.set_original_fps(rules)
	native.set_rules(rules)
	# 舞台の face_colorkey（#2020）：台詞の窓の顔の絵で透明にする色（原作の context の face_colorkey）。見た目だけ。
	if stage.has("face_colorkey"):
		rules = rules.duplicate()
		rules["face_colorkey"] = stage.face_colorkey
	# 舞台の弾の見た目の決まり（#2099）：絵の無い弾の描き方・浮いた弾の影。見た目だけ。
	for key: String in STAGE_LOOK_RULES:
		if stage.has(key):
			rules = rules.duplicate()
			rules[key] = stage[key]
	_disable_unit_retreat = stage.get("_disable_unit_retreat", false) == true
	_setup_rest(stage, UnitStats.units(unit_defs, vt), p_seed, p_gimmicks, p_effects, p_move_types)
	map.cover_changed.connect(_on_cover_changed)


# 新方式（BATTLE-VT-COMBAT.md §3・§6）：C++ に "combat": "vt" を渡し、属性の一覧から名前 → 番号を作る。
#   旧方式では何もしない（rules も C++ への登録も今と同じ）。作品の一覧は stage の _attributes に置ける。
func _setup_vt_combat(vt: bool, stage: Dictionary) -> void:
	vt_combat = vt
	_vt_attr_index.clear()
	if not vt:
		return
	if rules.get("combat") != "vt":
		rules = rules.duplicate()
		rules["combat"] = "vt"
	# 舞台の "vt"（#1894）：新方式の表 rules.vt の値を、その戦闘だけ上書きする（原作の context の値を舞台に持たせるため）。
	var stage_vt: Variant = stage.get("vt")
	if stage_vt is Dictionary and not (stage_vt as Dictionary).is_empty():
		var vt_rules: Dictionary = (rules.get("vt") as Dictionary).duplicate() if rules.get("vt") is Dictionary else {}
		vt_rules.merge(stage_vt, true)
		rules = rules.duplicate()
		rules["vt"] = vt_rules
	var attributes: Variant = stage.get("_attributes")
	_vt_attr_index = UnitStats.attribute_index(attributes if attributes is Dictionary else UnitStats.load_attributes())


# 新方式なら、型（兵種・技を当てた型・物）の能力と技の欄を C++ に渡す。
func set_native_vt_type(index: int, def: Dictionary) -> void:
	if vt_combat and native.has_method(&"set_unit_type_vt"):
		native.set_unit_type_vt(index, UnitStats.vt_native(def, _vt_attr_index))


# 途中保存を新しい計算へ戻した後に、新方式の表とすべての型の欄を入れ直す（旧方式では何もしない）。
func _register_vt_types() -> void:
	if not vt_combat or not native.has_method(&"set_vt_rules"):
		return
	native.set_vt_rules(_vt_native_rules())
	for index in types.size():
		set_native_vt_type(index, types[index])


# C++ に渡す新方式の表：rules に、状態 → 効果の番号（"_status_effect_index"）を足した写し（§5、段階④）。
func _vt_native_rules() -> Dictionary:
	var out := rules.duplicate()
	var vt: Dictionary = (rules.get("vt") as Dictionary).duplicate() if rules.get("vt") is Dictionary else {}
	vt["_status_effect_index"] = UnitStats.status_effect_index(rules, effect_ids)
	out["vt"] = vt
	return out


func rate() -> int:
	return int(rules["tick_rate"])


# エンジンが使う制限時間と同じ刻みに換算する。
func time_limit_ticks() -> int:
	if native.has_method("get_deadline_ticks"):
		return native.get_deadline_ticks()
	return int(float(rules.get(BattleTime.RULE_FIELD, BattleTime.DEFAULT_SECONDS)) * float(rate()))


# 台本の時刻に戦闘側の期限だけを変える。旧DLLではこのトラックを適用しない。
func change_deadline(seconds: int) -> void:
	if native.has_method("change_deadline"):
		native.change_deadline(seconds)


# 残り1刻みでも、画面上は戦闘が続いていると分かる秒数を出す。
func remaining_seconds() -> int:
	return ceili(float(maxi(0, time_limit_ticks() - native_tick)) / rate())


func _add_zones() -> void:
	for z in map.zones:
		var bit := 1 << _effect_bit(String(z["effect"]))
		var e := effect_ids.find(String(z["effect"]))   # 効果の定義があれば、効果もかける
		var stacks := int(z.get("stacks", 1))
		if z["shape"] == "circle":
			var c: Vector2 = z["center"]
			native.add_zone_circle(c.x, c.y, float(z["radius"]), bit)
			if e >= 0:
				native.add_zone_effect_circle(c.x, c.y, float(z["radius"]), e, stacks)
		else:
			var r: Rect2i = z["rect"]
			native.add_zone_rect(r.position.x, r.position.y, r.end.x - 1, r.end.y - 1, bit)
			if e >= 0:
				native.add_zone_effect_rect(r.position.x, r.position.y, r.end.x - 1, r.end.y - 1, e, stacks)


# ---------- 効果（D-01） ----------
# 効果・耐性・印・地形の種類・兵種の耐性と印の効果を C++ に登録する（効果の定義が無ければ何もしない）
func _setup_effects(catalog: Dictionary) -> void:
	effect_defs = catalog
	effect_ids.clear()
	resist_ids.clear()
	tag_ids.clear()
	_kind_index.clear()
	_period_lua_runner = null
	_period_lua_mask.clear()
	_period_lua_sources.clear()
	_period_lua_issues.clear()
	_period_lua_status_ids.clear()
	_untargetable_defs.clear()
	_period_lua_status_queue.clear()
	if effect_defs.is_empty():
		return
	effect_ids.assign(effect_defs.keys())
	effect_ids.sort()
	# 耐性の名前：効果の resist と兵種の resist に出てくる名前を、文字の順に並べる
	var rset := {}
	for id in effect_ids:
		if String(effect_defs[id]["resist"]) != "":
			rset[String(effect_defs[id]["resist"])] = true
	for t in types:
		if t.get("resist") is Dictionary:
			for r in t["resist"]:
				rset[String(r)] = true
	resist_ids.assign(rset.keys())
	resist_ids.sort()
	for id in effect_ids:
		var d: Dictionary = effect_defs[id].duplicate()
		d["resist"] = resist_ids.find(String(d["resist"])) if String(d["resist"]) != "" else -1
		native.add_effect_def(d)
	_setup_untargetable()
	_setup_effect_period_lua()
	# 印の名前：地形の tags と兵種の on_tags に出てくる名前を、文字の順に（32 個まで）
	var tset := {}
	for id in map.terrain_defs:
		for tg in map.terrain_defs[id].get("tags", []):
			tset[String(tg)] = true
	for t in types:
		if t.get("on_tags") is Dictionary:
			for tg in t["on_tags"]:
				tset[String(tg)] = true
	tag_ids.assign(tset.keys())
	tag_ids.sort()
	if tag_ids.size() > 32:
		push_warning("地形の印は 32 個までです（%d 個あります）。後ろの印は使われません" % tag_ids.size())
		tag_ids.resize(32)
	_register_kinds()
	# 兵種の耐性、地形の印、命中したときにかかる効果を、登録済みの効果番号にそろえる。
	var on_hit_ids := CombatSkill.on_hit_effect_ids(effect_defs)
	for ti in types.size():
		_bind_type_effects(ti, on_hit_ids)


# 型 ti の耐性・地形の印・命中したときにかかる効果を、登録済みの効果番号で C++ へ渡す（後から足した型にも使う）。
func _bind_type_effects(ti: int, on_hit_ids: Array) -> void:
	var can_bind_on_hit: bool = native.has_method(&"set_unit_type_on_hit_effect")
	var can_bind_impact_field: bool = native.has_method(&"set_unit_type_impact_field_effect")
	var t: Dictionary = types[ti]
	var status: String = String(t.get("on_hit_effect", ""))
	if can_bind_on_hit and not status.is_empty() and (status in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(status)):
		var status_index := effect_ids.find(status)
		if status_index >= 0:
			native.set_unit_type_on_hit_effect(ti, status_index)
	if can_bind_impact_field:
		var field_status := String(t.get("impact_field_effect", ""))
		if not field_status.is_empty() and (field_status in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(field_status)):
			var field_status_index := effect_ids.find(field_status)
			if field_status_index >= 0:
				native.set_unit_type_impact_field_effect(ti, field_status_index)
	if native.has_method(&"set_unit_type_range_end_field_effect"):
		var field_status := String(t.get("range_end_field_effect", ""))
		if not field_status.is_empty() and (field_status in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(field_status)):
			var field_status_index := effect_ids.find(field_status)
			if field_status_index >= 0:
				native.set_unit_type_range_end_field_effect(ti, field_status_index)
	if native.has_method(&"set_unit_type_flight_field_effect"):
		var field_status := String(t.get("flight_field_effect", ""))
		if not field_status.is_empty() and (field_status in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(field_status)):
			var field_status_index := effect_ids.find(field_status)
			if field_status_index >= 0:
				native.set_unit_type_flight_field_effect(ti, field_status_index)
	if native.has_method(&"set_unit_type_field_option_effect"):
		var groups: Dictionary = t.get("field_options", {})
		for channel in CombatSkill.FIELD_OPTION_BRANCHES.size():
			var group: Dictionary = groups.get(CombatSkill.FIELD_OPTION_BRANCHES[channel], {})
			var options: Array = group.get("effects", [])
			for slot in options.size():
				var status_id: String = options[slot]
				if not status_id.is_empty() and (status_id in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(status_id)):
					var effect_index := effect_ids.find(status_id)
					if effect_index >= 0:
						native.set_unit_type_field_option_effect(ti, channel, slot, effect_index)
	if native.has_method(&"set_unit_type_homing_child_effect"):
		var child_status := String(t.get("homing_child_effect", ""))
		if not child_status.is_empty() and (child_status in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(child_status)):
			var child_status_index := effect_ids.find(child_status)
			if child_status_index >= 0:
				native.set_unit_type_homing_child_effect(ti, child_status_index)
	if native.has_method(&"set_unit_type_homing_child_slot_effect"):
		var options: Array = t.get("homing_child_option_effects", [])
		for slot in options.size():
			var effect: String = options[slot]
			if not effect.is_empty() and (effect in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(effect)):
				var effect_index := effect_ids.find(effect)
				if effect_index >= 0:
					native.set_unit_type_homing_child_slot_effect(ti, slot, effect_index)
	if native.has_method(&"supports_terminal_homing_children"):
		var terminal: Dictionary = t.get("homing_terminal_child_effects", {})
		for slot: int in terminal:
			var status_id: String = terminal[slot]
			if not status_id.is_empty() and (status_id in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(status_id)):
				var effect_index := effect_ids.find(status_id)
				if effect_index >= 0:
					native.set_unit_type_homing_child_slot_effect(ti, slot, effect_index)
	if native.has_method(&"set_unit_type_chain_effect"):
		var metadata: Array = t.get("homing_chain_metadata", [])
		for chain_slot in metadata.size():
			var effect: String = metadata[chain_slot].effect
			if not effect.is_empty() and (effect in on_hit_ids or CombatSkill.ON_HIT_EFFECTS.has(effect)):
				var effect_index := effect_ids.find(effect)
				if effect_index >= 0:
					native.set_unit_type_chain_effect(ti, chain_slot, effect_index)
	if t.get("resist") is Dictionary:
		var arr := PackedFloat32Array()
		arr.resize(resist_ids.size())
		for r in t["resist"]:
			var k := resist_ids.find(String(r))
			if k >= 0:
				arr[k] = float(t["resist"][r])
		native.set_unit_type_resist(ti, arr)
	if t.get("on_tags") is Dictionary:
		var keys: Array = (t["on_tags"] as Dictionary).keys()
		keys.sort()
		for tg in keys:
			var b := tag_ids.find(String(tg))
			if b < 0:
				continue
			for a in EffectData.normalize_applies(t["on_tags"][tg]):
				var e := effect_ids.find(String(a["id"]))
				if e >= 0:
					native.add_unit_type_tag_effect(ti, b, e, int(a["stacks"]))


# 今の地図の地形ごとに「地形の種類」を C++ に登録し、マスごとの種類を渡す（地図を切り替えたときも呼ぶ）
func _register_kinds() -> void:
	_kind_index.clear()
	if effect_ids.is_empty():
		return
	var ids: Array = map.terrain_defs.keys()
	ids.sort()
	for id in ids:
		var td: Dictionary = map.terrain_defs[id]
		var applies: Array = []
		for a in td.get("effects", []):
			var e := effect_ids.find(String(a["id"]))
			if e >= 0:
				applies.append({"def": e, "stacks": int(a.get("stacks", 1))})
		var bits := 0
		for tg in td.get("tags", []):
			var b := tag_ids.find(String(tg))
			if b >= 0:
				bits |= 1 << b
		_kind_index[id] = native.add_terrain_kind(applies, bits)
	var all := PackedInt32Array()
	all.resize(map.width * map.height)
	for i in all.size():
		all[i] = cell_kind(i)
	native.set_cell_kinds(all)


# マス i の地形の種類の番号（足場の物の上は地形の効果がかからないので -1）
func cell_kind(i: int) -> int:
	if i < map.obj_walk.size() and map.obj_walk[i] == 1:
		return -1
	return int(_kind_index.get(_terrain_ids[_selected[i]], -1))


# 味方だけ通れる門（定義の gate: "own"）のマスと、通れる陣営を C++ に送る（壊れた門は外れる）
func send_gates(skip_empty := false, candidates = null) -> void:
	if native == null or not map.gates_closed: return
	var cells := PackedInt32Array()
	var teams := PackedInt32Array()
	for ob in (map.objects if candidates == null else candidates):
		if BattleMap.gate_mode(ob) != "own": continue
		var t := int(ob.get("team", 2))
		if structures != null and structures.swap_teams: t = 1 - t
		for c in map.object_cells(ob):
			if map.in_bounds(c):
				cells.append(map.idx(c))
				teams.append(t)
	if not skip_empty or not cells.is_empty():
		native.set_gate_cells(cells, teams)


# 地面・覆い・足場が変わったマスの道、移動速度、印、効果をまとめて更新する。
func update_cell_kinds(cells: PackedInt32Array) -> void:
	if cells.is_empty(): return
	# 地形はスナップショットで戻るのに GDScript の地図とギミックの進みは戻らないので、巻き戻しを区切る（#1427）
	rewind_cut("地形の変化")
	# 今回だけ使う。地図や物の置換をまたいで保持しない。旧DLLは従来の走査。
	var groups: Array = native.object_grid_candidates(map.objects) if native.has_method(&"object_grid_candidates") else [null, null, null]
	send_gates(false, groups[0])
	scenery.terrain_changed(cells)
	_select_terrains(cells)
	map._edges.clear()
	var heights := PackedInt32Array()
	var foot := PackedByteArray()
	var weights := PackedInt32Array()
	var effects := PackedInt32Array()
	for i in cells:
		var props := cell_props(i, _terrain_ids[_selected[i]])
		heights.append(map.surface_at(i))
		foot.append(props[0])
		weights.append(props[1])
		effects.append(props[2])
	native.set_cells(cells, heights, foot, weights, effects)
	if not _kind_index.is_empty():
		var ks := PackedInt32Array()
		for i in cells:
			ks.append(cell_kind(i))
		native.set_cell_kinds_at(cells, ks)
	_update_move_layers(cells)
	# 壊れた・燃えた・置き換わった物は弾を止めない・守らないので、物の値も送り直す（#3117・#3118）
	ObjectShots.send(self, groups[1])
	ObjectUnder.send(self, groups[2])   # 下を通れる橋が壊れたら下の面も無くなる（#49）


func _update_move_layers(cells: PackedInt32Array) -> void:
	# 戦場の初期配置と同じ分類。変更分内だけで地形・遮蔽物・足場・空白・物の費用が一致するマスをまとめる。
	var groups_at := PackedInt32Array()
	var samples := PackedInt32Array()
	if not move_ids.is_empty() and cells.size() >= 8:
		var keys := {}
		for i in cells:
			var flags := (1 if map.blocked[i] else 0) + (2 if i < map.obj_walk.size() and map.obj_walk[i] == 1 else 0) + (4 if not map.void_cells.is_empty() and map.void_cells[i] else 0)
			var weight: int = map.obj_cost[i] if i < map.obj_cost.size() else 0
			# 地形名が空なら座標から引き直すので別扱い。
			var terrain: int = _selected[i] if _terrain_ids[_selected[i]] != "" else -1 - i
			var key := Vector2i(terrain * 8 + flags, weight)
			if not keys.has(key):
				keys[key] = samples.size()
				samples.append(i)
			groups_at.append(keys[key])
	var grouped: bool = (cells.size() >= 32 or move_ids.size() >= 12) and move_ids.size() >= 3 and native.has_method(&"set_layer_group")
	# 分類ごとに同じ移動値が続く場合だけ、マス別の展開をC++側に渡す。
	var compact: bool = grouped and cells.size() >= 32 and samples.size() * 2 < cells.size() and native.has_method(&"set_layer_samples")
	var layers := []
	for k in move_ids.size():
		var d: Dictionary = move_defs[move_ids[k]]
		var walk := PackedByteArray()
		var cost := PackedInt32Array()
		var speed := PackedFloat32Array()
		var values := []
		for i in samples:
			values.append(move_cell(d, i, _terrain_ids[_selected[i]]))
		for n in (samples.size() if compact else cells.size()):
			var i := samples[n] if compact else cells[n]
			var v: Array = move_cell(d, i, _terrain_ids[_selected[i]]) if values.is_empty() else values[n if compact else groups_at[n]]
			walk.append(v[0])
			cost.append(v[1])
			speed.append(v[2])
		if grouped:
			layers.append(walk)
			layers.append(cost)
			layers.append(speed)
		else:
			native.set_layer_cells(k + 2, cells, walk, cost, speed)
	if compact:
		# 橋下など並列更新できない地図は従来順に戻す。失敗時はまだどの層も変更していない。
		if not native.set_layer_samples(cells, layers, groups_at):
			for k in move_ids.size():
				var walk := PackedByteArray()
				var cost := PackedInt32Array()
				var speed := PackedFloat32Array()
				for group in groups_at:
					walk.append(layers[k*3][group])
					cost.append(layers[k*3+1][group])
					speed.append(layers[k*3+2][group])
				native.set_layer_cells(k + 2, cells, walk, cost, speed)
	elif grouped and not native.set_layer_group(cells, layers):
		for k in move_ids.size():
			native.set_layer_cells(k + 2, cells, layers[k*3], layers[k*3+1], layers[k*3+2])


# ---------- 動き方（D-01 の 3 章） ----------
# 追加した動き方（foot・fly 以外）を C++ に登録し、兵種に動き方を設定する
# 追加できる動き方の数（#1940 で 6 → 40。C++ の途中保存の検査 battle_checkpoint.cpp と同じ数）。
const MAX_MOVE_TYPES := 40
const GUN_KEYS := 4096   # gun_delay の名前の種類の上限（#1980。C++ の CLASSIC_GUN_KEYS と同じ）


# 作品の動き方に、戦場（stage）の move_types を足す（同じ名前は戦場の物を使う。#1940）。
static func stage_move_types(p_move_types: Dictionary, stage: Dictionary) -> Dictionary:
	var extra: Variant = stage.get("move_types")
	if not extra is Dictionary or (extra as Dictionary).is_empty():
		return p_move_types
	var base: Dictionary = p_move_types.get("move_types", p_move_types) if p_move_types.get("move_types") is Dictionary else p_move_types
	var out := base.duplicate()
	var add: Dictionary = extra.get("move_types", extra) if extra.get("move_types") is Dictionary else extra
	for id in add:
		out[id] = add[id]
	return out


func _setup_moves(p_move_types: Dictionary) -> void:
	move_defs = EffectData.move_types(p_move_types)
	move_ids.clear()
	var ids: Array = move_defs.keys()
	ids.sort()
	for id in ids:
		if id == "foot" or id == "fly":
			continue
		if bool(move_defs[id]["fly"]):
			push_warning("飛ぶ動き方は fly だけです（%s は歩きとして扱います）" % id)
			continue
		if move_ids.size() >= MAX_MOVE_TYPES:
			push_warning("追加できる動き方は %d 個までです（%s は使われません）" % [MAX_MOVE_TYPES, id])
			continue
		move_ids.append(String(id))
	_send_layers()
	for ti in types.size():
		_bind_type_move(ti)


func _bind_type_move(ti: int) -> void:
	var k := move_ids.find(String(types[ti].get("move", "foot")))
	if k >= 0:
		native.set_unit_type_move(ti, k + 2)


# 追加した動き方のマスごとの通りやすさを、今の地図で作って C++ に渡す（地図を切り替えたときも呼ぶ）
func _send_layers() -> void:
	map.moves=move_defs
	map._edges.clear()
	var up:=PackedInt32Array()
	var down:=PackedInt32Array()
	for id in ["foot","fly"] + Array(move_ids):
		var limits:=map.movement_limits(id)
		up.append(limits.x)
		down.append(limits.y)
	native.set_traversal(map.borders.packed(map.width*map.height),up,down)
	var n_cells := map.width * map.height
	for k in move_ids.size():
		var d: Dictionary = move_defs[move_ids[k]]
		var walk := PackedByteArray()
		var cost := PackedInt32Array()
		var speed := PackedFloat32Array()
		walk.resize(n_cells)
		cost.resize(n_cells)
		speed.resize(n_cells)
		for i in n_cells:
			var v := move_cell(d, i, _terrain_ids[_selected[i]])
			walk[i] = v[0]
			cost[i] = v[1]
			speed[i] = v[2]
		var step := int(d["max_step"]) if int(d["max_step"]) >= 0 else int(rules.get("max_step", 6))
		native.set_move_layer(k + 2, step, walk, cost, speed)


# 動き方 d でのマス i の [入れるか(0/1), 進む重さ, 速さの倍率]
func move_cell(d: Dictionary, i: int, terrain_id: String = "") -> Array:
	if not map.void_cells.is_empty() and map.void_cells[i]: return [0,10,1.0]
	var pr := cell_props(i, terrain_id)
	if i < map.obj_walk.size() and map.obj_walk[i] == 1:
		return [1, pr[1], 1.0]   # 足場の物の上は、どの動き方でも普通に歩ける（物で決めた重さだけ効く）
	var td: Dictionary = map.terrain_defs[terrain_id] if terrain_id != "" else map.terrain_def(Vector2i(i % map.width, i / map.width))
	var enter = null
	var cmul := 1.0
	var smul := 1.0
	var rows: Array = []
	for tg in td.get("tags", []):
		rows.append(d["tags"].get(String(tg)))
	# terrains（#1940）：地形の id ごとの指定。印（tags）の後に掛ける。
	if d.get("terrains") is Dictionary:
		rows.append(d["terrains"].get(terrain_id if terrain_id != "" else String(td.get("id", ""))))
	for r in rows:
		if r == null:
			continue
		if r["enter"] == false:
			enter = false
		elif r["enter"] == true and enter != false:
			enter = true
		cmul *= float(r["cost_mul"])
		smul *= float(r["speed_mul"])
	var w: int = pr[0]
	if enter == false:
		w = 0
	elif enter == true and map.blocked[i] == 0:
		w = 1
	var base := 10.0 if bool(d.get("even", false)) else float(pr[1])
	return [w, maxi(1, roundi(base * cmul)), smul]


func _setup_rest(stage: Dictionary, unit_defs: Dictionary, p_seed: int, p_gimmicks: Array, p_effects: Dictionary = {}, p_move_types: Dictionary = {}) -> void:
	target_warnings.clear()
	_classic_ref_index.clear()
	_classic_calls.clear()
	classic_devour_flash_parts.clear()
	classic_part_looks = []
	classic_extra_looks.clear()
	classic_drop_landing_parts.clear()
	classic_native_anime_parts.clear()
	classic_ru_laser_render_parts.clear()
	_classic_summons = false
	_classic_sound_names.clear()
	_classic_sound_numbers.clear()
	_classic_line_texts.clear()
	_classic_line_numbers.clear()
	_classic_cutins.clear()
	_classic_cutin_numbers.clear()
	_classic_flash_parts = false
	classic_hit_flashes.clear()
	support_icons.clear()
	support_images = stage.get("_support_images", {})
	var direct_icons: Variant = stage.get("vt_direct_support_icons", false)
	_direct_support_icons = typeof(direct_icons) == TYPE_BOOL and direct_icons
	_gun_keys.clear()
	_death_lines = false
	_death_skill_types.clear()
	_death_skill_bad.clear()
	_retreat_lines = false
	_classic_skills = stage.get("_battle_transform_skills", {})
	# 保存した戦略を読み直しても、記録の並び順で初期照合が変わらないようにする。
	_battle_chapter_values.clear()
	var chapter_values: Variant = stage.get("_chapter_values")
	if chapter_values is Dictionary:
		var keys := PackedStringArray()
		for id: Variant in chapter_values:
			if id is String:
				keys.append(id)
		keys.sort()
		for id: String in keys:
			var value: Variant = chapter_values[id]
			if value is bool or value is int or value is String:
				_battle_chapter_values[id] = value
	# 位置が書かれていない部隊は、配置区域に自動で並べる
	Deploy.place_stage(map, stage, unit_defs)
	# 原作 0x5729C6。個人上限の初期値を決めてから、隊長・個人補正で増減する。
	# 設定を持たない既存作品には、従来の既定値と連鎖時の制限を残す。
	var minimum: Variant = rules.get("vt", {}).get("unit_summon_min") if vt_combat and rules.get("vt") is Dictionary else null
	if Growth.is_number(minimum):
		unit_defs = unit_defs.duplicate()
		for id in unit_defs:
			if not unit_defs[id] is Dictionary:
				continue
			var source: Dictionary = unit_defs[id]
			var limit := int(source.summon_max) if Growth.is_number(source.get("summon_max")) else 0
			unit_defs[id] = source.merged({"_classic_direct_limit": true,
				"summon_max": maxi(0, int(minimum) if limit == 0 else limit)}, true)
	# 原作式のリーダー・アシストスキル（#2126）：部隊ごとに隊長と部下の技を分け合う（兵種を作る前）。作品のデータは変えない。
	var shared := ClassicShare.share(stage.get("squads", []), unit_defs, _classic_skills)
	_given_lines.clear()
	if not is_same(shared.squads, stage.get("squads")):
		for i in (stage.squads as Array).size():
			var row: Variant = stage.squads[i]
			if not row is Dictionary or is_same(shared.squads[i], row):
				continue
			var troop_lines := {}
			for t in (shared.squads[i].get("troops", []) as Array).size():
				troop_lines[String(shared.squads[i].troops[t].get("type", ""))] = ClassicShare.given_lines(row, unit_defs, _classic_skills, t)
			_given_lines[i] = {"leader": String(row.get("leader", "")), "leader_lines": ClassicShare.given_lines(row, unit_defs, _classic_skills, -1),
				"troops": troop_lines}
	if not is_same(shared.squads, stage.get("squads")):
		stage = stage.duplicate()
		stage["squads"] = shared.squads
		unit_defs = shared.unit_defs
	if vt_combat:
		unit_defs = ClassicStatus.personal_bases(unit_defs)
	# 兵種
	types.clear()
	type_ids.clear()
	_learn_chains.clear()
	_learn_floor.clear()
	_learn_diff.clear()
	motion_rigs.clear()
	area_pulses_enabled = false
	var type_index := {}
	var skilled := []   # 兵種の原作式の技（#1815）：ほかの兵種を全部作ってから付ける（召喚で呼ぶ兵種を引けるように）
	for id in unit_defs:
		if typeof(unit_defs[id]) != TYPE_DICTIONARY:
			continue
		var def: Dictionary = unit_defs[id]
		if not _type_classic_list(def).is_empty():
			skilled.append(id)
			continue
		var path := String(def.get("motion", ""))
		var rig: Dictionary = def.get("_motion_preview", {})
		if rig.is_empty() and not path.is_empty():
			rig = MotionRig.load_file(path)
		type_index[id] = _add_motion_type(String(id), def, path, rig)
	# #2243 技のある兵種同士が互いを呼ぶ場合もある。先に全員の型番号を決めてから
	# add / add2 を解決する。技と型は従来の順に登録し、候補から後ろの兵種を落とさない。
	var pending_skills: Array[Dictionary] = []
	var pending_profiles := {}
	for id in skilled:
		var def: Dictionary = unit_defs[id]
		var path := String(def.get("motion", ""))
		var rig: Dictionary = def.get("_motion_preview", {})
		if rig.is_empty() and not path.is_empty():
			rig = MotionRig.load_file(path)
		var profiles := PackedInt32Array()
		for entry: Dictionary in _type_classic_list(def):
			if not profiles.is_empty() and not native.has_method(&"set_unit_type_classic_alternates"):
				break
			var number := _add_motion_type(String(id), def, path, rig, entry.skill, type_index,
					{"classic": entry.classic, "defer_classic": true})
			if profiles.is_empty():
				type_index[id] = number
			profiles.append(number)
			pending_skills.append({"number": number, "label": String(entry.skill.name), "classic": entry.classic})
		if profiles.size() > 1:
			pending_profiles[id] = profiles.slice(1)
	for row: Dictionary in pending_skills:
		_register_classic_skill(row.number, row.label, row.classic, type_index)
	for id in pending_profiles:
		if not _classic_call(&"set_unit_type_classic_alternates", [type_index[id], pending_profiles[id]]):
			_target_warn("兵種 %s のほかの技（classic_skills）を登録できませんでした。1つ目の技だけで戦います。" % id)
	# 覚える技（#2672）のある兵種は、覚えた後の型もここで作る（型の番号が開始時に決まり、途中保存がそのまま読める）。
	for id in unit_defs:
		if unit_defs[id] is Dictionary and unit_defs[id].has("learn") and type_index.has(id):
			_add_learn_chain(type_index[id], String(id), unit_defs[id], type_index)
	var catalog := EffectData.effects_v2(p_effects)
	_late_types.clear()
	_late_keys.clear()
	_late_base = 0
	_late_base_keys.clear()
	unit_skills.clear()
	_late_warned = false
	_late_source = {"unit_defs": unit_defs, "type_index": type_index, "catalog": catalog,
		"skills": stage.get("_battle_transform_skills", {})}
	var leader_types := _leader_motion_types(stage["squads"], unit_defs, type_index, catalog)
	_death_grants = TestDeathGrants.prepare(self, stage, leader_types)
	# 編成テストの戦死時付与は、覚えた後の型になった隊長にも効く。
	for kind: int in _death_grants.keys():
		for row: Array in _learn_chains.get(kind, []):
			_death_grants[row[1]] = _death_grants[kind]
	var status_troops := _status_troop_types(stage["squads"], unit_defs, type_index)
	stage_events = EventRunner.new()
	stage_events.setup(self, stage.get("events", []))
	var programs := p_gimmicks.duplicate()
	for switched: Array in stage_events.gimmick_files.values():
		programs.append_array(switched)
	var skills: Dictionary = stage.get("_battle_transform_skills", {})
	_register_awakenings(programs, stage, skills, unit_defs, type_index, catalog)
	_register_scripted_skills(programs, stage, leader_types, skills, unit_defs, type_index, catalog)
	_setup_effects(catalog)
	# 新方式：状態異常の効果の番号は効果の登録の後でないと決まらないので、表を入れ直す（§5、段階④）。
	if vt_combat and native.has_method(&"set_vt_rules"):
		native.set_vt_rules(_vt_native_rules())
	_setup_skill_cast_lua()
	_setup_skill_hit_lua()
	_target_by_script = _hit_lua_selects() or _gimmick_trigger_selects(programs)
	_target_person_numbers = _target_persons_of(stage)
	_register_target_select()
	_setup_target_pick_lua()
	_setup_moves(stage_move_types(p_move_types, stage))
	_add_zones()
	structures = Structures.new()
	structures.sim = self
	# 地図の物の持ち主は「1 = 守り側」の約束。戦略で守り側が青（0）のときは入れ替える
	_attack_team = int(stage.get("_attack_team", 0))
	_scripted_winner = -1
	structures.swap_teams = _attack_team == 1
	structures.configure_fortification(stage.get("_defender_fortification_percent", 100))
	structures.add_types(map, types, type_ids)
	homing_splash_enabled = native.has_method("get_homing_impact_splashes") and types.any(
		func(def: Dictionary) -> bool: return def.has("homing_shot") and def.has("impact_splash"))
	_read_area_impacts = native.has_method("get_area_impacts") and (homing_splash_enabled or types.any(
		func(def: Dictionary) -> bool: return def.has("area_burst") or def.has("ground_field")))
	_read_summon_sources = native.has_method("get_summon_sources") and (_classic_summons or types.any(
		func(def: Dictionary) -> bool: return def.has("summon_wave")))
	_summon_due = types.any(func(def: Dictionary) -> bool: return def.has("summon_options"))
	# 部隊
	native.begin(p_seed)
	_talk.setup(types, rules, p_seed)
	_enable_defeated_skills(programs)
	stage_squad_ids.resize(stage["squads"].size())
	stage_squad_ids.fill(-1)
	objectives = BattleObjectives.clean(stage.get(BattleObjectives.RULE_FIELD))
	# 始めの天気（#1558）：戦闘の設定（戦略の戦闘は strategy_battle.gd が決めた weather）、無ければ地図の天気。
	#   地形の Lua（terrain_lua.gd）と同じ決め方。空は晴れ（clear）。
	weather = BattleWeather.new()
	var weather_id := String(stage.get("weather", map.weather))
	sunny_sky = weather_id == BattleWeather.CLEAR
	weather.setup(weather_id)
	field_light = str(stage.get("initial_light","day"))
	fog_density = clampf(float(stage.get("fog_density",1.0)),0.,2.)
	season = String(stage.get("season", map.season))   # 物の季節の見た目（定義の looks）に使う
	_sunny_start = sunny_sky
	_weather_start = weather.to_dict()
	_objective_marks.clear()
	for mark_i in stage["squads"].size():
		var mark: Variant = stage["squads"][mark_i].get("mark")
		if mark is String and not mark.is_empty() and not _objective_marks.has(mark):
			_objective_marks[mark] = mark_i
	_battle_person_slots.clear()
	var owners: Array = stage.get("_owners", [])
	_setup_person_snapshot(stage, owners)
	_setup_copy_sources(stage, owners)
	_reserves.clear()
	_arrived_reserves.clear()
	_reserve_growth.clear()
	_unit_stat_growth.clear()
	_unit_levels.clear()
	scripted_squad_holds.clear()
	player_locked_squads.clear()
	var requested: Dictionary = GimmickRunner.reserve_requests(p_gimmicks, map.areas) if native.has_method("deploy_reserve") else {}
	# 成長の決まり（戦略から来たときは作品の決まり、それ以外は rules.json の既定）。
	var saved_growth: Variant = stage.get("_growth_rules")
	var growth_rules: Dictionary = Growth.rules_with(saved_growth) if saved_growth is Dictionary else Growth.default_rules()
	_classic_growth_rules = growth_rules
	_classic_leader_levels = stage["squads"].map(func(row: Dictionary) -> Variant: return row.get("leader_level", 1))
	_growth_rules_all = growth_rules
	_squad_leader_levels.clear()
	summons.clear()
	# ⑨ forever の戦闘の前までの数え（段階 S6b、#1779）。戦略の戦闘だけが渡す。
	summons.setup_forever(stage.get("_summon_forever"))
	growth = null
	if stage.get("_growth_on", false) == true:
		growth = BattleGrowth.new()
		growth.setup(growth_rules)
	# 動き方の型（#1813）：知らない名前は警告して ex で動かす。
	for problem: String in MoveStyles.stage_problems(stage, unit_defs):
		push_warning(problem)
	var counts := {}
	if not requested.is_empty():
		for i in stage.squads.size():
			var id := _stage_person(owners, stage.squads[i], i)
			counts[id] = int(counts.get(id, 0)) + 1
	for squad_i in stage["squads"].size():
		var s: Dictionary = stage["squads"][squad_i]
		if not map.void_cells.is_empty() and map.nearest_land(Vector2i(int(s.x),int(s.y)),"fly").x<0: continue
		var person := _stage_person(owners, s, squad_i)
		var troops := PackedInt32Array()
		# 兵1人ずつの [兵種の定義, レベル, 伸ばした分, 経験値, 兵種ID]（troops と同じ並び。ranks が無ければ Lv1・伸ばし無し）。
		var troop_growth: Array = []
		for tr in s["troops"]:
			var tr_type: int = type_index[String(tr["type"])]
			var tr_def: Dictionary = unit_defs.get(String(tr["type"]), types[tr_type])
			tr_type = int(status_troops[squad_i].get(String(tr["type"]), tr_type))   # 能力を上げる技を当てた写し（#1584）
			var ranks := Growth.normalize_ranks(tr.get("ranks"), int(tr["count"]), Growth.level_cap(tr_def, growth_rules))
			for i in int(tr["count"]):
				troops.append(_learned_kind(tr_type, int(ranks[i][0])))
				troop_growth.append([tr_def, int(ranks[i][0]), Growth.rank_bonus(ranks[i]), ranks[i][1], String(tr["type"])])
		var facing_vector := Vector2(float(s.facing[0]), float(s.facing[1]))
		# 隊長のレベル分は装備・本人の補正を入れる前の兵種で求める（補正は Equipment.apply で兵種へ入るので二重に足さない）。
		var leader_def: Dictionary = unit_defs.get(String(s.get("leader", "")), types[leader_types[squad_i]])
		var leader_kind := _learned_kind(leader_types[squad_i], ClassicShare._level(s.get("leader_level"), leader_def))
		var growth_row := {"squad": s, "leader_def": leader_def, "troops": troop_growth, "rules": growth_rules, "person": person,
			"base_troop": String(s.get("_base_troop", ""))}
		# 動き方の型（#1813）：部隊の欄 > 隊長の兵種の欄 > 戦闘の欄 > "ex"。
		var move_style := MoveStyles.resolve(s, leader_def, stage)
		var keep_form := MoveStyles.keep_form(s, leader_def, stage)
		if requested.has(person) and counts[person] == 1:
			unit_skills.deploy_person(self, person, -1, _person_start_skill(person, s), _leader_passives(s))
			_reserves[person] = {"slot": squad_i, "team": int(s.team), "leader": leader_kind,
				"troops": troops, "facing": facing_vector, "form": int(s.get("formation", "") == "line"),
				"hold": bool(s.get("hold", false)), "move_style": move_style, "keep_form": keep_form}
			_reserve_growth[person] = growth_row
			continue
		var sid: int = native.add_squad(int(s.team), leader_kind, Vector2(float(s.x), float(s.y)), facing_vector)
		stage_squad_ids[squad_i] = sid
		_keep_learn_floor(sid, s, leader_def)
		_record_person(person, sid)
		if String(s.get("formation", "")) == "line":
			native.set_squad_formation(sid, 1)
		if bool(s.get("hold", false)):
			native.set_squad_hold(sid, true)
		_set_move_style(sid, move_style, keep_form)
		native.add_troops(sid, troops)
		var level_value: Variant = s.get("leader_level", 1)
		_squad_leader_levels[sid] = int(level_value) if Growth.is_number(level_value) else 1
		_apply_squad_growth(sid, growth_row)
		_register_growth(sid, growth_row)
	structures.add_units(map)
	native.finish_setup()
	_initial_squad_count = native.squad_count()
	send_gates()
	ObjectShots.send(self)
	ObjectUnder.send(self)   # 橋の上と下の足場（#49）
	gimmicks = GimmickRunner.new()
	gimmicks.setup(self, p_gimmicks)
	# 配置開始時に全件を受け取る。途中に召喚された部隊は末尾へ足す。
	_sync_unit_info(0, native.unit_count())
	squad_members.clear()
	_sync_squad_members(0, native.squad_count())
	order_log.clear()
	for t in 2:
		native.set_auto_team(t, auto_teams[t])
	_pull()
	_hook_cast_on = false
	_hook_native_warned = false
	_hook_native_cursor = 0
	_apply_passive_statuses(range(n))
	structures.link_units()
	ObjectShots.send_owners(self)   # 止められた弾が当たる耐久物（番号が決まった後に送る。#3117 の続き）
	siege.setup(self, stage)
	_timers = BattleTimers.new()
	_hooks = BattleHooks.new()
	_hook_native_flags()
	_deploy_person_skills(stage, owners)
	_hook_damage.clear()
	_hook_levelups.clear()
	_hook_warned_carry = false
	_hook_prev.clear()
	_hook_state_tick = -10
	_hook_state_seq = 0
	_hook_warned_touch = false
	_hook_warned_areas.clear()
	_battle_events.clear()
	_battle_event_fresh.clear()
	_battle_event_new.clear()
	_battle_event_seq = 0
	_battle_event_warned_wait = false
	_battle_event_warned_full = false
	_skill_seals = {}
	_native_seal_hp = native.has_method("set_unit_skill_sealed") and native.has_method("adjust_unit_hp")
	_seal_hp_warned = false
	_setup_rewind()
	_setup_objectives()
	_hook_rebaseline()
	# 戦闘の AI の台本（#2438）：部隊・人材・技の係がそろってから読む。本文を動かすのは最初の刻みの前。
	ai_scripts = BattleAiScript.new()
	ai_scripts.setup(self, stage)


# 出撃した部隊の隊長と兵へ、レベルの能力（レベル L の能力 − 基本値）と兵ごとの伸ばした分を戦闘の計算に渡す。
#   隊長は squad.leader_level と人材の上書き（leader_growth）、兵は ranks のレベルと3つ目の伸ばした分を使う。
#   加算が全部 0 の者には呼ばない（Lv1・伸ばし無しなら従来の戦闘と同じ）。
func _apply_squad_growth(sid: int, row: Dictionary) -> void:
	if row.is_empty() or not native.has_method("set_unit_growth"):
		return
	var members: PackedInt32Array = native.get_squad_members(sid)
	if members.is_empty():
		return
	var squad: Dictionary = row.squad
	var rules: Dictionary = row.rules
	var personal: Variant = squad.get("leader_growth", {})
	var leader_level: Variant = squad.get("leader_level", 1)
	_set_unit_growth(members[0], row.leader_def, int(leader_level) if Growth.is_number(leader_level) else 1,
		personal if personal is Dictionary else {}, rules, {})
	var troops: Array = row.troops
	for i in mini(troops.size(), members.size() - 1):
		_set_unit_growth(members[i + 1], troops[i][0], int(troops[i][1]), {}, rules, troops[i][2])


# 原作式の技で呼ばれたユニット（#1583）に強さを入れる：レベル＝呼び手のレベル × summon_level %（四捨五入、1 以上）。
func _grow_classic_summons(first: int) -> void:
	if not native.has_method("get_classic_summon_levels"):
		return
	var levels: PackedFloat32Array = native.get_classic_summon_levels()
	for unit in range(first, mini(n, levels.size())):
		var caller := summon_sources[unit] if unit < summon_sources.size() else -1
		if levels[unit] < 0.0 or caller < 0:
			continue
		var level := maxi(1, floori(float(_unit_level(caller)) * levels[unit] / 100.0 + 0.5))
		_set_unit_growth(unit, types[utype[unit]], level, {}, _classic_growth_rules, {})
	if not _learn_chains.is_empty():
		for unit in range(first, n):
			_refresh_learned(unit)
	# _pull は召喚直後、成長前の最大体力を記録する。続く召喚がない場合も
	# その刻みから現在値と上限が一致するよう、全員への加算後に一度だけ同期する。
	hp = native.get_hp()
	max_hp = native.get_max_hp()


# ユニットのレベル（成長のある戦闘はその値、無ければ強さを入れたときのレベル、部隊の leader_level、不明は 1）。
func _unit_level(unit: int) -> int:
	if growth != null and growth.has(unit):
		return growth.level_of(unit)
	# 強さを入れたときのレベル（兵・原作式の技で呼ばれたユニット）。呼ばれたユニットがさらに呼ぶときに使う。
	if _unit_levels.has(unit):
		return int(_unit_levels[unit])
	for i in stage_squad_ids.size():
		var sid: int = stage_squad_ids[i]
		if sid >= 0 and sid < squad_leader.size() and squad_leader[sid] == unit:
			var level: Variant = _classic_leader_levels[i] if i < _classic_leader_levels.size() else 1
			return int(level) if Growth.is_number(level) else 1
	return 1


# 1体ぶんの加算（レベル分＋伸ばした分）を求めて渡す。全部 0 なら何もしない。
func _set_unit_growth(unit: int, def: Dictionary, level: int, personal: Dictionary, rules: Dictionary, extra: Dictionary) -> void:
	_unit_levels[unit] = level
	var bonus := Growth.stat_bonus(def, level, personal, rules)
	for stat: String in Growth.STATS:
		bonus[stat] = float(bonus[stat]) + float(extra.get(stat, 0.0))
	if not Growth.is_zero_bonus(bonus):
		native.set_unit_growth(unit, bonus.hp, bonus.atk, bonus.def, bonus.speed)
		_unit_stat_growth[unit] = bonus


# 戦闘中の経験値を数える部隊として登録する（成長が無効な戦闘では何もしない）。
func _register_growth(sid: int, row: Dictionary) -> void:
	if growth != null and not row.is_empty():
		growth.add_squad(sid, native.get_squad_members(sid), row, String(row.get("person", "")))


# レベルが上がったユニットへ、新しいレベルの能力の加算を入れ直す（倒れた者には入れない）。
#   C++ の set_unit_growth は置き換えで、最大体力が増えた分だけ体力も増える。
func _apply_level_ups(raised: Array) -> void:
	if raised.is_empty():
		return
	for unit: int in raised:
		var info: Dictionary = growth.units[unit]
		if unit < alive.size() and alive[unit] == 1 and native.has_method("set_unit_growth"):
			_set_unit_growth(unit, info.def, int(info.level), info.personal, growth.rules, info.extra)
		_refresh_learned(unit)
	for row: Array in growth.level_ups:
		if _hooks_collecting() and _hook_levelups.size() < BattleHooks.CARRY_LIMIT:
			_hook_levelups.append([int(row[0]), int(row[1])])
		events.append({"type": "level_up", "id": int(row[0]), "level": int(row[1])})
		# 表示側（main.gd）が「Lv UP」を出すための知らせ。転職の条件に届いていれば印も出す。
		view_events.append({"type": "level_up", "id": int(row[0]), "level": int(row[1]),
			"can_change": not growth.can_change(int(row[0])).is_empty()})
	max_hp = native.get_max_hp()
	hp = native.get_hp()


# 決着した側（時間切れは守り側の勝ち）。決着していなければ -1。
func growth_win_team() -> int:
	if winner == 0 or winner == 1:
		return winner
	if winner == BattleTime.TIMEOUT_WINNER:
		return 1 - _attack_team
	return -1


# 決着時の勝利分を入れる（何度呼んでも1回だけ）。
func finish_growth() -> void:
	if growth == null or winner == -1 or growth.finished:
		return
	_apply_level_ups(growth.finish(growth_win_team(), self))


# 出撃した人材の技の形を覚え、人材の常に効く技（battle_passives → leader_passives）を隊長へ付ける（段階 S6 §5.3）。
func _deploy_person_skills(stage: Dictionary, owners: Array) -> void:
	for squad_i in mini(stage["squads"].size(), stage_squad_ids.size()):
		var sid: int = stage_squad_ids[squad_i]
		if sid < 0 or sid >= squad_members.size() or squad_members[sid].is_empty():
			continue
		var s: Dictionary = stage["squads"][squad_i]
		var person := _stage_person(owners, s, squad_i)
		if not person.is_empty() and _battle_person_slots.has(person):
			unit_skills.deploy_person(self, person, squad_members[sid][0], _person_start_skill(person, s), _leader_passives(s))


# 人材の戦略の battle_skill（写しの一覧にあればその値。戦闘で使えない技でも、ずっと残る変更の元に残す）。
func _person_start_skill(person: String, squad: Dictionary) -> String:
	var row: Variant = _person_snapshot_by_id.get(person)
	if row is Dictionary and row.get("battle_skill") is String:
		return String(row.battle_skill)
	return String(squad.get("leader_skill_id", ""))


func _leader_passives(squad: Dictionary) -> Array:
	var value: Variant = squad.get("leader_passives", [])
	return (value as Array).filter(func(id: Variant) -> bool: return id is String) if value is Array else []


# 本人の人材のずっと残る技の変更（戦闘の後の形）。無ければ空。倒れた人材にも返す（§15-3）。
func returning_skill_change(person: String) -> Dictionary:
	return (unit_skills.permanent.get(person, {}) as Dictionary).duplicate(true)


func _stage_person(owners: Array, squad: Dictionary, slot: int) -> String:
	var person := String(owners[slot]) if slot < owners.size() else ""
	return person if not person.is_empty() else String(squad.get("leader_person", ""))


func _record_person(person: String, squad: int) -> void:
	if not person.is_empty():
		var slots: Array = _battle_person_slots.get_or_add(person, [])
		slots.append(squad)
		_mark_person_unit(person, squad)
		var members: PackedInt32Array = native.get_squad_members(squad)
		if not members.is_empty():
			_person_origin_units[members[0]] = person
			if native.has_method("set_unit_origin"):
				native.set_unit_origin(members[0], origin_number(person))


func deploy_reserve(person: String, destination: Vector2) -> void:
	if not _reserves.has(person) or _arrived_reserves.has(person):
		return
	var row: Dictionary = _reserves[person]
	var squad: int = native.deploy_reserve(row.team, row.leader, destination, row.facing, row.troops, row.form, row.hold)
	if squad >= 0:
		_set_move_style(squad, int(row.get("move_style", 0)), bool(row.get("keep_form", false)))
		var growth_row: Dictionary = _reserve_growth.get(person, {})
		if not growth_row.is_empty():
			_keep_learn_floor(squad, growth_row.squad, growth_row.leader_def)
		_apply_squad_growth(squad, growth_row)
		_register_growth(squad, _reserve_growth.get(person, {}))
		_arrived_reserves[person] = squad
		stage_squad_ids[row.slot] = squad
		_record_person(person, squad)
		_pull()
		_apply_passive_statuses(Array(native.get_squad_members(squad)))
		unit_skills.grant_start(self, person, squad_members[squad][0] if squad < squad_members.size() and not squad_members[squad].is_empty() else -1)


# 部隊の動き方の型（#1813）を C++ に渡す。ex で keep_form も無ければ何もしない（今の戦闘と同じ呼び出しのまま）。
func _set_move_style(squad: int, style: int, keep_form: bool) -> void:
	if (style != 0 or keep_form) and native.has_method("set_squad_move_style"):
		native.set_squad_move_style(squad, style, keep_form)


func pending_reserve(person: String) -> bool:
	return _reserves.has(person) and not _arrived_reserves.has(person)


func _effect_bit(name: String) -> int:
	var i := effect_names.find(name)
	if i < 0:
		effect_names.append(name)
		i = effect_names.size() - 1
	return i


# 毎刻み変わらない情報は、戦闘開始時とユニットが増えたときに受け取る。
func _sync_unit_info(first: int, count: int) -> void:
	n = count
	var info: PackedInt32Array = native.get_unit_info()
	team.resize(n)
	utype.resize(n)
	squad_of.resize(n)
	radius.resize(n)
	fly.resize(n)
	for i in range(first, n):
		team[i] = info[i * 3]
		utype[i] = info[i * 3 + 1]
		squad_of[i] = info[i * 3 + 2]
		var t: Dictionary = types[utype[i]]
		radius[i] = float(t["radius"])
		fly[i] = 1 if String(t["move"]) == "fly" else 0
	max_hp = native.get_max_hp()
	if _read_summon_sources:
		summon_sources = native.get_summon_sources()
	else:
		summon_sources.resize(n)
		summon_sources.fill(-1)


# 召喚は既存部隊の隊列へ入れず、新しい一時部隊を残りの後へ登録する。
func _sync_squad_members(first: int, count: int) -> void:
	squad_n = count
	for s in range(first, squad_n):
		squad_members.append(native.get_squad_members(s))


# C++ から最新の状態を受け取る
func _pull() -> void:
	native_tick = native.get_tick()
	tick = native_tick + _rewound_ticks
	winner = native.get_winner()
	pos = native.get_positions()
	if pos.size() > n:
		_sync_unit_info(n, pos.size())
		_sync_squad_members(squad_n, native.squad_count())
	facing = native.get_facings()
	hp = native.get_hp()
	alive = native.get_alive()
	eff = native.get_effects()
	var st: PackedInt32Array = native.get_squad_state()
	squad_alive.resize(squad_n)
	squad_leader.resize(squad_n)
	squad_order.resize(squad_n)
	squad_team.resize(squad_n)
	for s in squad_n:
		squad_alive[s] = st[s * 4]
		squad_leader[s] = st[s * 4 + 1]
		squad_order[s] = st[s * 4 + 2]
		squad_team[s] = st[s * 4 + 3]
	squad_goal = native.get_squad_goals()


# ギミックの開始条件の読み取り（#1762 段階Q5、LUA-QUERY-FUNCTIONS §7）。読むだけで、乱数は渡さない。
#   人材（find_persons・person_get・person_units）・残り秒・ユニットの体力・生死・陣営・距離。知らない名前は nil。
#   #1792：技の Lua と同じ unit_*（隊長か・建物か・人材・元の人材・写しか・兵種・位置・状態・能力）と select_units。
func battle_query_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
	var name := String(what)
	match name:
		"person_filter", "person_sort", "person_get", "person_warn", "person_units", "battle_time_left":
			return _person_query_read(name, extra)
		"unit_hp", "unit_max_hp", "unit_alive", "unit_side", "unit_distance", "unit_distance_to",\
				"unit_is_leader", "unit_is_building", "unit_person", "unit_origin", "unit_is_copy", "unit_type",\
				"unit_pos", "unit_has_status", "unit_stat", "unit_stat_consti", "unit_stat_custom":
			# #1792：技の Lua と同じ unit_* を読む（_unit_read。読むだけ）。
			if not Growth.is_number(unit_value) or int(unit_value) < 0 or int(unit_value) >= n:
				return false if name == "unit_alive" else null
			return _unit_read(name, int(unit_value), extra)
		# 対象選び（#1792）。乱数を引かない形だけ。誤りは文で返す。
		"select_units":
			return _gimmick_select_units(extra)
		# 天気（#1558）：いまの種類の id と、強さ 0〜1。表示の雨粒ではなく計算側の状態を読む。
		"battle_weather":
			return weather.kind
		"weather_strength":
			return weather.strength
	return null


# 戦闘中に天気を変える（#1558）。いまの種類・強さから seconds 秒かけて id へ移る（0 秒ならすぐ）。
#   移り変わりの途中で呼び直しても、その時点の値から続ける。空の id は晴れ。
#   いまは台本や技からは呼ばない（技・Lua・ギミックの命令から変えるのは後続の項目）。
func change_weather(id: String, seconds: float) -> bool:
	if not id.strip_edges().is_empty() and not BattleWeather.valid_id(id):
		return false
	if not is_finite(seconds) or seconds < 0.0:
		return false
	sunny_sky = id == BattleWeather.CLEAR
	weather.change(id, int(round(seconds * rate())))
	return true


# 晴れのまま一度も変えていないか（途中保存に天気の欄を書かなくてよいか）。
func _weather_plain_clear() -> bool:
	return weather.kind == BattleWeather.CLEAR and weather.target == BattleWeather.CLEAR \
		and weather.from_kind == BattleWeather.CLEAR and weather.to_tick == 0 and _weather_start.get("kind") == BattleWeather.CLEAR


# 部隊長が昇格しても、出撃時に先頭だった本人を判定する。
func battle_person_state(id: String) -> String:
	var state := "absent"
	for squad: int in _battle_person_slots.get(id, []):
		if squad >= squad_members.size() or squad_members[squad].is_empty():
			continue
		var unit: int = squad_members[squad][0]
		if unit < 0 or unit >= alive.size():
			continue
		if alive[unit] != 0:
			return "alive"
		if hp[unit] > 0 and not squad_withdrawal(squad).is_empty():
			state = "withdrawn"
		else:
			state = "defeated"
	return state


# 元の人材本人の戦闘用ボーン素材を返す。戦闘不能後の後任隊長は参照しない。
func battle_person_motion(id: String) -> Dictionary:
	var unit := _person_unit(id)
	return motion_rigs.get(utype[unit], {}) if unit >= 0 and unit < utype.size() else {}


# 本人が倒れていても、元の出撃枠の生存兵には撤退を指示できる。
func withdraw_person_squad(person: String) -> void:
	var squads: Array = _battle_person_slots.get(person, [])
	if squads.size() != 1:
		return
	if not native.has_method("withdraw_squad"):
		push_warning("この戦闘ライブラリでは部隊を撤退させられません。")
		return
	var squad: int = squads[0]
	if native.withdraw_squad(squad):
		squad_alive[squad] = 0
		for unit: int in squad_members[squad]:
			alive[unit] = 0


# 戦闘不能と区別して、元の隊長の生存と帰還できる兵数を読む。
func squad_withdrawal(squad: int) -> PackedInt32Array:
	return native.get_squad_withdrawal(squad) if native.has_method("get_squad_withdrawal") else PackedInt32Array()


# 台本の命令は戦闘の刻みに発行する。プレイヤーの操作履歴には加えない。
func march_person(id: String, destination: Vector2) -> void:
	var squads: Array = _battle_person_slots.get(id, [])
	if squads.size() != 1 or battle_person_state(id) != "alive":
		return
	native.order_move(squads[0], destination)


# 待機を始めるときだけ、それまでの移動・攻撃・追従を解除する。
func set_person_hold(person: String, on: bool) -> void:
	var squads: Array = _battle_person_slots.get(person, [])
	if squads.size() != 1 or battle_person_state(person) != "alive":
		return
	var squad: int = squads[0]
	if on:
		native.release_squad(squad)
		siege.plans.erase(squad)
		scripted_squad_holds[squad] = true
	else:
		scripted_squad_holds.erase(squad)
	native.set_squad_hold(squad, on)


# 出撃時の人材IDで部隊を指定する。隊長が交代した後も同じ部隊に操作権を戻せる。
func set_person_control(person: String, allow: bool) -> void:
	var squads: Array = _battle_person_slots.get(person, [])
	if squads.size() != 1:
		return
	var squad: int = squads[0]
	if squad >= squad_alive.size() or squad_alive[squad] == 0:
		return
	if allow:
		player_locked_squads.erase(squad)
	else:
		player_locked_squads[squad] = true


# 追従は本人同士を指定し、攻撃命令と区別する。
func follow_person(person: String, target: String) -> void:
	if not native.has_method("order_follow"):
		push_warning("この戦闘ライブラリでは部隊を追従させられません。")
		return
	native.order_follow(_living_person_unit(person), _living_person_unit(target))


# 作者の追従を解除し、別の移動命令は維持する。
func stop_following_person(person: String) -> void:
	if native.has_method("stop_follow"):
		native.stop_follow(_person_unit(person))


# 指名は出撃枠の本人を使う。欠場・重複・戦闘不能なら代わりの隊長を使わない。
func _person_unit(id: String) -> int:
	var squads: Array = _battle_person_slots.get(id, [])
	if squads.size() != 1:
		return -1
	var members: PackedInt32Array = squad_members[squads[0]]
	return members[0] if not members.is_empty() else -1


func _living_person_unit(id: String) -> int:
	var unit := _person_unit(id)
	return unit if unit >= 0 and alive[unit] != 0 else -1


# 条件Luaでは、部隊の中心や後任隊長ではなく生存している本人を見る。
func battle_person_in_area(person: String, area: String) -> bool:
	var unit := _living_person_unit(person)
	var bounds: Rect2i = map.areas.get(area, Rect2i())
	return unit >= 0 and bounds.has_point(Vector2i(pos[unit].floor()))


# 勝ち条件を調べて、成立したものがあれば決着する（BATTLE-OBJECTIVES-2 §2.5）。
#   take・hold の進みは成立の有無に関わらず全部数える。同じ刻みに成立したものの勝つ側がすべて同じならその側、
#   攻め側の勝ちと守り側の勝ちが混ざったら守り側の勝ち（相打ちは守り側）。
func _check_objectives() -> void:
	_count_objective_zones()
	var first_attack := -1
	var first_defend := -1
	for i in objectives.size():
		var entry: Dictionary = objectives[i]
		if not _objective_met(i, entry):
			continue
		if entry.winner == "attack":
			if first_attack < 0:
				first_attack = i
		elif first_defend < 0:
			first_defend = i
	var chosen := first_defend if first_defend >= 0 else first_attack
	if chosen < 0 or not native.has_method("resolve_battle"):
		return
	var side: String = objectives[chosen].winner
	objective_result = {"index": chosen, "kind": String(objectives[chosen].kind)}
	native.resolve_battle(_attack_team if side == "attack" else 1 - _attack_team)
	_pull()


# 条件 i が今の刻みで成立しているか。take・hold は進み（_count_objective_zones で数えた後）で決める。
func _objective_met(i: int, entry: Dictionary) -> bool:
	match String(entry.kind):
		"defeat":
			return _objective_defeated(entry)
		"destroy":
			return _objective_destroyed(i)
		"take", "hold":
			var target: Dictionary = _objective_targets[i] if i < _objective_targets.size() else {}
			return not target.is_empty() and _objective_progress[i] >= int(target.need)
	return false


# 倒す相手：人材は出撃した本人、目印は戦闘設定の部隊の元の隊長。出撃していない・撤退しただけなら成立しない。
func _objective_defeated(entry: Dictionary) -> bool:
	if entry.has("person"):
		return battle_person_state(String(entry.person)) == "defeated"
	var index: int = _objective_marks.get(String(entry.get("mark", "")), -1)
	if index < 0 or index >= stage_squad_ids.size() or stage_squad_ids[index] < 0:
		return false
	var members: PackedInt32Array = squad_members[stage_squad_ids[index]]
	return not members.is_empty() and alive[members[0]] == 0


# 壊す物：耐久物は状態が broken、景観物は体力が 0 以下で成立。誰が壊しても成立する。
func _objective_destroyed(i: int) -> bool:
	var target: Dictionary = _objective_targets[i] if i < _objective_targets.size() else {}
	if target.is_empty():
		return false
	var rows: Array = structures.list if target.list == "structures" else scenery.list
	var k: int = target.k
	if k >= rows.size() or not is_same(rows[k].ob, target.ob):
		# 途中保存の読み込みなどで並びが変わったときは、同じ物を探し直す。
		k = _objective_row(rows, target.ob)
		if k < 0:
			return false
		target.k = k
	if target.list == "structures":
		return String(rows[k].state) == "broken"
	return float(rows[k].hp) <= 0.0


# 物の辞書そのものを持つ耐久物・景観物の並びの番号。無ければ -1。
static func _objective_row(rows: Array, ob: Dictionary) -> int:
	for k in rows.size():
		if is_same(rows[k].ob, ob):
			return k
	return -1


# take・hold の範囲にいるユニットを1回だけなめて数え、条件ごとの進みを更新する（§2.4）。
#   取る側だけ → 1刻み進む、両方 → 止まる、取る側がいない → 0 に戻る。
#   数えるのは生きている陣営 0・1 のユニットで、耐久物のユニットは除く。
func _count_objective_zones() -> void:
	if _objective_zone_count == 0:
		return
	var counts := PackedInt32Array()
	counts.resize(MAX_OBJECTIVE_BITS * 2)
	var width: int = map.width
	var height: int = map.height
	# 1刻みに2000体を見るので、配列は手元の変数で読む（メンバーを毎回引くより速い）。
	var living := alive
	var teams := team
	var places := pos
	var cells := _objective_cells
	var fixed := _objective_fixed
	var fixed_size := fixed.size()
	for u in n:
		if living[u] == 0:
			continue
		var side: int = teams[u]
		if side < 0 or side > 1 or (u < fixed_size and fixed[u] != 0):
			continue
		var p: Vector2 = places[u]
		if p.x < 0.0 or p.y < 0.0:
			continue
		var cx := int(p.x)
		var cy := int(p.y)
		if cx >= width or cy >= height:
			continue
		var bits: int = cells[cy * width + cx]
		while bits != 0:
			var low := bits & -bits
			counts[OBJECTIVE_BIT_OF[low % 37] * 2 + side] += 1
			bits ^= low
	for i in objectives.size():
		var target: Dictionary = _objective_targets[i]
		if not target.has("bit"):
			continue
		var bit: int = target.bit
		var own := counts[bit * 2 + int(target.side)]
		var other := counts[bit * 2 + 1 - int(target.side)]
		if own == 0:
			_objective_progress[i] = 0
		elif other == 0:
			_objective_progress[i] = mini(_objective_progress[i] + 1, int(target.need))
		# 両方いるときは止まる


# 戦闘の開始時：進みを 0 にし、名前を地図に結び付け、存在しない名前を1回だけ警告する（§3.3）。
func _setup_objectives() -> void:
	objective_result = {}
	objective_warnings = PackedStringArray()
	_bind_objectives()
	for i in objectives.size():
		var text := _objective_warning(i, objectives[i])
		if not text.is_empty() and not objective_warnings.has(text):
			objective_warnings.append(text)
			push_warning(text)


# 条件 i の名前が見つからないときの文。見つかれば空。人材IDの欠場は警告しない。
func _objective_warning(i: int, entry: Dictionary) -> String:
	var head := "勝ち条件 %d 番目：" % (i + 1)
	var tail := "（この条件は成立しません）"
	match String(entry.kind):
		"defeat":
			if entry.has("mark") and not _objective_marks.has(String(entry.mark)):
				return head + "部隊に目印「%s」がありません" % entry.mark + tail
		"destroy":
			var ob := map.object_by_event_name(String(entry.object))
			if ob.is_empty():
				return head + "地図に物「%s」がありません" % entry.object + tail
			if not (ob.def as Dictionary).has("hp"):
				return head + "物「%s」には耐久がありません" % entry.object + tail
		"take":
			if entry.has("object") and map.object_by_event_name(String(entry.object)).is_empty():
				return head + "地図に物「%s」がありません" % entry.object + tail
			if entry.has("point") and not map.points.has(String(entry.point)):
				return head + "地図に地点「%s」がありません" % entry.point + tail
		"hold":
			if not map.areas.has(String(entry.area)):
				return head + "地図に区域「%s」がありません" % entry.area + tail
	return ""


# 今の地図で、条件の名前を物・地点・区域に結び付け、進みを 0 に戻す（開始時・地図の切り替え・途中保存の読み込み）。
#   見つからない名前の条件は空の対象になり、成立しない。
func _bind_objectives(keep_progress := false) -> void:
	_objective_targets.clear()
	_objective_zone_count = 0
	_objective_cells = PackedInt32Array()
	_objective_fixed = PackedByteArray()
	if not keep_progress or _objective_progress.size() != objectives.size():
		_objective_progress = PackedInt32Array()
		_objective_progress.resize(objectives.size())
	if objectives.is_empty():
		return
	for i in objectives.size():
		_objective_targets.append(_objective_target(i, objectives[i]))
	if _objective_zone_count == 0:
		return
	_objective_cells.resize(map.width * map.height)
	for i in objectives.size():
		var target: Dictionary = _objective_targets[i]
		if target.has("bit"):
			_mark_objective_cells(target)
			target.erase("cells")
			target.erase("rect")
	_objective_fixed.resize(n)
	for s: Dictionary in structures.list:
		var u: int = s.unit
		if u >= 0 and u < n:
			_objective_fixed[u] = 1


# 条件 1 件の対象。destroy は耐久物・景観物の並びの番号、take・hold は範囲（マスの集合か四角）と必要な刻み数。
func _objective_target(i: int, entry: Dictionary) -> Dictionary:
	var kind := String(entry.kind)
	if kind == "destroy":
		var ob := map.object_by_event_name(String(entry.object))
		if ob.is_empty() or not (ob.def as Dictionary).has("hp"):
			return {}
		var k := _objective_row(structures.list, ob)
		if k >= 0:
			return {"list": "structures", "k": k, "ob": ob}
		k = _objective_row(scenery.list, ob)
		return {"list": "scenery", "k": k, "ob": ob} if k >= 0 else {}
	if kind != "take" and kind != "hold":
		return {}
	if _objective_zone_count >= MAX_OBJECTIVE_BITS:
		return {}   # 数える表は16件まで（clean・valid_entry も16件までに絞るので、ここは念のため）
	var seconds := BattleObjectives.seconds_of(entry)
	var target := {"bit": _objective_zone_count, "side": _attack_team if entry.winner == "attack" else 1 - _attack_team,
		"need": maxi(1, seconds * rate())}
	if kind == "hold":
		if not map.areas.has(String(entry.area)):
			return {}
		target.rect = map.areas[String(entry.area)]
	else:
		var reach := BattleObjectives.range_of(entry)
		var centers: Array[Vector2i] = []
		if entry.has("point"):
			if not map.points.has(String(entry.point)):
				return {}
			centers.append(Vector2i((map.points[String(entry.point)] as Vector2).floor()))
		else:
			var ob := map.object_by_event_name(String(entry.object))
			if ob.is_empty():
				return {}
			centers = map.object_cells(ob)
		target.cells = centers
		target.reach = reach
	_objective_zone_count += 1
	return target


# 条件の範囲のマスに、その条件のビットを立てる。地図の外は捨てる。
func _mark_objective_cells(target: Dictionary) -> void:
	var flag: int = 1 << int(target.bit)
	var bounds := Rect2i(0, 0, map.width, map.height)
	var rects: Array[Rect2i] = []
	if target.has("rect"):
		rects.append(target.rect)
	else:
		var reach: int = target.reach
		for c: Vector2i in target.cells:
			rects.append(Rect2i(c - Vector2i(reach, reach), Vector2i(reach * 2 + 1, reach * 2 + 1)))
	for r: Rect2i in rects:
		var clip := r.intersection(bounds)
		for y in range(clip.position.y, clip.end.y):
			for x in range(clip.position.x, clip.end.x):
				_objective_cells[y * map.width + x] |= flag


# 表示用：進みのある take・hold の条件の一覧（§4）。
# 戻り値：[{"index": int, "kind": String, "name": String, "winner": String, "ticks": int, "need_ticks": int}]
func objective_progress_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for i in mini(objectives.size(), _objective_progress.size()):
		if _objective_progress[i] <= 0 or i >= _objective_targets.size() or not _objective_targets[i].has("bit"):
			continue
		var entry: Dictionary = objectives[i]
		var label: Variant = entry.get("area", entry.get("point", entry.get("object", "")))
		rows.append({"index": i, "kind": String(entry.kind), "name": String(label), "winner": String(entry.winner),
			"ticks": _objective_progress[i], "need_ticks": int(_objective_targets[i].need)})
	return rows


# 同じ刻みの勝敗指定は台本順で最初のものを保留する。
func queue_battle_result(side: String) -> void:
	if _scripted_winner == -1:
		_scripted_winner = _attack_team if side == "attack" else 1 - _attack_team


# 出撃時の本人を起点にする。部隊全員のときも召喚された別部隊は含めない。
func _skill_casters(person: String, all_members: bool) -> PackedInt32Array:
	var caster := _living_person_unit(person)
	if caster < 0:
		return PackedInt32Array()
	if all_members:
		return squad_members[_battle_person_slots[person][0]]
	return PackedInt32Array([caster])


func use_person_skill(person: String, target: String, skill_id := "", all_members := false) -> void:
	if not native.has_method("queue_person_skill"):
		return
	var target_unit := _living_person_unit(target)
	if target_unit < 0:
		return
	for caster: int in _skill_casters(person, all_members):
		if alive[caster] == 0:
			continue
		if skill_id.is_empty():
			native.queue_person_skill(caster, target_unit)
		else:
			var profile: int = _scripted_skill_types.get([utype[caster], skill_id], -1)
			if profile >= 0:
				native.queue_person_skill(caster, target_unit, profile)


# 区域は戦場上の座標として渡す。発技のためのユニットは作らない。
func use_person_skill_at(person: String, point: Vector2, skill_id := "", all_members := false) -> void:
	if not native.has_method("queue_person_skill_at"):
		return
	for caster: int in _skill_casters(person, all_members):
		if alive[caster] == 0:
			continue
		if skill_id.is_empty():
			native.queue_person_skill_at(caster, point)
		else:
			var profile: int = _scripted_skill_types.get([utype[caster], skill_id], -1)
			if profile >= 0:
				native.queue_person_skill_at(caster, point, profile)


# この命令がある作品でだけ、戦闘不能となった地点をネイティブ側に記録する。
func _enable_defeated_skills(programs: Array) -> void:
	if not native.has_method("enable_defeated_skills"):
		return
	for program: Dictionary in programs:
		for track: Dictionary in program.get("tracks", []):
			if track.get("type") == "defeated_skill":
				native.enable_defeated_skills()
				return


# 戦闘不能の本人の地点から、対象か固定地点へ発技を予約する。
func use_defeated_skill(person: String, target: String, point: Vector2, skill_id: String) -> void:
	if not native.has_method("queue_defeated_skill"):
		return
	var caster := _person_unit(person)
	if caster < 0 or alive[caster] != 0:
		return
	var target_unit := _living_person_unit(target) if not target.is_empty() else -1
	if not target.is_empty() and target_unit < 0:
		return
	var profile: int = _scripted_skill_types.get([utype[caster], skill_id], -1)
	if skill_id.is_empty() or profile >= 0:
		native.queue_defeated_skill(caster, target_unit, pos[caster] if point == Vector2.INF else point, profile)


# 変身の姿も開始時に登録し、復元側の兵種表と一致させる。
func _register_awakenings(programs: Array, stage: Dictionary, skills: Dictionary, unit_defs: Dictionary,
		ids: Dictionary, catalog: Dictionary) -> void:
	awakening_types.clear()
	awakening_keeps_bonuses = false
	_awakening_bonuses_by_person.clear()
	if not stage.get("_legacy_awakening_without_bonuses", false):
		var owners: Array = stage.get("_owners", [])
		for i: int in stage.squads.size():
			var squad: Dictionary = stage.squads[i]
			var person := _stage_person(owners, squad, i)
			var personal: Variant = squad.get("leader_battle_bonuses", {})
			if not person.is_empty() and personal is Dictionary and not personal.is_empty() \
					and Equipment.bonuses_problem(personal).is_empty():
				_awakening_bonuses_by_person[person] = personal.duplicate()
	_persistent_awakening_forms.clear()
	_lasting_awakenings.clear()
	_battle_signals.clear()
	_automatic_awakening_map = -1
	_automatic_awakening_seen = 0
	_automatic_awakening_pending.clear()
	for program: Dictionary in programs:
		for track: Dictionary in program.get("tracks", []):
			var form := BattleCutscene.awakening(track)
			if form.is_empty() or not ids.has(form.unit):
				continue
			var key := _awakening_key(form)
			if form.get("persistent", false):
				_persistent_awakening_forms[[form.person, form.unit, form.skill]] = true
			if awakening_types.has(key):
				continue
			var synthetic := _awakening_squad(form)
			if form.skill.is_empty():
				if not synthetic.has("leader_battle_bonuses"):
					awakening_types[key] = ids[form.unit]
					continue
			else:
				var skill: Variant = skills.get(form.skill)
				if not _supported_personal_skill(skill, ids, catalog):
					continue
				synthetic.leader_skill = skill
				if skill.kind == CombatSkill.Classic.KIND:
					synthetic.leader_classic = CombatSkill.Classic.resolve(skill, String(form.skill), skills)
				synthetic.leader_impact_followup = CombatSkill.resolve_impact_followup(skill, skills, catalog)
			var kind: int = _leader_motion_types([synthetic], unit_defs, ids, catalog)[0]
			if kind != ids[form.unit]:
				awakening_types[key] = kind
				awakening_keeps_bonuses = awakening_keeps_bonuses or synthetic.has("leader_battle_bonuses")


# 本人の補正を持つ姿は、同じ兵種や技でも他の人材と別に登録する。
func _awakening_key(form: Dictionary) -> Array:
	var person: String = form.get("person", "")
	var key := [form.get("unit", ""), form.get("skill", "")]
	if _awakening_bonuses_by_person.has(person):
		key.append(person)
	return key


# 変身と、変身後に台本が発動させる技の両方に本人の補正を渡す。
func _awakening_squad(form: Dictionary) -> Dictionary:
	var squad := {"leader": form.unit}
	if _awakening_bonuses_by_person.has(form.person):
		squad.leader_battle_bonuses = _awakening_bonuses_by_person[form.person]
	return squad


# ---------- 戦闘の途中で型を足す（BATTLE-SUMMON-SKILLS §8、段階 S1） ----------
# 欄 summon の技の溜めが終わった使い手ごとに、出来事の順に1件ずつ出す（BATTLE-SUMMON-SKILLS §1.2）。
func _spawn_due_summons(ev: PackedFloat32Array) -> void:
	var profiles: PackedInt32Array = native.get_event_cast_profiles() if native.has_method("get_event_cast_profiles") else PackedInt32Array()
	for k in range(0, ev.size(), 5):
		if int(ev[k]) != EV_SUMMON_DUE or winner != -1:
			continue
		var source := int(ev[k + 1])
		var kind: int = profiles[k / 5] if k / 5 < profiles.size() else -1
		if source < 0 or source >= n:
			continue
		if kind < 0 or kind >= types.size():
			kind = utype[source]
		var options: Variant = types[kind].get("summon_options")
		if options is Dictionary:
			summons.spawn_due(self, source, kind, options)


# 召喚物の強さを決める使い手のレベル（⑤）。成長がある戦闘はその人のレベル、無い戦闘は出撃時の部隊のレベル。
func caster_level(unit: int) -> int:
	if growth != null and growth.has(unit):
		return growth.level_of(unit)
	if unit >= 0 and unit < squad_of.size():
		return int(_squad_leader_levels.get(squad_of[unit], 1))
	return 1


# Lua の summon_unit{...}（§6）。欄を確かめて係の形に直し、その場で出す。誤りは Lua の誤りの文（String）を返す。
func _lua_summon_unit(caster: int, spec: Variant) -> Variant:
	if not spec is Dictionary:
		return "summon_unit には欄の表 {...} を渡してください"
	if not native.has_method(&"summon_units"):
		summons.warn_once("old_native_lua", "この戦闘ライブラリでは summon_unit を使えません。")
		return []
	var units: Variant = PersonQuery.as_list(spec.get("unit")) if not spec.get("unit") is String else [spec.get("unit")]
	if units == null or units.is_empty() or units.size() > CombatSkill.SUMMON_UNIT_LIST_MAX \
			or units.any(func(id: Variant) -> bool: return not id is String or String(id).is_empty()):
		return "summon_unit の unit は兵種IDか、1〜%d 件の兵種IDの配列です" % CombatSkill.SUMMON_UNIT_LIST_MAX
	var count: Variant = spec.get("count", 1)
	if not Growth.is_number(count) or float(count) != floorf(float(count)) or int(count) < 1 or int(count) > CombatSkill.SUMMON_COUNT_MAX:
		return "summon_unit の count は 1〜%d の整数です" % CombatSkill.SUMMON_COUNT_MAX
	var options := {"units": units, "count": int(count), "level": spec.get("level", {"percent": 20})}
	var level: Variant = options.level
	if not level is Dictionary or level.size() != 1 or not (_whole_in(level.get("percent"), 1, 1000) or _whole_in(level.get("fixed"), 1, 99)):
		return "summon_unit の level は {percent = 1〜1000} か {fixed = 1〜99} です"
	options.level = {"percent": int(level.percent)} if level.has("percent") else {"fixed": int(level.fixed)}
	var problem := _lua_summon_common(spec, "summon_unit", options)
	if not problem.is_empty():
		return problem
	return _lua_summon_run(caster, spec, options, units.size() * int(count), "summon_unit")


# Lua の summon_person{...}（§6、段階 S3）。人材ID か配列。並べた全員を1人ずつ、並べた順に写しとして出す。
#   一覧（写し元）に無い人材は飛ばして1戦闘1回警告。空の配列は何もせず空を返す。
func _lua_summon_person(caster: int, spec: Variant) -> Variant:
	if not spec is Dictionary:
		return "summon_person には欄の表 {...} を渡してください"
	var persons: Variant = PersonQuery.as_list(spec.get("person")) if not spec.get("person") is String else [spec.get("person")]
	if persons == null or persons.any(func(id: Variant) -> bool: return not id is String or String(id).is_empty()):
		return "summon_person の person は人材IDか、人材IDの配列です"
	if not native.has_method(&"summon_units"):
		summons.warn_once("old_native_lua", "この戦闘ライブラリでは召喚の Lua を使えません。")
		return []
	if persons.is_empty():
		return []
	var options := {"units": [], "count": 1, "persons": []}
	var problem := _lua_summon_common(spec, "summon_person", options)
	if not problem.is_empty():
		return problem
	for id: Variant in persons:
		if copy_squad(String(id)).is_empty():
			summons.warn_once("lua_person", "summon_person の人材 %s がこの戦闘の人材の一覧にいないため出しません（ほかの人も同じなら警告はこの1回だけ）。" % String(id))
			continue
		options.persons.append(String(id))
	if options.persons.is_empty():
		return []
	return _lua_summon_run(caster, spec, options, options.persons.size(), "summon_person")


# summon_unit と summon_person に共通の欄（squad・side・place・seconds・vanish_with_caster・follow）を options に入れる。
func _lua_summon_common(spec: Dictionary, name: String, options: Dictionary) -> String:
	options.merge({"squad": spec.get("squad", "new"), "side": spec.get("side", "ally"),
		"place": spec.get("place", "caster"), "vanish_with_caster": spec.get("vanish_with_caster", true),
		"seconds": spec.get("seconds", 0)}, true)
	if not CombatSkill.SUMMON_SQUADS.has(options.squad):
		return "%s の squad は new・join・new_player のどれかです" % name
	if not CombatSkill.SUMMON_SIDES.has(options.side):
		return "%s の side は ally・enemy・neutral のどれかです" % name
	if options.squad != "new" and options.side != "ally":
		return "%s の join・new_player は side が ally のときだけ使えます" % name
	if not options.vanish_with_caster is bool:
		return "%s の vanish_with_caster は true か false です" % name
	var seconds: Variant = options.seconds
	if not Growth.is_number(seconds) or float(seconds) != floorf(float(seconds)) or int(seconds) < 0 \
			or int(seconds) > CombatSkill.SUMMON_SECONDS_MAX:
		return "%s の seconds は 0〜%d の整数です" % [name, CombatSkill.SUMMON_SECONDS_MAX]
	options.seconds = int(seconds)
	match String(options.place):
		"caster":
			pass
		"point":
			var x: Variant = spec.get("x")
			var y: Variant = spec.get("y")
			if not Growth.is_number(x) or not Growth.is_number(y) or not is_finite(float(x)) or not is_finite(float(y)):
				return "%s の place = \"point\" には x・y（マス）が要ります" % name
			options.point = Vector2(float(x), float(y))
		"near":
			if not _whole_in(spec.get("near"), 0, n - 1):
				return "%s の place = \"near\" には near（ユニット番号）が要ります" % name
			options.near = int(spec.near)
		_:
			return "%s の place は caster・point・near のどれかです" % name
	if spec.has("follow"):
		var follow: Variant = spec.follow
		if not follow is Dictionary or not _whole_in(follow.get("unit"), 0, n - 1) \
				or not Growth.is_number(follow.get("radius")) or float(follow.radius) < 1.0 \
				or float(follow.radius) > CombatSkill.SUMMON_FOLLOW_RADIUS_MAX:
			return "%s の follow は {unit = ユニット番号, radius = 1〜12} です" % name
		options.follow = {"to": "unit", "unit": int(follow.unit), "radius": float(follow.radius)}
	if spec.has("grant"):
		var grant: Variant = PersonQuery.as_list(spec.grant) if not spec.grant is String else [spec.grant]
		if grant == null or not CombatSkill.summon_grant_problem(grant).is_empty():
			return "%s の grant は重ならない技IDの配列（%d 件まで）です" % [name, CombatSkill.SUMMON_GRANT_MAX]
		options.grant = grant
	return ""


# 1回の実行の残り（room）で切って出す。数え（⑨）はその Lua の技の分として入る（A の行は見ない。§1.4）。
func _lua_summon_run(caster: int, spec: Dictionary, options: Dictionary, total: int, name: String) -> Variant:
	var room: Variant = spec.get("room", BattleSummons.LUA_UNIT_LIMIT)
	var limit := clampi(int(room) if Growth.is_number(room) else 0, 0, BattleSummons.LUA_UNIT_LIMIT)
	if total > limit:
		summons.warn_once("lua_units", "%s は1回の実行で %d 体までです。並べた順に上限まで出し、残りは出しません。" % [name, BattleSummons.LUA_UNIT_LIMIT])
	var kind: int = int(spec.skill_type) if _whole_in(spec.get("skill_type"), 0, types.size() - 1) else -1
	return summons.spawn(self, caster, options, kind, limit)


# 欄 summon の技の型に技ID を書く（⑨ の「この技」の数えの鍵。技ID が分からない型は型の ID で数える）。
func _name_summon_skill(index: int, skill_id: String) -> void:
	if index < 0 or index >= types.size() or skill_id.is_empty():
		return
	var options: Variant = types[index].get("summon_options")
	if options is Dictionary and not options.has("skill"):
		options["skill"] = skill_id


# ⑨ の「この技」の鍵：技ID（分からなければ型の ID）。
func summon_skill_key(kind: int) -> String:
	if kind < 0 or kind >= types.size():
		return ""
	var options: Variant = types[kind].get("summon_options")
	if options is Dictionary and String(options.get("skill", "")) != "":
		return String(options.skill)
	return "#%d" % kind


# ---------- 人材を呼ぶ（写し。BATTLE-SUMMON-SKILLS §2、段階 S3） ----------
# 写しの型の材料：出撃した本人は出撃時の部隊（leader_* の欄）、いない人は人材の写しの行。
func _setup_copy_sources(stage: Dictionary, owners: Array) -> void:
	var squads := {}
	var list: Variant = stage.get("squads", [])
	for i in (list as Array).size() if list is Array else 0:
		var squad: Variant = list[i]
		if squad is Dictionary:
			var id := _stage_person(owners, squad, i)
			if not id.is_empty() and not squads.has(id):
				squads[id] = squad
	_late_source["persons"] = squads
	_late_source["person_rows"] = _person_snapshot_by_id
	_copy_squads = {}
	_origin_numbers = {}
	_person_origin_units = {}
	for row: Dictionary in _person_rows:
		origin_number(String(row.id))


const COPY_SQUAD_KEYS := ["leader", "leader_skill", "leader_skill_id", "leader_classic", "leader_classic_more", "leader_classic_charge", "leader_impact_followup",
	"leader_battle_bonuses", "leader_equipment", "leader_motion", "leader_growth", "leader_level", "leader_passives", "leader_extra_skills"]


# 写しを作る仮の部隊（SquadAuthoring.apply_person と同じ欄）。人材が分からなければ空。
func copy_squad(person: String) -> Dictionary:
	if _copy_squads.has(person):
		return _copy_squads[person]
	var out := {}
	var stage_squad: Variant = _late_source.get("persons", {}).get(person)
	var row: Variant = _late_source.get("person_rows", {}).get(person)
	if stage_squad is Dictionary:
		for key: String in COPY_SQUAD_KEYS:
			if stage_squad.has(key):
				out[key] = stage_squad[key]
	elif row is Dictionary:
		out = _copy_squad_from_row(row)
	var unit_defs: Dictionary = _late_source.get("unit_defs", {})
	if not unit_defs.get(String(out.get("leader", ""))) is Dictionary:
		out = {}
	_copy_squads[person] = out
	return out


# 写しの行（PersonQuery.snapshot ＋ COPY_KEYS）から仮の部隊を作る。
func _copy_squad_from_row(row: Dictionary) -> Dictionary:
	var squad := {"leader": String(row.get("leader", ""))}
	var level: Variant = row.get("level", 1)
	squad["leader_level"] = int(level) if Growth.is_number(level) else 1
	var growth_override := {}
	for key: String in ["growth", "growth_pct", "growth_max"]:
		if row.get(key) is Dictionary and not (row[key] as Dictionary).is_empty():
			growth_override[key] = row[key]
	if not growth_override.is_empty():
		squad["leader_growth"] = growth_override
	if row.get("leader_motion") is String and not String(row.leader_motion).is_empty():
		squad["leader_motion"] = row.leader_motion
	var skill_id := String(row.get("battle_skill", "")) if row.get("battle_skill") is String else ""
	var skills: Dictionary = _late_source.get("skills", {})
	var skill: Variant = skills.get(skill_id)
	if skill is Dictionary and _supported_personal_skill(skill, _late_source.get("type_index", {}), _late_source.get("catalog", {})):
		squad["leader_skill"] = skill
		squad["leader_skill_id"] = skill_id
		if skill.get("kind") == CombatSkill.Classic.KIND:
			squad["leader_classic"] = CombatSkill.Classic.resolve(skill, skill_id, skills)
		var followup := CombatSkill.resolve_impact_followup(skill, skills, _late_source.get("catalog", {}))
		if not followup.is_empty():
			squad["leader_impact_followup"] = followup
	var personal: Variant = row.get("battle_bonuses", {})
	if personal is Dictionary and not personal.is_empty() and Equipment.bonuses_problem(personal).is_empty():
		squad["leader_battle_bonuses"] = personal
	var gear: Variant = row.get("equipment", [])
	if gear is Array and not gear.is_empty():
		squad["leader_equipment"] = gear
	# 人材の常に効く技（段階 S6）。写しにも付ける。
	var passives := CombatSkill.clean_person_passives(row.get("battle_passives", []), skills)
	if not passives.is_empty():
		squad["leader_passives"] = passives
	return squad


# 写しの型の番号。人材が分からない・型を足せなければ -1。
func copy_type(person: String) -> int:
	var squad := copy_squad(person)
	if squad.is_empty():
		return -1
	return form_type(String(squad.leader), String(squad.get("leader_skill_id", "")), "@" + person)


# 写しのレベル：戦闘に本人がいればその時のレベル（レベル上げの分を含む）、いなければ一覧の値。
func person_level(person: String) -> int:
	var unit := _person_unit(person)
	if unit >= 0 and growth != null and growth.has(unit):
		return growth.level_of(unit)
	var level: Variant = copy_squad(person).get("leader_level", 1)
	return maxi(1, int(level) if Growth.is_number(level) else 1)


# 元の人材の番号（C++ の Unit.origin）。無ければ足す。
func origin_number(person: String) -> int:
	if not _origin_numbers.has(person):
		_origin_numbers[person] = _origin_numbers.size()
	return int(_origin_numbers[person])


# 本人と写しの元の人材の印を C++ へ全部入れ直す（途中保存の読み込み・巻き戻しの後）。
func apply_unit_origins() -> void:
	if not native.has_method("set_unit_origin"):
		return
	for unit: int in _person_origin_units:
		native.set_unit_origin(unit, origin_number(String(_person_origin_units[unit])))
	for unit: int in summons.origins:
		native.set_unit_origin(unit, origin_number(String(summons.origins[unit])))


# その人材の生きている人：本人を先に、居なければ番号の小さい写し（⑥ place・③ follow の person。§1.2）。無ければ -1。
func living_origin_unit(person: String) -> int:
	var unit := _living_person_unit(person)
	if unit >= 0:
		return unit
	var units := summons.origins.keys()
	units.sort()
	for copy: int in units:
		if String(summons.origins[copy]) == person and copy < n and alive[copy] != 0:
			return copy
	return -1


# ユニットの元の人材ID：本人はその人材、写しは元の人材、それ以外は ""。
# 技 ID の表示名（情報の窓で使う）。原作式の技は名前、分からなければ ID のまま。
func skill_display(skill_id: String) -> String:
	var skill: Variant = _classic_skills.get(skill_id)
	if skill is Dictionary and String(skill.get("name", "")) != "":
		return String(skill.name)
	return skill_id


func unit_origin_id(unit: int) -> String:
	if summons.origins.has(unit):
		return String(summons.origins[unit])
	return _unit_person_id(unit)


static func _whole_in(value: Variant, low: int, high: int) -> bool:
	return Growth.is_number(value) and float(value) == floorf(float(value)) and int(value) >= low and int(value) <= high


# 兵種ID＋攻撃の技ID＋人材ID（本人の補正があるときだけ）の型の番号。無ければ作って足す。足せなければ -1。
#   作り方は覚醒（_register_awakenings）と同じ。技ID が "" なら兵種のままの攻撃。同じ鍵は同じ番号を返す。
#   型は増えるだけで、巻き戻しでも消さない（古い状態のユニットは古い番号の型を使う）。
func form_type(unit_id: String, skill_id: String, person_id: String) -> int:
	if _late_source.is_empty():
		return -1
	var unit_defs: Dictionary = _late_source.unit_defs
	var ids: Dictionary = _late_source.type_index
	var catalog: Dictionary = _late_source.catalog
	var skills: Dictionary = _late_source.skills
	if not ids.has(unit_id) or not unit_defs.get(unit_id) is Dictionary:
		return -1
	var form := {"unit": unit_id, "skill": skill_id, "person": person_id}
	# 写し（段階 S3）：人材ID の頭に "@"。型はその人材の兵種・技・補正・装備・見た目（_copy_squad）。
	var copy := person_id.begins_with("@")
	var key := [unit_id, skill_id, person_id] if copy else _awakening_key(form)
	if not copy and awakening_types.has(key):
		return int(awakening_types[key])
	if _late_keys.has(key):
		return int(_late_keys[key])
	var synthetic := _awakening_squad(form)
	if copy:
		synthetic = copy_squad(person_id.substr(1)).duplicate()
		if String(synthetic.get("leader", "")) != unit_id or String(synthetic.get("leader_skill_id", "")) != skill_id:
			return -1
		if not synthetic.has_all(["leader_skill"]) and not synthetic.has("leader_battle_bonuses") \
				and not synthetic.has("leader_equipment") and not synthetic.has("leader_motion"):
			_late_keys[key] = int(ids[unit_id])
			return int(ids[unit_id])
	elif skill_id.is_empty():
		if not synthetic.has("leader_battle_bonuses"):
			return int(ids[unit_id])
	else:
		var skill: Variant = skills.get(skill_id)
		if not _supported_personal_skill(skill, ids, catalog):
			return -1
		synthetic.leader_skill = skill
		synthetic.leader_skill_id = skill_id
		if skill.kind == CombatSkill.Classic.KIND:
			synthetic.leader_classic = CombatSkill.Classic.resolve(skill, skill_id, skills)
		synthetic.leader_impact_followup = CombatSkill.resolve_impact_followup(skill, skills, catalog)
	if _late_types.size() >= LATE_TYPE_LIMIT:
		if not _late_warned:
			_late_warned = true
			push_warning("戦闘の途中で足せる兵種と技の組は %d 件までです。それより後は足しません。" % LATE_TYPE_LIMIT)
		return -1
	var first := types.size()
	var kind: int = _leader_motion_types([synthetic], unit_defs, ids, catalog)[0]
	_late_keys[key] = kind
	if types.size() == first:
		return kind
	_late_types.append([unit_id, skill_id, person_id, first])
	for index in range(first, types.size()):
		_setup_late_type(index)
	types_added.emit(first, types.size() - first)
	return kind


# 途中で足した型の番号（足した順）。表示がモーションの絵を読み足すときに使う。
func late_type_numbers() -> Array[int]:
	var numbers: Array[int] = []
	for row: Array in _late_types:
		numbers.append(int(row[3]))
	return numbers


# 足した型を、開始時に型ごとに登録する表（効果・動き方・Lua・補助の技・合図・読む出来事の印）へ足す。
#   耐性と地形の印の名前の表は開始時のまま（開始時に無かった名前は使わない）。
func _setup_late_type(index: int) -> void:
	var definition: Dictionary = types[index]
	if not effect_defs.is_empty():
		_bind_type_effects(index, CombatSkill.on_hit_effect_ids(effect_defs))
	_bind_type_move(index)
	_setup_skill_cast_type(index)
	var hit_sources := _skill_hit_sources.size()
	_setup_skill_hit_type(index)
	var selects := false
	for i in range(hit_sources, _skill_hit_sources.size()):
		var entry: Array = _skill_hit_sources[i]
		selects = selects or (entry[1] is String and String(entry[1]).contains("select_units"))
	var buff := definition.get("ally_buff") is Dictionary
	var targeted := _has_skill_target(definition)
	if (buff or selects or targeted) and _late_target_registry():
		if buff:
			_ally_buff_types.append(index)
			_register_ally_buff_type(index)
			_setup_target_pick_type(index)
		elif targeted:
			_target_skill_types.append(index)
			_register_target_skill_type(index)
	_hook_native_flags()
	if native.has_method("get_homing_impact_splashes") and definition.has("homing_shot") and definition.has("impact_splash"):
		homing_splash_enabled = true
	if native.has_method("get_area_impacts") and (homing_splash_enabled or definition.has("area_burst") or definition.has("ground_field")):
		_read_area_impacts = true
	if native.has_method("get_summon_sources") and definition.has("summon_wave"):
		_read_summon_sources = true
	if definition.has("summon_options"):
		_summon_due = true


# 補助の技や select_units を開始時に使っていなかった戦闘で、目印と人材の番号を後から登録する。
#   人材の番号は今のユニットにだけ付くので、これより前へは巻き戻さない。使えないライブラリなら false。
func _late_target_registry() -> bool:
	if not _ally_buff_types.is_empty() or not _target_skill_types.is_empty() or _target_by_script:
		return true
	if not native.has_method(&"set_unit_type_ally_buff"):
		_target_warn("この戦闘ライブラリは補助の技と select_units に対応していません。")
		return false
	_register_target_marks()
	_target_by_script = true
	for person: String in _battle_person_slots:
		for squad: int in _battle_person_slots[person]:
			if squad >= 0:
				_mark_person_unit(person, squad)
	rewind_cut("補助の技の登録")
	return true


# 途中保存の late_types を確かめる。無ければ []、形が違えば null。
func _checkpoint_late_types(state: Dictionary) -> Variant:
	var rows: Variant = state.get("late_types", [])
	var start := _checkpoint_type_count
	if not rows is Array or rows.size() > LATE_TYPE_LIMIT:
		return null
	var previous := start - 1
	if rows.size() < _late_base:
		return null
	for i in rows.size():
		var row: Variant = rows[i]
		# 開始時に足した型は、同じ開始なら必ず同じ順・同じ番号になる。
		if i < _late_base:
			if row != _late_types[i]:
				return null
			continue
		if not row is Array or row.size() != 4 or not row[0] is String or not row[1] is String or not row[2] is String \
				or not row[3] is int or row[3] <= previous or String(row[0]).is_empty():
			return null
		previous = row[3]
	return rows


# 保存の late_types のうち、まだ足していない分を同じ順・同じ番号で足す。今の戦闘で足した分と食い違えば false。
#   partial なら、番号が今の型の数より後の分（後の地図切替の後に足した分）の手前で止める（地図切替を通し直す候補用）。
func _restore_late_types(rows: Array, partial := false) -> bool:
	for i in rows.size():
		var row: Array = rows[i]
		if i < _late_types.size():
			if _late_types[i] != row:
				return false
			continue
		if partial and int(row[3]) > types.size():
			return true
		if int(row[3]) != types.size():
			return false
		var before := types.size()
		if form_type(row[0], row[1], row[2]) < 0 or types.size() == before or _late_types.size() != i + 1:
			return false
	return true


# 装備と兵種を保ったまま別の技を発動するため、台本にある組み合わせだけを開始時に用意する。
func _register_scripted_skills(programs: Array, stage: Dictionary, leaders: PackedInt32Array, skills: Dictionary,
		unit_defs: Dictionary, ids: Dictionary, catalog: Dictionary) -> void:
	_scripted_skill_types.clear()
	if skills.is_empty() or not native.has_method("get_event_cast_profiles"):
		return
	var requests := {}
	var forms := {}
	for program: Dictionary in programs:
		for track: Dictionary in program.get("tracks", []):
			var form := BattleCutscene.awakening(track)
			if not form.is_empty():
				var index: int = awakening_types.get(_awakening_key(form), -1)
				if index >= 0:
					forms[[form.person, index, false]] = _awakening_squad(form)
			if track.get("type") not in ["person_skill", "person_skill_area", "defeated_skill"]:
				continue
			var skill_id: Variant = track.get("skill", "")
			var person: Variant = track.get("person", "")
			var all_members: Variant = track.get("all_members", false)
			if skill_id is String and skills.has(skill_id) and person is String and not person.is_empty() and all_members is bool:
				var person_requests: Dictionary = requests.get_or_add(person, {})
				person_requests[skill_id] = person_requests.get(skill_id, false) or all_members
	if requests.is_empty():
		return
	var owners: Array = stage.get("_owners", [])
	for i in leaders.size():
		var squad: Dictionary = stage.squads[i]
		var person := _stage_person(owners, squad, i)
		if not requests.has(person):
			continue
		forms[[person, leaders[i], false]] = squad
		if not requests[person].values().has(true):
			continue
		for troop: Dictionary in squad.troops:
			if int(troop.count) > 0 and ids.has(troop.type):
				forms[[person, ids[troop.type], true]] = {"leader": troop.type}
	var profiles := {}
	for form: Array in forms:
		var person_requests: Dictionary = requests.get(form[0], {})
		for skill_id: String in person_requests:
			if form[2] and not person_requests[skill_id]:
				continue
			var key := [form[1], skill_id]
			var skill: Variant = skills[skill_id]
			if profiles.has(key) or not _supported_personal_skill(skill, ids, catalog):
				continue
			var squad: Dictionary = forms[form].duplicate()
			squad.leader_skill = skill
			squad.script_skill_id = skill_id
			if skill.kind == CombatSkill.Classic.KIND:
				squad.leader_classic = CombatSkill.Classic.resolve(skill, skill_id, skills)
			squad.leader_impact_followup = CombatSkill.resolve_impact_followup(skill, skills, catalog)
			profiles[key] = squad
	var keys := profiles.keys()
	var indices := _leader_motion_types(profiles.values(), unit_defs, ids, catalog)
	for i in keys.size():
		_scripted_skill_types[keys[i]] = indices[i]
		# 覚えた後の型になったユニットにも、同じ技の型を引けるようにする（#2672）。
		for row: Array in _learn_chains.get(keys[i][0], []):
			_scripted_skill_types[[row[1], keys[i][1]]] = indices[i]


# おまかせ戦闘は会話の表示時間を待たず、通常戦闘と同じ刻みに結果を適用する。
func process_automatic_awakenings() -> void:
	if awakening_types.is_empty() or winner != -1:
		return
	if _automatic_awakening_map != map_switches:
		_automatic_awakening_map = map_switches
		_automatic_awakening_seen = 0
		_automatic_awakening_pending.clear()
	while _automatic_awakening_seen < gimmicks.gimmicks.size():
		var event: Dictionary = gimmicks.gimmicks[_automatic_awakening_seen]
		for track: Dictionary in event.data.get("tracks", []):
			var form := BattleCutscene.awakening(track)
			if not form.is_empty() and BattleCutscene.playable(track.get("shot")):
				_automatic_awakening_pending.append({"tick": BattleCutscene.start_tick(track, event.start, rate()),
					"form": form})
		_automatic_awakening_seen += 1
	if _automatic_awakening_pending.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for entry in _automatic_awakening_pending:
		if entry.tick <= tick:
			awaken_person(entry.form)
		else:
			remaining.append(entry)
	_automatic_awakening_pending = remaining


# 変わったユニット番号を返す。欠場・戦闘不能・対象が重複する試戦などでは -1。
func awaken_person(form: Dictionary) -> int:
	var squads: Array = _battle_person_slots.get(form.get("person", ""), [])
	var kind: int = awakening_types.get(_awakening_key(form), -1)
	if squads.size() != 1 or kind < 0 or not native.has_method("transform_unit"):
		return -1
	var members: PackedInt32Array = squad_members[squads[0]]
	if members.is_empty():
		return -1
	kind = _learned_kind(kind, _learn_level(members[0]))
	if not native.transform_unit(members[0], kind):
		return -1
	rewind_cut("覚醒")
	if form.get("persistent") == true and _persistent_awakening_forms.has([form.person, form.unit, form.skill]):
		_lasting_awakenings[form.person] = {"unit": form.unit, "skill": form.skill}
		unit_skills.lasting.erase(form.person)
	var unit: int = members[0]
	_sync_unit_info(unit, n)
	_pull()
	return unit


# 元の隊長が生存して帰還するときだけ、戦略で登録した兵種IDと技IDを渡す。
func returning_awakening(person: String) -> Dictionary:
	if battle_person_state(person) not in ["alive", "withdrawn"]:
		return {}
	# Lua の permanent の変身（段階 S5 §4）も同じ戦果に入れる。覚醒と Lua のうち後に起きた方だけが残る。
	if unit_skills.lasting.has(person):
		return (unit_skills.lasting[person] as Dictionary).duplicate()
	if not _lasting_awakenings.has(person):
		return {}
	return _lasting_awakenings[person].duplicate()


func _valid_lasting_awakenings(records: Variant, arrivals: Dictionary) -> bool:
	if not records is Dictionary or records.size() > _persistent_awakening_forms.size():
		return false
	for person: Variant in records:
		var form: Variant = records[person]
		if not person is String or not form is Dictionary or form.size() != 2 \
				or not form.get("unit") is String or not form.get("skill") is String \
				or not _persistent_awakening_forms.has([person, form.unit, form.skill]) \
				or not awakening_types.has(_awakening_key({"person": person, "unit": form.unit, "skill": form.skill})):
			return false
		if _reserves.has(person):
			if not arrivals.has(person):
				return false
		elif _battle_person_slots.get(person, []).size() != 1:
			return false
	return true


func step() -> void:
	# 戦闘のイベントを待っている間は進めない（§4）。画面の無い戦闘（auto_finish_battle_events）は待たずに終える。
	if not _battle_events.is_empty():
		if auto_finish_battle_events:
			_announce_battle_events()
		if not _battle_events.is_empty():
			if not _battle_event_warned_wait:
				_battle_event_warned_wait = true
				push_warning("戦闘のイベント「%s」を待っている間は戦闘が進みません。" % String(_battle_events[0].name))
			return
	if _rewind == null:
		_step_battle()
	else:
		_step_battle()
		_rewind_end_of_step()
	_announce_battle_events()


# 1刻み分の計算。巻き戻しの処理（区切りの判定・倒れた使い手の巻き戻し・保存）は step() が途中の return に関係なく最後に1回通す。
func _collect_support_icons(ev: PackedFloat32Array) -> void:
	for offset in range(0, ev.size(), 5):
		if int(ev[offset]) != EV_SUPPORT_ICON: continue
		var flags := int(ev[offset + 3])
		# Keep legacy projectile buffs on every stage; new direct icons require explicit opt-in.
		if (flags & SUPPORT_ICON_DIRECT) != 0 and not _direct_support_icons:
			continue
		var target := int(ev[offset + 1])
		var stat := int(ev[offset + 4])
		if target >= 0 and target < pos.size() and stat >= 0 and stat < CombatSkill.Classic.HEAL_NAMES.size():
			var stat_name: String = CombatSkill.Classic.HEAL_NAMES[stat]
			var suffix := "_down" if (flags & SUPPORT_ICON_DOWN) != 0 else ""
			var image: String = support_images.get(stat_name + suffix, "")
			if not image.is_empty():
				support_icons.append({"pos": pos[target], "image": image, "tick": tick})
				if support_icons.size() > 512: support_icons.pop_front()


func _step_battle() -> void:
	var running := winner == -1
	var units_before := n    # 合図「召喚した」：この刻みに増えたユニットを数える
	if running:
		# 天気はギミックの開始条件より先に、この刻みの値にしておく（開始条件の battle_seconds と同じ刻みを読む）。
		weather.step(tick + 1)
		stage_events.step(tick + 1)
		gimmicks.step(tick + 1)
		# 戦闘の AI の台本（#2438）：始めの1回の on_start・途中保存の後の on_resume は C++ の刻みの前。
		if ai_scripts.active():
			ai_scripts.before_step()
	if not _target_pick_mask.is_empty():
		native.step_author_lua(_period_lua_mask, _evaluate_effect_period_lua, _cast_lua_mask, _evaluate_skill_cast_lua,
			_target_pick_mask, _evaluate_target_pick_lua)
		_flush_effect_period_statuses()
	elif not _cast_lua_mask.is_empty():
		native.step_author_lua(_period_lua_mask, _evaluate_effect_period_lua, _cast_lua_mask, _evaluate_skill_cast_lua)
		_flush_effect_period_statuses()
	elif not _period_lua_mask.is_empty():
		native.step_effect_pulses(_period_lua_mask, _evaluate_effect_period_lua)
		_flush_effect_period_statuses()
	else:
		native.step()
	if _scripted_winner != -1:
		if native.has_method("resolve_battle"):
			native.resolve_battle(_scripted_winner)
		else:
			push_warning("この戦闘ライブラリでは台本から勝敗を決められません。")
		_scripted_winner = -1
	_pull()
	if _classic_summons and n > units_before:
		_grow_classic_summons(units_before)
	if running: siege.step()
	var broken_cells: Array[Vector2i] = []
	if running:
		if _read_area_impacts and not scenery.list.is_empty():
			scenery.add_area_impacts(native.get_area_impacts())
		scenery.step(tick, dt, view_events, broken_cells)
		for signal_id in scenery.signals: record_battle_signal(signal_id)
		scenery.signals.clear()
		if not broken_cells.is_empty():
			rewind_cut("景観が壊れた")
	structures.step(broken_cells)
	# 召喚物の消える時（使い手が倒れた・秒数が来た。段階 S2 §1.2 ④）。倒れた扱いにしない。
	if running and not summons.rows.is_empty():
		summons.step(self)
	# 勝ち条件は耐久物・景観の壊れを入れた後に見る（壊れた刻みに決着させる。§2.1）。
	if running and winner == -1 and not objectives.is_empty():
		_check_objectives()
	events.clear()
	var has_hit_lua := running and not _skill_hit_programs.is_empty()
	var counts_growth := running and growth != null
	# 時限の印がある戦闘は、表示・命中の Lua・成長が無くても印の処理を通す（#1468 §2.1 の 1-5）。
	var has_timers := running and not _timers.is_empty()
	# 合図（#1539）：見張り・持ち越し・型の常に効く合図があるときだけ通す。何も無い戦闘は今と同じ道を通る。
	var has_hooks := running and _hooks_active()
	# 欄 summon の召喚の技（段階 S2）：溜めが終わった知らせ（EV_SUMMON_DUE）を読んで出す。
	var has_summons := running and _summon_due
	var has_death_skills := running and not _death_skill_types.is_empty()
	# 戦闘の AI の台本（#2438）：倒れた知らせ（on_unit_down）を読むので、台本があれば出来事を読む。
	var has_ai := running and ai_scripts.active()
	var has_sounds := play_classic_sounds and (not _classic_sound_names.is_empty() or not _classic_line_texts.is_empty() or _death_lines
		or _retreat_lines or _talk.active or not _classic_cutins.is_empty() or _classic_flash_parts)
	var show_support := not support_images.is_empty()
	if not show_support and not want_events and not has_hit_lua and not counts_growth and not has_timers and not has_hooks and not has_summons \
			and not has_sounds and not has_death_skills and _death_grants.is_empty() and not has_ai:
		return
	# get_events は読んでも消えない（次の刻みの始めに C++ が空にする）ので、表示側も同じ刻みに読める。
	var ev: PackedFloat32Array = native.get_events()
	if running and winner == -1 and not _death_grants.is_empty():
		TestDeathGrants.apply(self, _death_grants, ev)
	if show_support:
		_collect_support_icons(ev)
	if has_sounds:
		_queue_classic_sounds(ev)
	var script_raised: Array = []
	if counts_growth:
		growth.set_clock(tick, dt)
		growth.level_ups.clear()
	if has_hit_lua:
		_apply_skill_hit_lua(ev, script_raised)
	# 時限の印は命中時の Lua の後、レベル上げの前（印の Lua の撃破の経験値もこの刻みに上がる）。
	if running and winner == -1 and not _timers.is_empty():
		_fire_timers(script_raised)
	# 召喚は印の後・レベル上げの前（§1.2 の 2。合図より前なので「召喚した」はこの刻みに出る）。
	if has_summons and winner == -1:
		_spawn_due_summons(ev)
	# 倒れたときの技（#2034）は召喚の後・レベル上げの前。撃った弾はこの後のコマから動く。
	if has_death_skills and winner == -1:
		_fire_death_skills(ev)
	if counts_growth:
		if not _exp_steal_types.is_empty():
			_apply_exp_steal(ev, script_raised)
		_apply_level_ups(script_raised)
		_apply_level_ups(growth.read_events(ev, self))
		if winner != -1:
			finish_growth()
	# 合図は印・レベル上げの後（#1539 §3.1 の 5）。刻みの始めに決着が付いていない、かつ今も決着していないときだけ。
	if has_hooks and winner == -1:
		_fire_hooks(ev, units_before)
	# 戦闘の AI の台本（#2438）は合図の後：着いた部隊を戻す → on_arrive → on_unit_down → ai.every。
	if has_ai and winner == -1:
		ai_scripts.after_step(ev)
	if not want_events:
		return
	for k in range(0, ev.size(), 5):
		var flags := int(ev[k + 3])
		match int(ev[k]):
			0: events.append({"type": "hit", "from": int(ev[k + 1]), "to": int(ev[k + 2]), "ranged": (flags & 1) != 0, "high": (flags & 2) != 0, "dmg": ev[k + 4]})
			1: events.append({"type": "death", "id": int(ev[k + 1])})
			2: events.append({"type": "promote", "squad": int(ev[k + 1]), "id": int(ev[k + 2])})


# Luaを書く効果だけマスクに入れ、既存の周期と耐性の計算をそのまま利用する。
# 狙われない（段階 S4 §3）：C++ は状態の定義の untargetable を add_effect_def で読む。ここでは画面の指示の判定用に番号を覚える。
#   古い戦闘ライブラリ（summon_units が無い）は狙われないを知らないので、使わずに1回警告する。
func _setup_untargetable() -> void:
	for index in effect_ids.size():
		if effect_defs[effect_ids[index]].get("untargetable", false) == true:
			_untargetable_defs[index] = true
	if not _untargetable_defs.is_empty() and not native.has_method(&"summon_units"):
		_untargetable_defs.clear()
		push_warning("この戦闘ライブラリは状態「狙われない」に対応していません。狙われない状態は効きません。")


func _setup_effect_period_lua() -> void:
	for index in effect_ids.size():
		var source: Variant = effect_defs[effect_ids[index]].get("period_lua", "")
		if source is String and not source.is_empty():
			_period_lua_sources.append([index, source])
	if _period_lua_sources.is_empty():
		return
	if not native.has_method("step_effect_pulses"):
		push_warning("この戦闘ライブラリでは状態効果の周期Luaを使えません。")
		return
	_period_lua_runner = EffectPeriodLua.new()
	for id: String in CombatSkill.on_hit_effect_ids(effect_defs):
		_period_lua_status_ids[id] = effect_ids.find(id)
	_period_lua_mask.resize(effect_ids.size())
	for entry in _period_lua_sources:
		var index: int = entry[0]
		_period_lua_mask[index] = 1
		var problem := _period_lua_runner.compile(index, entry[1])
		if not problem.is_empty():
			_period_lua_issues[index] = true
			push_warning("周期Lua（%s）: %s" % [effect_ids[index], problem])


# 今の対象への要求を覚え、ネイティブが効果を走査し終えてから適用する。
func _evaluate_effect_period_lua(effect: int, unit: int, at_tick: int, stacks: int, hp_value: float, maximum: float) -> float:
	var result := _period_lua_runner.evaluate(effect, hp_value, maximum, stacks, at_tick, _period_lua_status_ids)
	if not String(result.problem).is_empty():
		if not _period_lua_issues.has(effect):
			_period_lua_issues[effect] = true
			push_warning("周期Lua（%s）: %s" % [effect_ids[effect], result.problem])
		return 0.0
	var status: String = result.get("status", "")
	if not status.is_empty():
		_period_lua_status_queue.append(Vector2i(unit, _period_lua_status_ids[status]))
	return float(result.amount)


# 要求順に状態を適用する。倒れた対象はネイティブが除き、能力補正は次の刻みから計算する。
func _flush_effect_period_statuses() -> void:
	if _period_lua_status_queue.is_empty():
		return
	for request: Vector2i in _period_lua_status_queue:
		native.apply_effect(request.x, request.y, 1)
	_period_lua_status_queue.clear()


# 作者の条件がある兵種だけをネイティブの発動判定につなぐ。
func _setup_skill_cast_lua() -> void:
	_cast_lua_runner = null
	_cast_lua_mask.clear()
	_cast_lua_sources.clear()
	_cast_lua_programs.clear()
	_cast_lua_compile_issues.clear()
	_cast_lua_runtime_issues.clear()
	_cast_lua_compiled.clear()
	for index in types.size():
		_setup_skill_cast_type(index)


# 型 index の発動条件の Lua を組み立てる（同じ本文は1回だけ。後から足した型にも使う）。
func _setup_skill_cast_type(index: int) -> void:
	var source: Variant = types[index].get("cast_lua", "")
	# ⑨ 限度数 A（BATTLE-SUMMON-SKILLS §1.4）：欄 summon の技は発動条件の門で行を見る（Lua が無くても門を通す）。
	if types[index].has("summon_options") and native.has_method(&"step_author_lua"):
		if _cast_lua_mask.size() < types.size():
			_cast_lua_mask.resize(types.size())
		_cast_lua_mask[index] = 1
	if not source is String or source.is_empty():
		return
	_cast_lua_sources.append([index, source])
	if not native.has_method(&"step_author_lua"):
		if _cast_lua_sources.size() == 1:
			push_warning("この戦闘ライブラリでは技の発動条件のLuaを使えません。")
		return
	if _cast_lua_runner == null:
		_cast_lua_runner = SkillCastLua.new()
	if _cast_lua_mask.size() < types.size():
		_cast_lua_mask.resize(types.size())
	_cast_lua_mask[index] = 1
	if not _cast_lua_compiled.has(source):
		var key := str(index)
		var problem := _cast_lua_runner.compile(key, source)
		_cast_lua_compiled[source] = key if problem.is_empty() else ""
		if not problem.is_empty():
			push_warning("発動条件のLua（%s）: %s" % [type_ids[index], problem])
	var program: String = _cast_lua_compiled[source]
	if program.is_empty():
		_cast_lua_compile_issues.append(index)
	else:
		_cast_lua_programs[index] = program


# 発動直前の値を読む。失敗の警告は同じ本文につき戦闘で一度だけ出す。
#   caster は使い手の番号（7つ目の引数。古い戦闘ライブラリは渡さないので -1）。
func _evaluate_skill_cast_lua(type_index: int, at_tick: int, hp: float, maximum: float, target_hp: Variant, target_max: Variant,
		caster := -1) -> bool:
	var options: Variant = types[type_index].get("summon_options") if type_index >= 0 and type_index < types.size() else null
	if options is Dictionary:
		# ⑨ A：使い手が分からない（古いライブラリ）ときは数えを調べられないので使わない。
		if caster < 0:
			summons.warn_once("gate_caster", "この戦闘ライブラリでは召喚の限度数を調べられないため、召喚の設定がある技を使いません。")
			return false
		if summons.room(self, caster, type_index, options) <= 0:
			return false
		if not _cast_lua_programs.has(type_index) and not _cast_lua_compile_issues.has(type_index):
			return true
	var program: String = _cast_lua_programs.get(type_index, "")
	if program.is_empty():
		return false
	var result := _cast_lua_runner.evaluate(program, at_tick, hp, maximum, target_hp, target_max, _cast_lua_read, caster, type_index)
	var problem: String = result.problem
	if not problem.is_empty() and not _cast_lua_runtime_issues.has(program):
		_cast_lua_runtime_issues[program] = true
		push_warning("発動条件のLua（%s）: %s" % [type_ids[type_index], problem])
	return bool(result.allowed)


# 発動条件の Lua の読み取り（今は summon_count だけ。§1.4 B）。
func _cast_lua_read(kind: String, unit: int, extra: Variant) -> Variant:
	if kind == "summon_count":
		return _summon_count(unit, extra)
	return null


# ⑨ B：summon_count{what, by, span, unit, skill}。誤りは文字列で返す（Lua が error にする）。
#   extra.skill_type はその Lua の技の型（skill を省いたときの「この技」）。
func _summon_count(caster: int, spec: Variant) -> Variant:
	if not spec is Dictionary:
		return "summon_count には欄の表 {...} を渡してください"
	if not ["uses", "spawned", "alive"].has(spec.get("what")):
		return "summon_count の what は uses・spawned・alive のどれかです"
	if not BattleSummons.BYS.has(spec.get("by")):
		return "summon_count の by は skill・caster・squad・side・field のどれかです"
	var span: Variant = spec.get("span", "battle")
	if span == "forever" and spec.get("what") == "alive":
		return "summon_count の alive は forever と組めません"
	if span != "battle" and span != "forever":
		return "summon_count の span は battle か forever です"
	var who: Variant = spec.get("unit", caster)
	if not _whole_in(who, 0, n - 1):
		return "summon_count の unit はユニット番号です"
	var skill := ""
	if spec.has("skill"):
		if not spec.skill is String or String(spec.skill).is_empty():
			return "summon_count の skill は技IDです"
		skill = String(spec.skill)
	elif Growth.is_number(spec.get("skill_type")):
		skill = summon_skill_key(int(spec.skill_type))
	return summons.count(self, String(spec.what), String(spec.by), int(who), skill, String(span))


# 同じ本文は戦闘ごとに一度だけ組み立て、命中通知から隊長の型で引く。
func _setup_skill_hit_lua() -> void:
	_skill_hit_runner = null
	_skill_hit_programs.clear()
	_skill_hit_problems.clear()
	_skill_hit_sources.clear()
	_skill_hit_effects.clear()
	_exp_steal_types.clear()
	_hook_own_ons.clear()
	_hook_own_state.clear()
	_skill_hit_compiled.clear()
	for type_number in types.size():
		_setup_skill_hit_type(type_number)


# 型 type_number の命中時・印・戻る直前・合図・設置の Lua を登録する（後から足した型にも使う）。
func _setup_skill_hit_type(type_number: int) -> void:
	var definition: Dictionary = types[type_number]
	var steal: Variant = definition.get("exp_steal", 0)
	if Growth.is_number(steal) and float(steal) > 0.0:
		_exp_steal_types[type_number] = float(steal)
	var source: Variant = definition.get("on_hit_lua", "")
	if source is String and not source.is_empty() and _has_hit_lua_route(definition):
		_skill_hit_sources.append([type_number, source])
		_register_skill_hit_program(type_number, 0, source, _skill_hit_compiled)
	# 印の Lua（#1468 段階B）：その技の Lua が付けた時限の印の時刻が来たときに動く。
	var timer_body: Variant = definition.get("timer_lua", "")
	if timer_body is String and not timer_body.is_empty() and _has_hit_lua_route(definition):
		_skill_hit_sources.append([type_number, timer_body, "timer"])
		_register_skill_hit_program(type_number, TIMER_LUA_CHANNEL, timer_body, _skill_hit_compiled, "印のLua")
	# 戻る直前の Lua（#1468 段階C）：その技の Lua が rewind_save で作った保存へ実際に戻る刻みに、戻る前の戦場で1回動く。
	var rewind_body: Variant = definition.get("rewind_lua", "")
	if rewind_body is String and not rewind_body.is_empty() and _has_hit_lua_route(definition):
		_skill_hit_sources.append([type_number, rewind_body, "rewind"])
		_register_skill_hit_program(type_number, REWIND_LUA_CHANNEL, rewind_body, _skill_hit_compiled, "戻る直前のLua")
	# 合図の Lua（技の欄 hooks、#1539）：n 行目はチャンネル HOOK_LUA_CHANNEL + n。呼ぶのは合図の係だけ。
	var hook_entries: Variant = definition.get("hooks", [])
	if hook_entries is Array:
		for slot in mini((hook_entries as Array).size(), BattleHooks.ENTRY_LIMIT):
			var hook_body: Variant = hook_entries[slot].get("lua", "") if hook_entries[slot] is Dictionary else ""
			if hook_body is String and not hook_body.is_empty():
				_skill_hit_sources.append([type_number, hook_body, "hook", slot])
				_register_skill_hit_program(type_number, HOOK_LUA_CHANNEL + slot, hook_body, _skill_hit_compiled, "合図のLua")
				if hook_entries[slot].has("on"):
					var hook_id := BattleHooks.resolve(hook_entries[slot].on)
					_hook_own_ons[hook_id] = true
					if BattleHooks.STATE_IDS.has(hook_id):
						var own_params: Variant = BattleHooks.entry_params(hook_entries[slot])
						if own_params != null:
							if not _hook_own_state.has(type_number):
								_hook_own_state[type_number] = []
							_hook_own_state[type_number].append([slot, hook_id, own_params])
	var followup: Variant = definition.get("impact_field_lua", "")
	if followup is String and not followup.is_empty() and native.has_method("set_unit_type_impact_field_effect"):
		_skill_hit_sources.append([type_number, followup, "impact_field"])
		_register_skill_hit_program(type_number, 1, followup, _skill_hit_compiled)
	var range_end: Variant = definition.get("range_end_field_lua", "")
	if range_end is String and not range_end.is_empty():
		_skill_hit_sources.append([type_number, range_end, "range_end_field"])
		_register_skill_hit_program(type_number, 2, range_end, _skill_hit_compiled)
	var flight: Variant = definition.get("flight_field_lua", "")
	if flight is String and not flight.is_empty():
		_skill_hit_sources.append([type_number, flight, "flight_field"])
		_register_skill_hit_program(type_number, 3, flight, _skill_hit_compiled)
	var child: Variant = definition.get("homing_child_lua", "")
	if child is String and not child.is_empty():
		_skill_hit_sources.append([type_number, child, "homing_child"])
		_register_skill_hit_program(type_number, 4, child, _skill_hit_compiled)
	var option_lua: Array = definition.get("homing_child_option_lua", [])
	for slot in option_lua.size():
		var body: String = option_lua[slot]
		if not body.is_empty():
			_skill_hit_sources.append([type_number, body, "homing_child_slot", slot])
			_register_skill_hit_program(type_number, 5 + slot, body, _skill_hit_compiled)

	var groups: Dictionary = definition.get("field_options", {})
	for channel in CombatSkill.FIELD_OPTION_BRANCHES.size():
		var group: Dictionary = groups.get(CombatSkill.FIELD_OPTION_BRANCHES[channel], {})
		var bodies: Array = group.get("lua", [])
		for slot in bodies.size():
			var body: String = bodies[slot]
			if not body.is_empty():
				_skill_hit_sources.append([type_number, body, "field_option", channel, slot])
				_register_skill_hit_program(type_number, _field_option_lua_channel(channel, slot), body, _skill_hit_compiled)

	var terminal: Dictionary = definition.get("homing_terminal_child_lua", {})
	for slot: int in terminal:
		var body: String = terminal[slot]
		_skill_hit_sources.append([type_number, body, "terminal_homing_child", slot])
		_register_skill_hit_program(type_number, _child_lua_channel(slot), body, _skill_hit_compiled)

	var metadata: Array = definition.get("homing_chain_metadata", [])
	for chain_slot in metadata.size():
		var body: String = metadata[chain_slot].lua
		if not body.is_empty():
			_skill_hit_sources.append([type_number, body, "homing_chain", chain_slot])
			_register_skill_hit_program(type_number, 64 + chain_slot, body, _skill_hit_compiled)


# 作者の技を読めるDLLでだけ、既存の命中イベントにLuaをつなぐ。
func _has_hit_lua_route(definition: Dictionary) -> bool:
	if definition.get("ally_buff") is Dictionary:
		return native.has_method(&"get_buff_events")
	if not bool(definition.get("ranged", false)):
		var strike: Variant = definition.get("fixed_strike")
		return strike is Dictionary and float(strike.get("duration", 0.0)) > 0.0 \
			and native.has_method(&"get_fixed_strikes")
	for kind: String in CombatSkill.ON_HIT_KINDS:
		if kind != "fixed_strike" and definition.has(kind) and native.has_method(CombatSkill.native_method(kind)):
			return true
	return false


# 同じ本文は一度だけ組み立て、元の技と派生の設置を書いた場所ごとに結び付ける。
#   label は誤りの文の頭（省略すると命中時・かけたときの Lua）。
func _register_skill_hit_program(type_number: int, channel: int, source: String, compiled: Dictionary, label := "") -> void:
	if not native.has_method("apply_effect") or not native.has_method("get_fixed_units"):
		return
	if _skill_hit_runner == null:
		_skill_hit_runner = SkillHitLua.new()
		_skill_hit_effects = CombatSkill.on_hit_effect_ids(effect_defs)
	if not compiled.has(source):
		var key := str(compiled.size())
		var title := label
		if title.is_empty():
			title = "かけたときのLua" if types[type_number].get("ally_buff") is Dictionary else "命中時のLua"
		var problem := _skill_hit_runner.compile(key, source, title)
		compiled[source] = key if problem.is_empty() else ""
		if not problem.is_empty():
			push_warning("%s（%s）: %s" % ["命中時のLua" if label.is_empty() else label, type_ids[type_number], problem])
	var program: String = compiled[source]
	if not program.is_empty():
		_skill_hit_programs[Vector2i(type_number, channel)] = program


# 実命中を順番に評価する。派生した設置は設置技自身のLuaを使う。
func _apply_skill_hit_lua(raw: PackedFloat32Array, exp_raised: Array = []) -> void:
	const HIT_RANGED := 1
	var fixed := PackedByteArray()
	var profiles := PackedInt32Array()
	if not _scripted_skill_types.is_empty():
		profiles = native.get_event_cast_profiles()
	for row in range(0, raw.size(), 5):
		if int(raw[row]) == EV_BUFF:
			_apply_buff_lua(raw, row, profiles, exp_raised)
			continue
		if int(raw[row]) != 0:
			continue
		var flags := int(raw[row + 3])
		if (flags & HIT_SECONDARY) != 0:
			continue
		var source := int(raw[row + 1])
		var target := int(raw[row + 2])
		if alive[target] == 0 or team[target] == team[source]:
			continue
		var source_type := utype[source]
		var index := row / 5
		if index < profiles.size() and profiles[index] >= 0:
			source_type = profiles[index]
		if types[source_type].get("ally_buff") is Dictionary:
			continue
		var channel := int((flags & HIT_IMPACT_FIELD) != 0)
		if (flags & HIT_HOMING_CHILD) != 0:
			channel = _child_lua_channel(homing_child_slot(flags))
		elif (flags & HIT_FLIGHT_FIELD) != 0:
			channel = 3
		elif (flags & HIT_RANGE_END_FIELD) != 0:
			channel = 2
		if (flags & HIT_IMPACT_FIELD) != 0:
			var slot := homing_child_slot(flags)
			if slot >= 0:
				channel = _field_option_lua_channel(channel - 1, slot)
		var nested := homing_chain_slot(flags)
		if nested >= 0:
			channel = 64 + nested
		var program: String = _skill_hit_programs.get(Vector2i(source_type, channel), "")
		if program.is_empty():
			continue
		# 固定点の槍を持つ近接型では、ネイティブの近接命中はその槍の成立からだけ届く。
		var ranged := bool(types[source_type].get("ranged", false))
		var attack_flags := HIT_IMPACT_ONLY | HIT_RANGED
		var matches := (flags & attack_flags) == (attack_flags if ranged else 0)
		if not matches:
			continue
		if fixed.is_empty():
			fixed = native.get_fixed_units()
		if fixed[target] != 0:
			continue
		var result := _skill_hit_runner.evaluate(program, raw[row + 4], tick, _skill_hit_effects, source, target,
			_hit_lua_read, _lua_context("hit", {}, source_type))
		var remove: String = result.get("remove", "")
		if not remove.is_empty() and not native.has_method("remove_effect"):
			result.problem = "この戦闘ライブラリでは指定した状態を解除できません。"
		if not String(result.problem).is_empty() and not _skill_hit_problems.has(program):
			_skill_hit_problems[program] = true
			push_warning("命中時のLua（%s）: %s" % [type_ids[source_type], result.problem])
		if not String(result.problem).is_empty():
			continue
		_apply_lua_result(result, source, target, source_type, exp_raised)


# 補助の技をかけたときの Lua（#1383）：かかった1人ずつ、命中時と同じ形で動かす（hit_damage() は 0）。
func _apply_buff_lua(raw: PackedFloat32Array, row: int, profiles: PackedInt32Array, exp_raised: Array) -> void:
	var source := int(raw[row + 1])
	var target := int(raw[row + 2])
	if source < 0 or target < 0 or source >= n or target >= n or alive[target] == 0:
		return
	var source_type := utype[source]
	var index := row / 5
	if index < profiles.size() and profiles[index] >= 0:
		source_type = profiles[index]
	var program: String = _skill_hit_programs.get(Vector2i(source_type, 0), "")
	if program.is_empty():
		return
	var result := _skill_hit_runner.evaluate(program, 0.0, tick, _skill_hit_effects, source, target, _hit_lua_read,
		_lua_context("buff", {}, source_type))
	var remove: String = result.get("remove", "")
	if not remove.is_empty() and not native.has_method("remove_effect"):
		result.problem = "この戦闘ライブラリでは指定した状態を解除できません。"
	if not String(result.problem).is_empty():
		if not _skill_hit_problems.has(program):
			_skill_hit_problems[program] = true
			push_warning("かけたときのLua（%s）: %s" % [type_ids[source_type], result.problem])
		return
	_apply_lua_result(result, source, target, source_type, exp_raised)


# 正常に終わった技の Lua（命中時・かけたとき・印）の要求を、#1468 §2.2 の順に適用する：
#   apply_status/remove_status → status_* → unit_damage/unit_heal → exp_* → skill_seal/unseal → timer_* → rewind_save。
#   source はその Lua の hit_attacker、target は hit_target、type_number はその Lua の技の型。
func _apply_lua_result(result: Dictionary, source: int, target: int, type_number: int, exp_raised: Array) -> void:
	var remove: String = result.get("remove", "")
	if not remove.is_empty():
		native.remove_effect(target, effect_ids.find(remove))
	elif not String(result.effect).is_empty():
		native.apply_effect(target, effect_ids.find(result.effect), 1)
	_apply_status_requests(result.get("status", []))
	_apply_hp_requests(result.get("hp", []), source, exp_raised)
	_apply_exp_requests(result.get("exp", []), exp_raised)
	_apply_seal_requests(result.get("seals", []))
	_apply_timer_requests(result.get("timers", []), source, type_number)
	_request_rewind_save_from_lua(result, source, type_number)
	_apply_watch_requests(result.get("watches", []), source, type_number)
	_apply_fire_requests(result.get("fires", []), source, type_number)
	summons.apply_limit_adds(self, result.get("summon_limits", []))
	unit_skills.apply(self, result.get("skill_changes", []))
	var object_rows: Variant = result.get("objects")
	if object_rows is Array and not (object_rows as Array).is_empty():
		structures.lua_apply(object_rows)   # 置いた物を止める・壊す・状態を変える（#3120）


# 倒れた人（EV_DEATH）の型に death_skill があれば、その技を倒れた所から撃つ（#2034）。倒れた順に撃つ。
#   技が無い・登録できないときは1回だけ警告して、その技は以後撃たない。
func _fire_death_skills(ev: PackedFloat32Array) -> void:
	for k in range(0, ev.size(), 5):
		if int(ev[k]) != 1:
			continue
		var unit := int(ev[k + 1])
		if unit < 0 or unit >= utype.size() or not _death_skill_types.has(utype[unit]):
			continue
		var id: String = _death_skill_types[utype[unit]]
		if _death_skill_bad.has(id):
			continue
		var part := _death_skill_part(id)
		if part >= 0:
			native.fire_classic_part(part, unit, -1, -1, true, true)   # 倒れたときの技：倒れていても召喚できる（#2244）
			classic_enabled = true


# death_skill の技の始めの部品の番号（使えなければ −1）。
func _death_skill_part(id: String) -> int:
	if not native.has_method(&"fire_classic_part"):
		return -1
	# 技の ID なら始めの部品（「技#部品」）を撃つ。「技#部品」と書いてあればその部品。
	var ref := id
	if not "#" in id and _classic_skills.get(id) is Dictionary:
		ref = "%s#%s" % [id, String(_classic_skills[id].get("entry", ""))]
	# 召喚の部品の兵種（add・add2）を番号にするため、兵種の表を渡す（#2244。渡さないと召喚の兵種が抜ける）。
	var made := CombatSkill.Classic.fire_graph(ref, _classic_skills, _classic_ref_index, _vt_attr_index, _classic_unit_index())
	if made.has("fixed"):
		return int(made.fixed)
	if made.has("key"):
		var part: int = native.add_classic_lua_graph(made.key, made.parts, made.links)
		if part >= 0:
			# 召喚を含む倒れたときの技なら、呼ばれたユニットの強さ（レベル）を入れる係を動かす。
			for fields: Dictionary in made.parts:
				if int(fields.get("summon_type", -1)) >= 0 or not (fields.get("summon_list", PackedInt32Array()) as PackedInt32Array).is_empty():
					_classic_summons = true
					_read_summon_sources = native.has_method("get_summon_sources")
					break
			var looks: Array = made.get("looks", [])
			for k in looks.size():
				_note_classic_look(part + k, looks[k])
			return part
	_death_skill_bad[id] = true
	push_warning("倒れたときの技 %s を撃てません。%s" % [id, String(made.get("problem", ""))])
	return -1


# 兵種 ID → 型の番号（同じ ID が複数あれば先の型）。原作式の召喚の兵種に使う。
func _classic_unit_index() -> Dictionary:
	var index := {}
	for i in range(type_ids.size() - 1, -1, -1):
		index[type_ids[i]] = i
	return index


# 原作式の技の fire の要求（#1496）を書いた順に出す。部品は C++ の部品の表に足し（同じ組は1回だけ）、
#   source（その Lua の hit_attacker）から撃つ。形の誤りは Lua の問題と同じく1回だけ警告して捨てる。
func _apply_fire_requests(rows: Variant, source: int, type_number: int) -> void:
	if not rows is Array or (rows as Array).is_empty():
		return
	if not native.has_method(&"fire_classic_part"):
		if not _classic_fire_warned:
			_classic_fire_warned = true
			push_warning("この戦闘ライブラリでは Lua の fire（原作式の技）を使えません。")
		return
	for row: Variant in rows:
		if not row is Array or row.size() != 4:
			continue
		var made := CombatSkill.Classic.fire_graph(row[1], _classic_skills, _classic_ref_index, _vt_attr_index)
		var part := -1
		if made.has("fixed"):
			part = int(made.fixed)
		elif made.has("key"):
			part = native.add_classic_lua_graph(made.key, made.parts, made.links)
			if part >= 0:
				var looks: Array = made.get("looks", [])
				for k in looks.size():
					_note_classic_look(part + k, looks[k])
			if part < 0:
				made["problem"] = "Lua で作った部品をこれ以上足せません（1戦闘 2048 個まで）。"
			elif not (made.unknown as Array).is_empty():
				_fire_warn("shot の知らない欄 %s は使われません。" % ", ".join(made.unknown), type_number)
		if made.has("problem"):
			_fire_warn(String(made.problem), type_number)
			continue
		native.fire_classic_part(part, source, int(row[3]), int(row[2]))
		classic_enabled = true


# 部品の番号 number の見た目の欄を覚える（classic_part_looks）。番号が飛んでも入るよう、足りない分は空で埋める。
func _note_classic_look(number: int, fields: Variant) -> void:
	if number < 0 or not fields is Dictionary:
		return
	if number > 65535:
		classic_extra_looks[number] = fields
	else:
		if classic_part_looks.size() <= number:
			classic_part_looks.resize(number + 1)
		classic_part_looks[number] = fields
	if is_same(fields.get("vt_native_anime_clock"), true):
		classic_native_anime_parts[number] = true
	else:
		classic_native_anime_parts.erase(number)
	if DropShakeLooks.shake_on_drop_landing(fields):
		classic_drop_landing_parts[number] = true
	else:
		classic_drop_landing_parts.erase(number)


func _fire_warn(problem: String, type_number: int) -> void:
	var label: String = type_ids[type_number] if type_number >= 0 and type_number < type_ids.size() else ""
	if _skill_hit_problems.has("fire:" + label + problem):
		return
	_skill_hit_problems["fire:" + label + problem] = true
	push_warning("Lua の fire（%s）: %s" % [label, problem])


# 封印・体力の要求を使えるか（段階A の戦闘ライブラリがあるか）。無ければ1戦闘1回だけ警告し、要求は捨てる（#1468 §7）。
func _seal_hp_ready() -> bool:
	if _native_seal_hp:
		return true
	if not _seal_hp_warned:
		_seal_hp_warned = true
		push_warning("この戦闘ライブラリでは技の封印／Lua の体力の変更を使えません。")
	return false


# unit_damage・unit_heal の要求（#1468 段階D §1.5）を書いた順に適用する。範囲外・倒れた人は黙って捨てる。建物にも効く。
#   適用した人の体力・生死の写し（hp・alive）だけを読み直し、同じ刻みの後の Lua が古い値で動かないようにする。
#   経験値は source（その Lua の hit_attacker）を当てた人・使い手として、普通の命中・撃破・回復と同じ数え方で数える。
func _apply_hp_requests(rows: Variant, source: int, raised: Array) -> void:
	if not rows is Array or (rows as Array).is_empty() or not _seal_hp_ready():
		return
	for row: Variant in rows:
		if not row is Array or row.size() != 3:
			continue
		var unit := int(row[1])
		var amount := float(row[2])
		if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0 or not (amount > 0.0):
			continue
		var damage: bool = row[0] == "damage"
		var changed := float(native.adjust_unit_hp(unit, -amount if damage else amount))
		if changed == 0.0:
			continue
		var all_hp: PackedFloat32Array = native.get_hp()
		if unit < all_hp.size() and unit < hp.size():
			hp[unit] = all_hp[unit]
		var killed := false
		if damage:
			var all_alive: PackedByteArray = native.get_alive()
			if unit < all_alive.size():
				alive[unit] = all_alive[unit]
			killed = alive[unit] == 0
		if damage and _hooks_collecting():
			_hook_damage.append([source, unit, absf(changed), killed])
		_count_lua_hp_exp(source, unit, amount if damage else changed, damage, killed, raised)


# Lua の体力の変更を経験値の係に通す（成長が無効な戦闘・使い手が範囲外なら何もしない）。
#   ダメージは [命中, 当てた人, 相手, HIT_SCRIPT, 量]（倒れたら [撃破, 相手, 0, 0, 0] も）。同じ陣営どうしは経験値の係が数えない。
#   回復は既存の回復の技と同じ [回復, 使い手, 相手, 0, 増えた量]。回復の技は味方にしかかからないので、同じ陣営のときだけ数える。
func _count_lua_hp_exp(source: int, unit: int, amount: float, damage: bool, killed: bool, raised: Array) -> void:
	if growth == null or source < 0 or source >= n:
		return
	var rows := PackedFloat32Array()
	if damage:
		rows.append_array([BattleGrowth.EV_HIT, source, unit, HIT_SCRIPT, amount])
		if killed:
			rows.append_array([BattleGrowth.EV_DEATH, unit, 0, 0, 0])
	elif team[source] == team[unit]:
		rows.append_array([BattleGrowth.EV_HEAL, source, unit, 0, amount])
	if rows.is_empty():
		return
	for unit_raised: int in growth.count_events(rows, self):
		if not raised.has(unit_raised):
			raised.append(unit_raised)


# skill_seal・skill_unseal の要求（#1468 段階D §1.4）を書いた順に適用する。範囲外は捨てる。倒れた人にも付けられる。
#   封印の表（_skill_seals）を変え、C++ の印も同じにする。回数は数えない（2回封じても1回の解除で戻る）。
func _apply_seal_requests(rows: Variant) -> void:
	if not rows is Array or (rows as Array).is_empty() or not _seal_hp_ready():
		return
	for row: Variant in rows:
		if not row is Array or row.size() != 2:
			continue
		var unit := int(row[1])
		if unit < 0 or unit >= n:
			continue
		if row[0] == "seal":
			_skill_seals[unit] = true
			native.set_unit_skill_sealed(unit, true)
		elif row[0] == "unseal":
			_skill_seals.erase(unit)
			native.set_unit_skill_sealed(unit, false)


# 封印の表を C++ へ全部入れ直す。C++ の封印はチェックポイントに入らないので、復元（巻き戻し・途中保存の読み込み）のたびに呼ぶ。
func _push_skill_seals() -> void:
	if _skill_seals.is_empty() or not native.has_method("set_unit_skill_sealed"):
		return
	for unit: int in _sorted_skill_seals():
		native.set_unit_skill_sealed(unit, true)


# 封印した人の番号を小さい順に（途中保存の skill_seals と入れ直しの順番）。
func _sorted_skill_seals() -> PackedInt32Array:
	var units := PackedInt32Array(_skill_seals.keys())
	units.sort()
	return units


# u の技が封じられているか（Lua の skill_sealed）。
func skill_sealed(unit: int) -> bool:
	return _skill_seals.has(unit)


# 技の Lua に渡す場所と時計（#1468）。now は C++ の刻み、rate は1秒の刻み数。extra は印の Lua の値など。
#   type_number はその Lua の技の型番号。型に合図 hooks があれば、watch が引く名前の一覧と技の ID を足す（#1539）。
func _lua_context(place: String, extra := {}, type_number := -1) -> Dictionary:
	var context := {"place": place, "now": native_tick, "rate": rate()}
	context.merge(extra, true)
	if type_number >= 0:
		context["skill_type"] = type_number
	if type_number >= 0 and type_number < types.size() and type_number < type_ids.size():
		var entries: Variant = types[type_number].get("hooks")
		if entries is Array and not (entries as Array).is_empty():
			var names: Array = []
			for entry: Variant in entries:
				if entry is Dictionary and entry.has("name"):
					names.append(String(entry.name))
			context["hook_names"] = names
			context["hook_skill"] = type_ids[type_number]
	return context


# 時限の印の要求（#1468 段階B §1.3）を書いた順に適用する。source は印を付けた人（その Lua の hit_attacker）、
#   type_number はその Lua の技の型（印の Lua はこの技の timer_lua）。倒れた人・範囲外への印は黙って捨てる。
func _apply_timer_requests(rows: Variant, source: int, type_number: int) -> void:
	if not rows is Array or type_number < 0 or type_number >= type_ids.size():
		return
	for row: Variant in rows:
		if not row is Array or row.size() < 3:
			continue
		var unit := int(row[1])
		var label := String(row[2])
		if row[0] == "clear":
			_timers.remove(unit, label)
			continue
		if row[0] != "set" or row.size() < 4:
			continue
		if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0:
			continue
		_timers.put(unit, label, int(row[3]), source, type_ids[type_number], type_number)


# 時刻が来た時限の印（#1468 段階B §1.3）を at → seq の順に外し、その技の印の Lua を動かす（1刻み FIRE_LIMIT 件まで）。
#   印の付いた人が倒れていれば動かさずに外す。技に印の Lua が無ければ外すだけ。付けた人の生死は見ない。
func _fire_timers(exp_raised: Array) -> void:
	var fired := 0
	while fired < BattleTimers.FIRE_LIMIT:
		var due := _timers.pop_due(native_tick)
		if due.is_empty():
			return
		var unit := int(due.unit)
		if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0:
			continue
		# 型番号で引く（人材の技の型は元の兵種と同じIDで別の番号のため、IDで引き直さない。#1489）。
		var type_number := int(due.get("type", -1))
		if type_number < 0 or type_number >= type_ids.size():
			continue
		var program: String = _skill_hit_programs.get(Vector2i(type_number, TIMER_LUA_CHANNEL), "")
		if program.is_empty() or _skill_hit_runner == null:
			continue
		fired += 1
		var source := int(due.source)
		var result := _skill_hit_runner.evaluate(program, 0.0, tick, _skill_hit_effects, source, unit, _hit_lua_read,
			_lua_context("timer", {"timer_unit": unit, "timer_source": source, "timer_name": String(due.name)}, type_number))
		var remove: String = result.get("remove", "")
		if not remove.is_empty() and not native.has_method("remove_effect"):
			result.problem = "この戦闘ライブラリでは指定した状態を解除できません。"
		if not String(result.problem).is_empty():
			if not _skill_hit_problems.has("timer:" + program):
				_skill_hit_problems["timer:" + program] = true
				push_warning("印のLua（%s）: %s" % [type_ids[type_number], result.problem])
			continue
		_apply_lua_result(result, source, unit, type_number, exp_raised)


# ---- 合図（#1539 段階 H1、仕様 docs/codex/tasks/BATTLE-HOOKS.md） ----

# 合図の係を通す必要があるか：見張り・持ち越しのどれかがある、または型に常に効く合図がある。
#   使った回数（used）だけが残っている間は通さない（used は常に効く合図が出たときだけ読むため）。
func _hooks_active() -> bool:
	return not _hooks.list.is_empty() or not _hooks.queue.is_empty() or not _hook_own_ons.is_empty()


# 見張られている人の集合を作る（watch の対象 → 常に効く合図を持つ型の人。番号の順に入れる）。
func _hook_watched_units() -> Dictionary:
	var result := {}
	for row: Dictionary in _hooks.list:
		result[int(row.unit)] = true
	if not _hook_own_ons.is_empty():
		for unit in mini(n, utype.size()):
			for type_number: int in _hook_own_types(unit):
				if types[type_number].get("hooks") is Array:
					result[unit] = true
	return result


# 出来事の記録（Lua の体力・レベル上げ）を取っておく必要があるか。
func _hooks_collecting() -> bool:
	return (not _hooks.list.is_empty() or not _hook_own_ons.is_empty()) and _hook_damage.size() < BattleHooks.CARRY_LIMIT


# 型 type_number の hooks の、名前が hook_name の行の番号。無ければ -1。
func _hook_index(type_number: int, hook_name: String) -> int:
	if type_number < 0 or type_number >= types.size():
		return -1
	return BattleHooks.entry_index(types[type_number].get("hooks"), hook_name)


# skill（型ID）の型のうち、名前 hook_name の行を持つものの番号。優先する型 prefer（見張る人の型）が合えばそれ。無ければ -1。
func _hook_type_for(skill: String, hook_name: String, prefer: int) -> int:
	if prefer >= 0 and prefer < type_ids.size() and type_ids[prefer] == skill and _hook_index(prefer, hook_name) >= 0:
		return prefer
	for t in type_ids.size():
		if type_ids[t] == skill and _hook_index(t, hook_name) >= 0:
			return t
	return -1


# 秒を刻みに直す（切り上げ。小数の誤差で1刻み延びないよう、ごく小さな端は切り捨てる。最低1刻み）。
func _hook_seconds_to_ticks(seconds: float) -> int:
	var raw := seconds * float(rate())
	var whole := int(floorf(raw))
	if raw - float(whole) > 1e-9:
		whole += 1
	return maxi(1, whole)


# watch・unwatch の要求（#1539 §2.2）を書いた順に適用する。source は見張る人（その Lua の hit_attacker）、
#   type_number はその Lua の技の型（見張りは技の ID type_ids[type_number] に結び付く）。倒れた人・範囲外・知らない名前は黙って捨てる。
func _apply_watch_requests(rows: Variant, source: int, type_number: int) -> void:
	if not rows is Array or type_number < 0 or type_number >= type_ids.size():
		return
	var skill := type_ids[type_number]
	for row: Variant in rows:
		if not row is Array or row.size() < 3:
			continue
		var unit := int(row[1])
		if row[0] == "unwatch":
			_hooks.remove(unit, skill, String(row[2]))
			continue
		if row[0] != "watch" or (row.size() != 6 and row.size() != 7):
			continue
		if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0:
			continue
		var on := String(row[2])
		var hook_name := String(row[3])
		if BattleHooks.resolve(on) != on or _hook_index(type_number, hook_name) < 0:
			continue
		var params: Variant = BattleHooks.normalize_params(on, row[6] if row.size() == 7 else {})
		if params == null:
			continue
		var seconds := float(row[5])
		var until := 0 if seconds <= 0.0 else native_tick + _hook_seconds_to_ticks(seconds)
		if _hooks.put(unit, on, hook_name, skill, source, clampi(int(row[4]), 0, BattleHooks.TIMES_MAX), until, params):
			if BattleHooks.STATE_IDS.has(on):
				_hook_fill_baseline(unit)
			elif on == "cast":
				_hook_enable_cast()


# この刻みの合図（§3.1 の 5）：起きた出来事を決まった順に集め、当てはまる登録と組にして持ち越しの列の後ろへ入れ、
#   前の刻みから持ち越した分を先に FIRE_LIMIT 回まで Lua を動かす。Lua の中で起きた出来事は次の刻みの列に入れる。
#   ev は C++ の出来事、units_before はこの刻みの始めのユニット数。
func _fire_hooks(ev: PackedFloat32Array, units_before: int) -> void:
	if _skill_hit_runner == null:
		_hook_damage.clear()
		_hook_levelups.clear()
		return
	var interest := _hooks.watched_ons()
	interest.merge(_hook_own_ons)
	_hook_units = _hook_watched_units()
	var events := _collect_hook_events(ev, units_before, interest)
	for event: Dictionary in events:
		_hooks_enqueue(event)
	# 様子の合図（§3.1 の 5-1 の (e)）。見張られる人の番号の小さい順。
	if _hook_has_state_regs():
		_hook_state_pass(true)
	elif not _hook_prev.is_empty():
		_hook_prev.clear()
	var raised: Array = []
	var next_index := _run_hook_queue(raised)
	var rest: Array[Dictionary] = []
	for i in range(next_index, _hooks.queue.size()):
		rest.append(_hooks.queue[i])
	_hooks.queue = rest
	# Lua が作った経験値のレベル上げ。growth.level_ups には今の刻みの前の分も残っているので空にしてから知らせる。
	if growth != null and not raised.is_empty():
		_apply_level_ups(raised)
	# 合図の Lua の中で起きた出来事（unit_damage・レベル上げ）は次の刻みに回す：今の登録と組にして持ち越しの列の後ろへ。
	if not _hook_damage.is_empty() or not _hook_levelups.is_empty():
		var late_interest := _hooks.watched_ons()
		late_interest.merge(_hook_own_ons)
		_hook_units = _hook_watched_units()
		for event: Dictionary in _collect_hook_events(PackedFloat32Array(), n, late_interest, true):
			_hooks_enqueue(event)
	if _hooks.queue.size() > BattleHooks.CARRY_LIMIT:
		_hooks.queue.resize(BattleHooks.CARRY_LIMIT)
		_hook_carry_overflow()
	_hook_state_seq = _hooks.seq
	_commit_battle_events()


# 起きた出来事を決まった順に並べる（§3.1 の 5-1）：(a) C++ の出来事の順、(b) Lua の unit_damage、(c) 召喚した、(d) レベルが上がった。
#   interest にある合図だけ作る。倒れた人の見張りを外す印（"drop"）は見張りがあるとき常に付ける。
#   only_pending が真なら (b)(d) だけ（Lua の中で起きた分）。
func _collect_hook_events(ev: PackedFloat32Array, units_before: int, interest: Dictionary, only_pending := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var drop := not _hooks.list.is_empty()
	if not only_pending:
		var want_hit: bool = interest.has("attacked") or interest.has("hit")
		var want_cast: bool = interest.has("cast")
		var want_endured: bool = interest.has("endured")
		var profiles := PackedInt32Array()
		if (want_hit and not _scripted_skill_types.is_empty()) or want_cast:
			profiles = native.get_event_cast_profiles()
		var last_hit := {}    # 倒れた者 → 同じ刻みで最後に当てた者（経験値の撃破と同じ決まり）
		for row in range(0, ev.size(), 5):
			var kind := int(ev[row])
			var a := int(ev[row + 1])
			var b := int(ev[row + 2])
			if kind == 0:
				if a < 0 or b < 0 or a >= n or b >= n:
					continue
				last_hit[b] = a
				if want_hit:
					var source_type := utype[a]
					var index := row / 5
					if index < profiles.size() and profiles[index] >= 0:
						source_type = profiles[index]
					var detail := type_ids[source_type] if source_type >= 0 and source_type < type_ids.size() else ""
					_hook_hit_events(out, interest, a, b, float(ev[row + 4]), detail)
			elif kind == 1:
				if a < 0 or a >= n:
					continue
				_hook_fall_events(out, interest, a, int(last_hit.get(a, -1)), drop)
			elif kind == EV_CAST:
				# 技を使った：a=使った人、b=狙った相手（無ければ -1）。技の ID は型（cast_profile）の ID（当てた技の ID と同じ決まり）。
				var index := row / 5
				if not want_cast or a < 0 or a >= n or not _hook_units.has(a) or index >= profiles.size():
					continue
				var cast_type := profiles[index]
				var cast_detail := type_ids[cast_type] if cast_type >= 0 and cast_type < type_ids.size() else ""
				out.append({"on": "cast", "unit": a, "other": b if b >= 0 and b < n else -1, "amount": 0, "detail": cast_detail})
			elif kind == EV_ENDURE:
				if want_endured:
					_hook_endure_event(out, a, b, int(last_hit.get(a, -1)))
		_hook_native_cursor = ev.size()
	if not only_pending:
		_hook_summon_events(out, interest, units_before)
	# Lua の unit_damage が作った出来事（適用した順）。
	for row: Array in _hook_damage:
		var from := int(row[0])
		var to := int(row[1])
		if to < 0 or to >= n:
			continue
		var detail := ""
		if from >= 0 and from < n and utype[from] >= 0 and utype[from] < type_ids.size():
			detail = type_ids[utype[from]]
		_hook_hit_events(out, interest, from, to, float(row[2]), detail)
		if bool(row[3]):
			_hook_fall_events(out, interest, to, from, drop)
	# Lua の体力の変更（unit_damage）で踏みとどまった分：C++ の出来事の後ろに足されているので、まだ読んでいない所だけ見る。
	if interest.has("endured"):
		_hook_late_endures(out)
	_hook_damage.clear()
	if interest.has("level_up"):
		for row: Array in _hook_levelups:
			if not _hook_units.has(int(row[0])):
				continue
			out.append({"on": "level_up", "unit": int(row[0]), "other": -1, "amount": int(row[1]), "detail": null})
	_hook_levelups.clear()
	return out


# 「攻撃を受けた」→「攻撃を当てた」の順に1組ぶん足す。from が負（出どころ不明）なら足さない。
func _hook_hit_events(out: Array[Dictionary], interest: Dictionary, from: int, to: int, amount: float, detail: String) -> void:
	if from < 0 or from >= n:
		return
	if interest.has("attacked") and _hook_units.has(to):
		out.append({"on": "attacked", "unit": to, "other": from, "amount": amount, "detail": detail})
	if interest.has("hit") and _hook_units.has(from):
		out.append({"on": "hit", "unit": from, "other": to, "amount": amount, "detail": detail})


# 「倒れた」→（見張りを外す印）→「敵を倒した」の順に足す。killer は最後に当てた人（無ければ -1）。
func _hook_fall_events(out: Array[Dictionary], interest: Dictionary, fallen_unit: int, killer: int, drop: bool) -> void:
	var watched := _hook_units.has(fallen_unit)
	if interest.has("fallen") and watched:
		out.append({"on": "fallen", "unit": fallen_unit, "other": killer, "amount": 0, "detail": null})
	if drop and watched:
		out.append({"on": "fallen", "unit": fallen_unit, "other": -1, "amount": 0, "detail": null, "drop": true})
	if interest.has("kill") and _hook_units.has(killer) and killer >= 0 and killer < n and team[killer] != team[fallen_unit]:
		out.append({"on": "kill", "unit": killer, "other": fallen_unit, "amount": 1, "detail": null})


# 「召喚した」：この刻みに出たユニットを呼び手ごとにまとめる（呼び手の番号の小さい順。先頭は番号が一番小さい出たユニット）。
func _hook_summon_events(out: Array[Dictionary], interest: Dictionary, units_before: int) -> void:
	if not interest.has("summoned") or n <= units_before:
		return
	var groups := {}
	for unit in range(maxi(0, units_before), mini(n, summon_sources.size())):
		var caller := summon_sources[unit]
		if caller < 0 or caller >= n or not _hook_units.has(caller):
			continue
		if not groups.has(caller):
			groups[caller] = [unit, 0]
		groups[caller][1] += 1
	var callers := groups.keys()
	callers.sort()
	for caller: int in callers:
		var first: int = groups[caller][0]
		var detail := type_ids[utype[first]] if utype[first] >= 0 and utype[first] < type_ids.size() else ""
		out.append({"on": "summoned", "unit": caller, "other": first, "amount": int(groups[caller][1]), "detail": detail})


# 出来事 event に当てはまる登録を決まった順（型の常に効く合図 → watch の seq の順）に並べ、持ち越しの列へ入れる。
#   倒れた人の見張りを外す印は1件だけ入れる。列が上限（持ち越し＋1刻みぶん）を越えたら入れず、警告を1戦闘1回出す。
func _hooks_enqueue(event: Dictionary) -> void:
	var base := {"on": event.on, "unit": int(event.unit), "other": int(event.other), "amount": event.amount,
		"detail": event.detail}
	var limit := BattleHooks.CARRY_LIMIT + BattleHooks.FIRE_LIMIT
	if event.get("drop", false):
		if _hooks.queue.size() < limit and not _hooks.list.is_empty():
			base["reg"] = {"t": "drop"}
			_hooks.queue.append(base)
		return
	var unit := int(event.unit)
	var regs: Array[Dictionary] = []
	for own: int in _hook_own_types(unit):
		var entries: Variant = types[own].get("hooks")
		if entries is Array:
			for i in mini((entries as Array).size(), BattleHooks.ENTRY_LIMIT):
				var entry: Variant = entries[i]
				if entry is Dictionary and entry.has("on") and BattleHooks.resolve(entry.on) == String(event.on) \
						and _hook_event_name_ok(String(event.on), event.detail, BattleHooks.entry_params(entry)):
					regs.append(_hook_own_reg(unit, own, i))
	for row: Dictionary in _hooks.list:
		if int(row.unit) == unit and String(row.on) == String(event.on) \
				and _hook_event_name_ok(String(event.on), event.detail, row.params):
			regs.append({"t": "watch", "seq": int(row.seq)})
	for reg: Dictionary in regs:
		if _hooks.queue.size() >= limit:
			_hook_carry_overflow()
			break
		var item := base.duplicate()
		item["reg"] = reg
		_hooks.queue.append(item)


# 「イベントが終わった」の条件の欄 event（省略＝どれでも）がイベント名 detail に合うか。ほかの合図は常に合う。
func _hook_event_name_ok(on: String, detail: Variant, params: Variant) -> bool:
	if not params is Dictionary:
		return true
	# 「技を使った」の条件の欄 skill（省略＝どの技でも）が技の ID に合うか（段階 H3）。
	if on == "cast" and (params as Dictionary).has("skill"):
		return String(params.skill) == String(detail)
	if on != "event_done" or not (params as Dictionary).has("event"):
		return true
	return String(params.event) == String(detail)


# 「踏みとどまった」を1件足す（段階 H3）。unit は踏みとどまった人、def は使った状態の番号、other は最後に当てた人（無ければ -1）。
func _hook_endure_event(out: Array[Dictionary], unit: int, def: int, other: int) -> void:
	if unit < 0 or unit >= n or not _hook_units.has(unit):
		return
	var detail := effect_ids[def] if def >= 0 and def < effect_ids.size() else ""
	out.append({"on": "endured", "unit": unit, "other": other if other >= 0 and other < n else -1, "amount": 0,
		"detail": detail})


# C++ の出来事のうち、合図がまだ読んでいない後ろの分から「踏みとどまった」だけを拾う（Lua の unit_damage で起きた分）。
#   最後に当てた人は、その人に当てた Lua の体力の変更の行の当てた人。
func _hook_late_endures(out: Array[Dictionary]) -> void:
	var raw: PackedFloat32Array = native.get_events()
	if raw.size() <= _hook_native_cursor:
		return
	var from_lua := {}
	for row: Array in _hook_damage:
		from_lua[int(row[1])] = int(row[0])
	for row in range(_hook_native_cursor, raw.size(), 5):
		if int(raw[row]) == EV_ENDURE:
			var unit := int(raw[row + 1])
			_hook_endure_event(out, unit, int(raw[row + 2]), int(from_lua.get(unit, -1)))
	_hook_native_cursor = raw.size()


# 新しい戦闘ライブラリの印（段階 H3）を登録する。戦闘の始めと、空の戦闘へ途中保存を読み込んだ後に呼ぶ
#   （同じ戦闘への読み込みでは C++ が残す）。古いライブラリでは使う作品のときだけ1戦闘1回警告する。
func _hook_native_flags() -> void:
	var endure_defs: Array[int] = []
	for index in effect_ids.size():
		if effect_defs.get(effect_ids[index], {}).get("endure", false) == true:
			endure_defs.append(index)
	var wants_cast := _hook_cast_on or _hook_own_ons.has("cast") \
		or (_hooks != null and _hooks.list.any(func(row: Dictionary) -> bool: return row.on == "cast"))
	if not native.has_method("set_unit_type_notify_cast"):
		var uses := not endure_defs.is_empty() or wants_cast or _hook_own_ons.has("endured") \
			or types.any(func(def: Dictionary) -> bool: return def.has("passive_statuses"))
		if uses and not _hook_native_warned:
			_hook_native_warned = true
			push_warning("この戦闘ライブラリは合図「技を使った」「踏みとどまった」と常にかかる状態に対応していません。ほかの合図はそのまま動きます。")
		return
	for index in endure_defs:
		native.set_effect_def_endure(index, true)
	if wants_cast:
		_hook_cast_on = false
		_hook_enable_cast()


# 技から作った型に「技を使った」を出させる（必要になった時に1回。普通の兵の型には付けない）。
func _hook_enable_cast() -> void:
	if _hook_cast_on or not native.has_method("set_unit_type_notify_cast"):
		return
	_hook_cast_on = true
	for index in types.size():
		if types[index].get("_hook_cast", false):
			native.set_unit_type_notify_cast(index, true)


# 常に効く技の statuses（段階 H3、§2.1）：units の生きている人のうち、型に passive_statuses がある人に時間で切れない形でかける。
func _apply_passive_statuses(units: Array) -> void:
	if effect_ids.is_empty() or not native.has_method("set_unit_type_notify_cast"):
		return
	for unit: int in units:
		if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0 or utype[unit] < 0 or utype[unit] >= types.size():
			continue
		var rows: Variant = types[utype[unit]].get("passive_statuses")
		if not rows is Array:
			continue
		for row: Variant in rows:
			if not row is Dictionary:
				continue
			var index := effect_ids.find(String(row.get("id", "")))
			if index >= 0:
				native.apply_effect(unit, index, int(row.get("stacks", 1)), true)


# 型 type_number の常に効く技の状態の番号（effect_ids の位置）の一覧。
func _passive_status_indexes(type_number: int) -> Array[int]:
	var out: Array[int] = []
	var rows: Variant = types[type_number].get("passive_statuses") if type_number >= 0 and type_number < types.size() else null
	if rows is Array:
		for row: Variant in rows:
			var index := effect_ids.find(String(row.get("id", ""))) if row is Dictionary else -1
			if index >= 0 and not out.has(index):
				out.append(index)
	return out


# 常に効く技を戦闘の中で付けた（段階 S5b）：運び手の型 carrier の状態をかけ、合図「技を使った」が要るなら出させる。
func passive_attached(unit: int, carrier: int) -> void:
	if not effect_ids.is_empty() and native.has_method("set_unit_type_notify_cast"):
		var rows: Variant = types[carrier].get("passive_statuses")
		if rows is Array:
			for row: Variant in rows:
				var index := effect_ids.find(String(row.get("id", ""))) if row is Dictionary else -1
				if index >= 0:
					native.apply_effect(unit, index, int(row.get("stacks", 1)), true)
	if _hook_own_ons.has("cast"):
		_hook_enable_cast()


# 常に効く技を外した：その型 type_number の状態を外す。残る常に効く技（人の型・運び手）が同じ状態を持てば、かけ直す。
func passive_detached(unit: int, type_number: int) -> void:
	var removed := _passive_status_indexes(type_number)
	if removed.is_empty():
		return
	for index: int in removed:
		native.remove_effect(unit, index)
	for owner: int in _hook_own_types(unit):
		var rows: Variant = types[owner].get("passive_statuses")
		if not rows is Array:
			continue
		for row: Variant in rows:
			var index := effect_ids.find(String(row.get("id", ""))) if row is Dictionary else -1
			if removed.has(index):
				native.apply_effect(unit, index, int(row.get("stacks", 1)), true)


# 人の合図・常に効く状態を持つ型：人の型 → 付けた常に効く技の運び手の型（段階 S5b）。
func _hook_own_types(unit: int) -> Array[int]:
	var out: Array[int] = []
	if unit >= 0 and unit < utype.size() and utype[unit] >= 0 and utype[unit] < types.size():
		out.append(utype[unit])
	for carrier: int in unit_skills.carriers(unit):
		if carrier >= 0 and carrier < types.size():
			out.append(carrier)
	return out


# 人の型の合図の行の登録。運び手の型（段階 S5b）は型ID が人の型と重なりうるので、型番号 type も入れる。
func _hook_own_reg(unit: int, type_number: int, index: int) -> Dictionary:
	var reg := {"t": "own", "skill": type_ids[type_number], "index": index}
	if unit < 0 or unit >= utype.size() or type_number != utype[unit]:
		reg["type"] = type_number
	return reg


# 合図の行 reg（own）の型：type があればその運び手の型（今も持っていれば）、無ければ人の型。合わなければ -1。
func _hook_own_type_for(unit: int, reg: Dictionary) -> int:
	if reg.has("type"):
		var carrier := int(reg.type)
		return carrier if unit_skills.carriers(unit).has(carrier) and type_ids[carrier] == String(reg.skill) else -1
	var own := utype[unit]
	return own if own >= 0 and own < types.size() and type_ids[own] == String(reg.skill) else -1


# ---- 戦闘のイベントの入口（#1603 段階 H4、仕様 §4・§6） ----

# 待っている先頭の要求（無ければ {}）。
func battle_event_waiting() -> Dictionary:
	return _battle_events[0].duplicate() if not _battle_events.is_empty() else {}


# この刻みの合図の処理で出た要求を列へ入れる。勝敗が決まった刻みの要求は捨てる（§12-7）。列が上限なら捨てて1戦闘1回警告。
func _commit_battle_events() -> void:
	var fresh := _battle_event_new
	_battle_event_new = []
	if winner != -1:
		return
	for request: Dictionary in fresh:
		if _battle_events.size() >= BattleHooks.EVENT_LIMIT:
			if not _battle_event_warned_full:
				_battle_event_warned_full = true
				push_warning("戦闘のイベントの要求は同時に%d件までです。超えた分は捨てます。" % BattleHooks.EVENT_LIMIT)
			continue
		request["seq"] = _battle_event_seq
		_battle_event_seq += 1
		_battle_events.append(request)
		_battle_event_fresh.append(request.duplicate())


# まだ知らせていない要求を signal で知らせる。auto_finish_battle_events が真ならすぐ終える。
func _announce_battle_events() -> void:
	if _battle_event_fresh.is_empty():
		return
	var fresh := _battle_event_fresh
	_battle_event_fresh = []
	for request: Dictionary in fresh:
		battle_event_requested.emit(request.duplicate())
	if auto_finish_battle_events:
		for request: Dictionary in fresh:
			finish_battle_event(int(request.seq))


# 待っている要求を全部もう一度知らせる（途中保存を読んだ後に、画面側がつなぎ直したとき）。
func battle_event_reannounce() -> void:
	_battle_event_fresh.clear()
	for request: Dictionary in _battle_events:
		_battle_event_fresh.append(request.duplicate())
	_announce_battle_events()


# 要求 seq のイベントが終わった。次の刻みに「イベントが終わった」の合図を出す（要求したときの hook_unit に）。無ければ false。
func finish_battle_event(seq: int) -> bool:
	for i in _battle_events.size():
		if int(_battle_events[i].seq) != seq:
			continue
		var request: Dictionary = _battle_events[i]
		_battle_events.remove_at(i)
		for j in range(_battle_event_fresh.size() - 1, -1, -1):
			if int(_battle_event_fresh[j].seq) == seq:
				_battle_event_fresh.remove_at(j)
		_hooks_enqueue({"on": "event_done", "unit": int(request.unit), "other": -1, "amount": 0, "detail": String(request.name)})
		return true
	return false


# ---- 様子の合図（#1578 段階 H2、仕様 docs/codex/tasks/BATTLE-HOOKS.md §1 の H2・§2.4・§3.1 の 5-1(e)・§3.3） ----

# 「同じ人物」を引く（§2.4）。今は出撃枠の本人（隊長）の人材 ID。人材でないユニットは ""。
#   写しの元は BATTLE-SUMMON-SKILLS の S3 で足す。
func origin_of(unit: int) -> String:
	if unit < 0 or unit >= n:
		return ""
	return unit_origin_id(unit)


# 様子の合図の登録があるか（型の常に効く合図の行、または watch の行）。
func _hook_has_state_regs() -> bool:
	if not _hook_own_state.is_empty():
		return true
	for row: Dictionary in _hooks.list:
		if BattleHooks.STATE_IDS.has(String(row.on)):
			return true
	return false


# watch の様子の合図の行を見張られる人ごとに分ける（通し番号の順）。
func _hook_watch_rows_by_unit() -> Dictionary:
	var by_unit := {}
	for row: Dictionary in _hooks.list:
		if BattleHooks.STATE_IDS.has(String(row.on)):
			var unit := int(row.unit)
			if not by_unit.has(unit):
				by_unit[unit] = []
			by_unit[unit].append(row)
	return by_unit


# unit の様子の合図の登録（型の常に効く合図の行の順 → watch の通し番号の順）。
#   fresh：この刻みに付いたばかりの watch（その刻みの変化は出さない。§2.2 の効き始め）。
func _hook_state_regs(unit: int, by_unit: Dictionary) -> Array[Dictionary]:
	var regs: Array[Dictionary] = []
	var owners := _hook_own_types(unit)
	for at in owners.size():
		var type_number := owners[at]
		if type_number >= type_ids.size() or not _hook_own_state.has(type_number):
			continue
		# 鍵：人の型は今まで通り "o行"。運び手の型（段階 S5b）は "c型番号:行"。
		for item: Array in _hook_own_state[type_number]:
			var key := "o%d" % int(item[0]) if at == 0 and type_number == utype[unit] else "c%d:%d" % [type_number, int(item[0])]
			regs.append({"on": String(item[1]), "params": item[2], "key": key, "fresh": false,
				"reg": _hook_own_reg(unit, type_number, int(item[0]))})
	for row: Dictionary in by_unit.get(unit, []):
		regs.append({"on": String(row.on), "params": row.params, "key": "w%d" % int(row.seq),
			"fresh": int(row.seq) >= _hook_state_seq, "reg": {"t": "watch", "seq": int(row.seq)}})
	return regs


# 前の刻みの記録が「前の刻み」のものか確かめ、古ければ捨てる（合図の係を通らなかった刻みがあったとき）。
func _hook_check_live() -> void:
	if _hook_state_tick != native_tick and _hook_state_tick != native_tick - 1:
		_hook_prev.clear()
		_hook_state_seq = _hooks.seq
	_hook_state_tick = native_tick


# 前の刻みの記録を今の状態から取り直す（戻った後・読み込んだ後・戦闘の始め。§3.3）。何も出さない。
func _hook_rebaseline() -> void:
	_hook_prev.clear()
	_hook_state_tick = native_tick
	_hook_state_seq = _hooks.seq
	if _skill_hit_runner != null and _hook_has_state_regs():
		_hook_units = _hook_watched_units()
		_hook_state_pass(false)


# watch を付けた人の、記録の無い欄だけを今の状態で埋める（付けた刻みに出さず、次の刻みから比べられるように）。
func _hook_fill_baseline(unit: int) -> void:
	if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0:
		return
	_hook_check_live()
	_hook_touch_budget = BattleHooks.TOUCH_PAIR_LIMIT
	var regs := _hook_state_regs(unit, _hook_watch_rows_by_unit())
	if regs.is_empty():
		return
	var rec := _hook_state_unit(unit, regs, {}, false, {})
	var old: Dictionary = _hook_prev.get(unit, {})
	for key: String in rec:
		if key == "areas" or key == "touch":
			var merged: Dictionary = old.get(key, {})
			for sub: Variant in rec[key]:
				if not merged.has(sub):
					merged[sub] = rec[key][sub]
			old[key] = merged
		elif not old.has(key):
			old[key] = rec[key]
	_hook_prev[unit] = old


# 見張られている人（番号の小さい順）の様子を前の刻みの記録と比べ、出来事を持ち越しの列へ入れる。fire が偽なら記録だけ取る。
func _hook_state_pass(fire: bool) -> void:
	_hook_check_live()
	_hook_touch_budget = BattleHooks.TOUCH_PAIR_LIMIT
	var by_unit := _hook_watch_rows_by_unit()
	var units: Array = _hook_units.keys()
	units.sort()
	var next := {}
	var ctx := {}
	for unit: int in units:
		if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0:
			continue    # 倒れた人は出さない（外れた・出たも）
		var regs := _hook_state_regs(unit, by_unit)
		if regs.is_empty():
			continue
		next[unit] = _hook_state_unit(unit, regs, _hook_prev.get(unit, {}), fire, ctx)
	_hook_prev = next


# 1人ぶんの様子の合図。出す順は 体力 → 状態（状態 ID の順）→ 区域（区域名の順）→ 触れた（相手の番号の順）。
#   戻り値は今の記録。記録の無い欄・付いたばかりの watch は何も出さない。
func _hook_state_unit(unit: int, regs: Array[Dictionary], old: Dictionary, fire: bool, ctx: Dictionary) -> Dictionary:
	var rec := {}
	var hp_regs: Array[Dictionary] = []
	var status_regs: Array[Dictionary] = []
	var area_regs: Array[Dictionary] = []
	var touch_regs: Array[Dictionary] = []
	for reg: Dictionary in regs:
		match String(reg.on):
			"hp_below":
				hp_regs.append(reg)
			"status_added", "status_removed":
				status_regs.append(reg)
			"area_enter", "area_exit":
				area_regs.append(reg)
			"touch":
				touch_regs.append(reg)
	if not hp_regs.is_empty():
		# 体力の％は「体力 × 100 ÷ 最大」の順で出す（整数の体力なら端数が出ず、30％ちょうどが 30.0 になる）。
		var pct := 100.0
		if unit < max_hp.size() and max_hp[unit] > 0.0:
			pct = float(hp[unit]) * 100.0 / float(max_hp[unit])
		rec["pct"] = pct
		if fire and old.has("pct"):
			var was: float = old.pct
			for reg: Dictionary in hp_regs:
				var percent := float(reg.params.percent)
				if not reg.fresh and was >= percent and pct < percent:
					_hooks_push_state(unit, "hp_below", -1, pct, null, reg)
	if not status_regs.is_empty():
		var now_status := {}
		var list: PackedInt32Array = native.get_unit_effects(unit)
		for row in range(0, list.size(), 3):
			if list[row] >= 0 and list[row] < effect_ids.size():
				now_status[effect_ids[list[row]]] = list[row + 1]
		rec["status"] = now_status
		if fire and old.has("status"):
			var was_status: Dictionary = old.status
			var ids: Array = now_status.keys()
			for id: Variant in was_status:
				if not now_status.has(id):
					ids.append(id)
			ids.sort()
			for id: String in ids:
				var added := now_status.has(id) and not was_status.has(id)
				var removed := was_status.has(id) and not now_status.has(id)
				if not added and not removed:
					continue
				var on_id := "status_added" if added else "status_removed"
				for reg: Dictionary in status_regs:
					if reg.fresh or String(reg.on) != on_id or (reg.params.has("status") and String(reg.params.status) != id):
						continue
					_hooks_push_state(unit, on_id, -1, int(now_status[id]) if added else 0, id, reg)
	if not area_regs.is_empty():
		var names := {}
		for reg: Dictionary in area_regs:
			names[String(reg.params.area)] = true
		var name_list: Array = names.keys()
		name_list.sort()
		var now_areas := {}
		var was_areas: Dictionary = old.get("areas", {})
		var cell := Vector2i(pos[unit].floor())
		for area_name: String in name_list:
			if not map.areas.has(area_name):
				if not _hook_warned_areas.has(area_name):
					_hook_warned_areas[area_name] = true
					push_warning("合図の区域「%s」が地図にありません。この区域の合図は動きません。" % area_name)
				continue
			var inside: bool = (map.areas[area_name] as Rect2i).has_point(cell)
			now_areas[area_name] = inside
			if fire and was_areas.has(area_name) and bool(was_areas[area_name]) != inside:
				var area_on := "area_enter" if inside else "area_exit"
				for reg: Dictionary in area_regs:
					if not reg.fresh and String(reg.on) == area_on and String(reg.params.area) == area_name:
						_hooks_push_state(unit, area_on, -1, 0, area_name, reg)
		rec["areas"] = now_areas
	if not touch_regs.is_empty():
		var now_touch := {}
		var was_touch: Dictionary = old.get("touch", {})
		var hits: Array = []    # [相手, 登録の順, 隙間, 登録]
		for rank in touch_regs.size():
			var reg: Dictionary = touch_regs[rank]
			var found: Variant = _hook_touch_partners(unit, reg.params, ctx)
			if found == null:
				continue    # 打ち切られた登録は記録しない（次の刻みは取り直しになり、何も出ない）
			now_touch[reg.key] = found
			if fire and not reg.fresh and was_touch.has(reg.key):
				var before: Dictionary = was_touch[reg.key]
				for partner: int in found:
					if not before.has(partner):
						hits.append([partner, rank, float(found[partner]), reg])
		hits.sort_custom(_hook_touch_before)
		for hit: Array in hits:
			_hooks_push_state(unit, "touch", int(hit[0]), maxf(0.0, float(hit[2])), null, hit[3])
		rec["touch"] = now_touch
	return rec


static func _hook_touch_before(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	return a[1] < b[1]


# 登録 params の指定に合う相手のうち、体の縁どうしの隙間が distance 以下の者 {相手: 隙間}。
#   比べる組は1刻み TOUCH_PAIR_LIMIT まで。越えたら null（相手の番号の小さい順に打ち切り、警告は1戦闘1回）。
func _hook_touch_partners(unit: int, params: Dictionary, ctx: Dictionary) -> Variant:
	var limit := float(params.distance) + 1e-5
	var found := {}
	var here := pos[unit]
	var own_radius := radius[unit]
	for partner: int in _hook_touch_candidates(unit, params, ctx):
		if partner == unit:
			continue
		if _hook_touch_budget <= 0:
			if not _hook_warned_touch:
				_hook_warned_touch = true
				push_warning("合図「触れた」で1刻みに比べる組は%d組までです。超えた分は比べません。" % BattleHooks.TOUCH_PAIR_LIMIT)
			return null
		_hook_touch_budget -= 1
		var gap := here.distance_to(pos[partner]) - own_radius - radius[partner]
		if gap <= limit:
			found[partner] = gap
	return found


# 相手の候補（生きている者を番号の小さい順に）。to＝その1人、origin＝その人材の本人、same_origin＝同じ人物（side は上から絞る）、
#   無ければ side（ally／enemy／both）で絞る。
func _hook_touch_candidates(unit: int, params: Dictionary, ctx: Dictionary) -> Array:
	if not ctx.has("alive"):
		var living: Array = []
		for u in mini(n, alive.size()):
			if alive[u] != 0:
				living.append(u)
		ctx["alive"] = living
		ctx["lists"] = {}
		var by_person := {}
		var person_of := {}
		for person: String in _battle_person_slots:
			for squad: int in _battle_person_slots[person]:
				if squad < squad_members.size() and not squad_members[squad].is_empty():
					var leader := squad_members[squad][0]
					if not by_person.has(person):
						by_person[person] = []
					by_person[person].append(leader)
					person_of[leader] = person
		# 写しも元の人材の人として数える（段階 S3 §2.4）。
		for copy: int in summons.origins:
			var origin := String(summons.origins[copy])
			if copy < n and not person_of.has(copy):
				if not by_person.has(origin):
					by_person[origin] = []
				by_person[origin].append(copy)
				person_of[copy] = origin
		for person: String in by_person:
			(by_person[person] as Array).sort()
		ctx["by_person"] = by_person
		ctx["person_of"] = person_of
	var side: String = params.get("side", "both")
	if params.has("to"):
		var target := int(params.to)
		return [target] if target >= 0 and target < n and target < alive.size() and alive[target] != 0 else []
	if params.has("origin") or params.get("same_origin", false):
		var person := String(params.origin) if params.has("origin") else String(ctx.person_of.get(unit, ""))
		var picked: Array = []
		if person.is_empty():
			return picked
		for partner: int in ctx.by_person.get(person, []):
			if partner < alive.size() and alive[partner] != 0 and (side == "both" or (team[partner] == team[unit]) == (side == "ally")):
				picked.append(partner)
		return picked
	if side == "both":
		return ctx.alive
	var key := "%s%d" % [side, team[unit]]
	if not ctx.lists.has(key):
		var list: Array = []
		for u: int in ctx.alive:
			if (team[u] == team[unit]) == (side == "ally"):
				list.append(u)
		ctx.lists[key] = list
	return ctx.lists[key]


# 様子の合図の出来事を、その登録だけに向けて持ち越しの列へ入れる（上限を越えたら入れず、警告を1戦闘1回出す）。
func _hooks_push_state(unit: int, on: String, other: int, amount: Variant, detail: Variant, reg: Dictionary) -> void:
	if _hooks.queue.size() >= BattleHooks.CARRY_LIMIT + BattleHooks.FIRE_LIMIT:
		_hook_carry_overflow()
		return
	_hooks.queue.append({"on": on, "unit": unit, "other": other, "amount": amount, "detail": detail,
		"reg": (reg.reg as Dictionary).duplicate()})


# 持ち越しの上限を超えて合図を捨てた（1戦闘1回だけ警告）。
func _hook_carry_overflow() -> void:
	if not _hook_warned_carry:
		_hook_warned_carry = true
		push_warning("合図の持ち越しは%d件までです。超えた分は捨てます。" % BattleHooks.CARRY_LIMIT)


# 持ち越しの列の先頭から Lua を動かす（1刻み FIRE_LIMIT 回まで。見張りを外す印と、もう無い登録は数えない）。
#   動かした分の次の位置を返す。raised は経験値でレベルが上がった人。
func _run_hook_queue(raised: Array) -> int:
	var fired := 0
	var index := 0
	# 経験値で上がったレベルの知らせ（growth.level_ups）は、Lua の分だけを後で読めるよう、ここで空にしておく。
	if growth != null:
		growth.level_ups.clear()
	while index < _hooks.queue.size() and fired < BattleHooks.FIRE_LIMIT:
		var item: Dictionary = _hooks.queue[index]
		index += 1
		var reg: Dictionary = item.reg
		var unit := int(item.unit)
		if reg.t == "drop":
			_hooks.remove_unit(unit)
			continue
		var type_number := -1
		var slot := -1
		var watcher := unit
		var hook_name := ""
		if reg.t == "own":
			if unit < 0 or unit >= utype.size():
				continue
			type_number = _hook_own_type_for(unit, reg)
			slot = int(reg.index)
			if type_number < 0:
				continue
			var entries: Variant = types[type_number].get("hooks")
			if not entries is Array or slot >= (entries as Array).size() or not entries[slot] is Dictionary:
				continue
			var entry: Dictionary = entries[slot]
			if not entry.has("on") or BattleHooks.resolve(entry.on) != String(item.on):
				continue
			hook_name = String(entry.get("name", ""))
			var seconds := float(entry.get("seconds", 0.0))
			if seconds > 0.0 and native_tick > _hook_seconds_to_ticks(seconds):
				continue
			var times := int(entry.get("times", 0))
			if times > 0:
				# 運び手の型の回数は型番号つきの名前で数える（人の型の行と分ける。段階 S5b）。
				var key := [unit, String(reg.skill) if not reg.has("type") else "%s#%d" % [reg.skill, int(reg.type)], slot]
				var count := int(_hooks.used.get(key, 0))
				if count >= times:
					continue
				_hooks.used[key] = count + 1
		else:
			var row_index := _hooks.find_seq(int(reg.seq))
			if row_index < 0:
				continue
			var row: Dictionary = _hooks.list[row_index]
			if int(row.until) > 0 and native_tick > int(row.until):
				_hooks.list.remove_at(row_index)
				continue
			hook_name = String(row.name)
			watcher = int(row.source)
			var prefer := utype[watcher] if watcher >= 0 and watcher < utype.size() else -1
			type_number = _hook_type_for(String(row.skill), hook_name, prefer)
			slot = _hook_index(type_number, hook_name)
			if type_number < 0 or slot < 0:
				continue
			if int(row.times_left) > 0:
				row.times_left = int(row.times_left) - 1
				if int(row.times_left) == 0:
					_hooks.list.remove_at(row_index)
		var program: String = _skill_hit_programs.get(Vector2i(type_number, HOOK_LUA_CHANNEL + slot), "")
		if program.is_empty():
			continue
		fired += 1
		var other := int(item.other)
		var result := _skill_hit_runner.evaluate(program, float(item.amount), tick, _skill_hit_effects, watcher, unit,
			_hit_lua_read, _lua_context("hook", {"hook_unit": unit, "hook_on": String(item.on),
				"hook_other": other if other >= 0 else null, "hook_amount": item.amount, "hook_detail": item.detail,
				"hook_name": hook_name, "hook_watcher": watcher}, type_number))
		var remove: String = result.get("remove", "")
		if not remove.is_empty() and not native.has_method("remove_effect"):
			result.problem = "この戦闘ライブラリでは指定した状態を解除できません。"
		if not String(result.problem).is_empty():
			if not _skill_hit_problems.has("hook:" + program):
				_skill_hit_problems["hook:" + program] = true
				push_warning("合図のLua（%s）: %s" % [type_ids[type_number], result.problem])
			continue
		_apply_lua_result(result, watcher, unit, type_number, raised)
		var event_name: Variant = result.get("battle_event")
		if event_name is String and not event_name.is_empty():
			_battle_event_new.append({"name": event_name, "unit": unit, "watcher": watcher, "skill": type_ids[type_number],
				"origin": origin_of(unit), "tick": tick})
	return index


# Lua の rewind_save([u]) の要求（#1447・#1468 段階C）。Lua が正常に終わったときだけ、使い手（技を使った人）の保存を受け付ける。
#   持ち主は rewind_save(u) の u（省略なら使い手）。type_number はその Lua の技の型（戻る直前の Lua を引く）。
func _request_rewind_save_from_lua(result: Dictionary, source: int, type_number := -1) -> void:
	var rewind: Variant = result.get("rewind")
	if rewind is Dictionary and rewind.get("save") == true:
		var holder: Variant = rewind.get("holder", source)
		request_rewind_save(source, int(holder) if Growth.is_number(holder) else source, type_number)


# status_apply / status_remove の要求（#1383 ⑤d）を書いた順にかける・外す。範囲外・倒れた人には何もしない。
func _apply_status_requests(rows: Variant) -> void:
	if not rows is Array:
		return
	for row: Variant in rows:
		if not row is Array or row.size() != 4:
			continue
		var unit := int(row[1])
		var effect := effect_ids.find(String(row[2]))
		if unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0 or effect < 0:
			continue
		if row[0] == "remove":
			if native.has_method("remove_effect"):
				native.remove_effect(unit, effect)
		else:
			native.apply_effect(unit, effect, clampi(int(row[3]), 1, 16))


# 命中時の Lua の読み取り（成長④ #1362）。経験値の値は成長が有効な戦闘だけ（無効なら nil）。
#   経験値を持たないユニットは、召喚物なら一番上の本人を読む（建物は nil）。
func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
	match String(what):
		"person_filter", "person_sort", "person_get", "person_warn", "person_units", "battle_time_left", "rand_index":
			return _person_query_read(String(what), extra)
		# 置いた物（#3120）：名前で引く。番号は使わない。
		"object_unit", "object_state":
			return structures.lua_read(String(what), extra)
	if not Growth.is_number(unit_value) or int(unit_value) < 0 or int(unit_value) >= n:
		return null
	var unit := int(unit_value)
	match String(what):
		# 召喚（段階 S2 §6）：その場で出し、出た番号の配列を返す。
		"summon_unit":
			return _lua_summon_unit(unit, extra)
		"summon_person":
			return _lua_summon_person(unit, extra)
		# 技の持ち方（段階 S5 §5.2）：unit_skills は読むだけ。skill_accept は要求を受け付けるか（適用は Lua の後）。
		"unit_skills":
			return unit_skills.lua_read(self, unit)
		"skill_accept":
			return unit_skills.accept(self, unit, extra)
		"summon_count":
			return _summon_count(unit, extra)
		# 巻き戻し（#1447）：保存できるか・保存を持っているか（使い手は hit_attacker）。
		#   rewind_can_save の extra は持ち主の番号（#1468 段階C）。数でない（Lua で省略して "" が来た）ときは持ち主＝使い手。
		"rewind_can_save":
			return rewind_can_save(unit, int(extra)) if Growth.is_number(extra) else rewind_can_save(unit)
		"rewind_saved":
			return rewind_saved(unit)
		# 使い手の保存の持ち主（#1468 段階C）。保存が無ければ nil。
		"rewind_holder":
			var owner_unit := _rewind.holder_of(unit) if _rewind != null else -1
			return owner_unit if owner_unit >= 0 else null
		# 時限の印の残りの刻み数（#1468）。無ければ nil。
		"timer_left":
			return _timers.left(unit, String(extra), native_tick) if extra is String else null
		# 合図の見張りがあるか（unwatch の戻り値）。extra は「技の型ID\n名前」。
		"hook_has":
			if not extra is String:
				return false
			var parts := String(extra).split("\n", true, 1)
			return parts.size() == 2 and _hooks.find(unit, parts[0], parts[1]) >= 0
		# 技の封印（#1468 段階D）。この Lua の中の skill_seal はまだ入っていない。
		"skill_sealed":
			return skill_sealed(unit)
		"is_alive":
			return alive[unit] != 0
		"same_side":
			var other := int(extra) if Growth.is_number(extra) else -1
			return other >= 0 and other < n and team[unit] == team[other]
		"summon_root":
			var root := unit
			var guard := 0
			while root < summon_sources.size() and summon_sources[root] >= 0 and guard < 64:
				root = summon_sources[root]
				guard += 1
			return root
		# 召喚の親子（#1362）：呼び手（元のユニットは nil）と、呼んだ生きているユニットの一覧（番号の小さい順）。
		"summon_parent":
			var parent := summon_sources[unit] if unit < summon_sources.size() else -1
			return parent if parent >= 0 else null
		"summon_children":
			var children: Array = []
			for other in mini(n, summon_sources.size()):
				if summon_sources[other] == unit and alive[other] != 0:
					children.append(other)
			return children
		"select_units":
			return _script_select_units(unit, extra)
	if String(what).begins_with("unit_"):
		return _unit_read(String(what), unit, extra)
	if growth == null:
		return null
	var owner := growth.owner_of(unit, summon_sources)
	return growth.read_value(owner, String(what), String(extra) if extra is String else "") if owner >= 0 else null


# Lua が終わったあと、経験値の要求を書いた順に適用する。成長が無効な戦闘では何もしない。
func _apply_exp_requests(requests: Variant, raised: Array) -> void:
	if growth == null or not requests is Array:
		return
	for request: Variant in requests:
		if not request is Array or request.size() < 3 or not request[0] is String:
			continue
		var unit := _exp_owner(request[1])
		var other: Variant = request[2]
		match String(request[0]):
			"add":
				if unit >= 0 and Growth.is_number(other):
					growth.script_add(unit, float(other), raised)
			"scale":
				if unit >= 0 and Growth.is_number(other):
					growth.script_scale(unit, float(other), raised)
			"set":
				if unit >= 0 and Growth.is_number(other):
					growth.script_set(unit, float(other), raised)
			"level_up":
				if unit >= 0 and Growth.is_number(other):
					growth.script_level_up(unit, int(other), raised)
			"take":
				var to := _exp_owner(other)
				if unit >= 0 and to >= 0 and request.size() > 3 and Growth.is_number(request[3]):
					growth.script_take(unit, to, float(request[3]), raised)
			"rate_set":
				if unit >= 0 and other is String and request.size() > 4 and Growth.is_number(request[3]) \
						and Growth.is_number(request[4]):
					growth.exp_rate_set(unit, other, float(request[3]), float(request[4]))
			"rate_clear":
				if unit >= 0 and other is String:
					growth.exp_rate_clear(unit, other)


# ユニット番号 → 経験値を持つ本人（召喚物は一番上の本人、建物・範囲外は -1）。
func _exp_owner(value: Variant) -> int:
	if growth == null or not Growth.is_number(value) or int(value) < 0 or int(value) >= n:
		return -1
	return growth.owner_of(int(value), summon_sources)


# 技の欄 exp_steal：その技が当たるたびに、相手の本人から自分の本人へその量を移す（Lua なし）。
#   命中時の Lua と同じく、本命中（二次の当たりを除く）で生きている敵に当たったものだけ数える。
func _apply_exp_steal(raw: PackedFloat32Array, raised: Array) -> void:
	var profiles := PackedInt32Array()
	if not _scripted_skill_types.is_empty():
		profiles = native.get_event_cast_profiles()
	for row in range(0, raw.size(), 5):
		if int(raw[row]) != 0 or (int(raw[row + 3]) & HIT_SECONDARY) != 0:
			continue
		var source := int(raw[row + 1])
		var target := int(raw[row + 2])
		if source < 0 or target < 0 or source >= n or target >= n or alive[target] == 0 or team[target] == team[source]:
			continue
		var source_type := utype[source]
		var index := row / 5
		if index < profiles.size() and profiles[index] >= 0:
			source_type = profiles[index]
		var amount: float = _exp_steal_types.get(source_type, 0.0)
		if amount <= 0.0:
			continue
		var from := growth.owner_of(target, summon_sources)
		var to := growth.owner_of(source, summon_sources)
		if from >= 0 and to >= 0:
			growth.script_take(from, to, amount, raised)


# 成長の値をギミックの開始条件へ渡す（人材の隊長ユニット。いなければ・成長が無効なら 0）。
func battle_person_growth(id: String, what: String) -> float:
	var unit := _person_unit(id)
	if growth == null or unit < 0 or not growth.has(unit):
		return 0.0
	return float(growth.level_of(unit)) if what == "level" else growth.earned(unit)


# 兵種の欄 classic_skills（#1815）：作品の技の一覧（_battle_transform_skills）の技 ID の並び（ClassicShare.MAX_SKILLS 個まで）。
# 原作式の技で、部品を解決できた物だけを [{"skill", "classic"}, ...] にして返す。
func _type_classic_list(def: Dictionary) -> Array:
	var out := []
	var ids: Variant = def.get("classic_skills")
	if not ids is Array:
		return out
	for id: Variant in ids:
		if out.size() >= ClassicShare.MAX_SKILLS:
			break
		if not id is String or not _classic_skills.has(id):
			continue
		var skill: Variant = _classic_skills[id]
		if not skill is Dictionary or skill.get("kind") != CombatSkill.Classic.KIND:
			continue
		var classic := CombatSkill.Classic.resolve(skill, id, _classic_skills)
		if not classic.is_empty():
			# 隊長から追加された技だけに適用する。resolve の部品は隊長と共有しているので
			# 書き換えず、個人補正を反映した型も含めて登録するときに発話を分ける。
			if id in def.get("_leader_grants", []):
				classic["leader_grant"] = true
			out.append({"skill": skill, "classic": classic, "id": id})
	return out


# ---------- レベルで覚える技（#2672） ----------
func _learn_rows(unit_id: String, def: Dictionary) -> Array:
	return ClassicLearn.rows(unit_id, def,
		func(id: String) -> bool: return not _type_classic_list({"classic_skills": [id]}).is_empty(), _target_warn)


# 型 base（今の技が entries。[{"id","skill","classic"}]）から、覚えるレベルごとの型を作って鎖にする。
#   build：覚えた後の技の並び → 型の番号。技の並びが前のレベルと同じなら型は増やさない。
func _add_chain(base: int, entries: Array, learn_rows: Array, build: Callable) -> void:
	if learn_rows.is_empty() or _learn_chains.has(base) or not native.has_method(&"switch_skill_profile"):
		return
	var by_id := {}
	for entry: Dictionary in entries:
		by_id[entry.id] = entry
	var base_ids := entries.map(func(entry: Dictionary) -> String: return entry.id)
	var previous := base_ids
	var chain := [[0, base]]
	for row: Dictionary in learn_rows:
		var ids := ClassicLearn.apply(base_ids, learn_rows, row.level)
		if ids == previous:
			continue
		previous = ids
		var learned: Array = []
		for id: String in ids:
			if by_id.has(id):
				learned.append(by_id[id])
			else:
				learned.append_array(_type_classic_list({"classic_skills": [id]}))
		var built: int = build.call(learned)
		_learn_diff[built] = {"add": ids.filter(func(id: String) -> bool: return not id in base_ids),
			"drop": base_ids.filter(func(id: String) -> bool: return not id in ids)}
		chain.append([row.level, built])
	if chain.size() > 1:
		for link: Array in chain:
			_learn_chains[link[1]] = chain


# 兵種そのままの型（部下・召喚物・補正の無い隊長）の鎖。
func _add_learn_chain(base: int, id: String, def: Dictionary, type_index: Dictionary) -> void:
	var path := String(def.get("motion", ""))
	var rig: Dictionary = def.get("_motion_preview", {})
	if rig.is_empty() and not path.is_empty():
		rig = MotionRig.load_file(path)
	_add_chain(base, _type_classic_list(def), _learn_rows(id, def), _build_learned.bind(id, def, path, rig, type_index, {}))


# 覚えた後の技の並び entries の型を1つ足す。1つ目が自分の技、残りはほかの技。
func _build_learned(entries: Array, id: String, def: Dictionary, path: String, rig: Dictionary, type_index: Dictionary,
		charge: Dictionary) -> int:
	var made := def.duplicate()
	made["classic_skills"] = entries.map(func(entry: Dictionary) -> String: return entry.id)
	var index := _add_motion_type(id, made, path, rig, entries[0].skill, type_index, {"classic": entries[0].classic})
	_add_learned_extras(index, entries.slice(1), id, made, path, rig, type_index, charge)
	return index


# 型 index へ、ほかの技と突撃の技を付ける。
func _add_learned_extras(index: int, more: Array, id: String, def: Dictionary, path: String, rig: Dictionary,
		type_index: Dictionary, charge: Dictionary) -> void:
	# 1人に複数の技（#1797）：ほかの技ごとに技の型を作り、使う順に C++ へ渡す。
	if not more.is_empty() and native.has_method(&"set_unit_type_classic_alternates"):
		var profiles := PackedInt32Array()
		for entry: Dictionary in more:
			profiles.append(_add_motion_type(id, def, path, rig, entry.skill, type_index, {"classic": entry.classic}))
		if not _classic_call(&"set_unit_type_classic_alternates", [index, profiles]):
			_target_warn("ほかの技（leader_classic_more）を登録できませんでした。1つ目の技だけで戦います。")
	# 突撃（#1929）：突撃の技の型を作り、地形の値と一緒に C++ へ渡す。
	if not charge.is_empty() and native.has_method(&"set_unit_type_classic_charge"):
		var profile := _add_motion_type(id, def, path, rig, charge.skill, type_index, {"classic": charge.classic})
		if not _classic_call(&"set_unit_type_classic_charge", [index, profile, _classic_consti(charge.consti)]):
			_target_warn("突撃の技（leader_classic_charge）を登録できませんでした。突撃しません。")


# 情報の窓用（#2786）：このユニットが覚えた技と、置き換えて持たなくなった技。[{"id", "name"}]。
func learned_skills(unit: int) -> Array:
	return _learn_diff_rows(unit, "add")


func replaced_skills(unit: int) -> Array:
	return _learn_diff_rows(unit, "drop")


func _learn_diff_rows(unit: int, key: String) -> Array:
	if unit < 0 or unit >= utype.size():
		return []
	return (_learn_diff.get(utype[unit], {}).get(key, []) as Array).map(
		func(id: String) -> Dictionary: return {"id": id, "name": skill_display(id)})


# 型 kind のユニットがレベル level で持つべき型。技は増える方向にだけ替える。
func _learned_kind(kind: int, level: int) -> int:
	var chain: Array = _learn_chains.get(kind, [])
	var out := kind
	var passed := false
	for link: Array in chain:
		if passed and level >= int(link[0]):
			out = int(link[1])
		passed = passed or int(link[1]) == kind
	return out


func _learn_level(unit: int) -> int:
	return maxi(_unit_level(unit), int(_learn_floor.get(unit, 1)))


# leader_level の無い隊長は、兵種の classic_level で覚えた技を持つ。
func _keep_learn_floor(sid: int, squad: Dictionary, def: Dictionary) -> void:
	if _learn_chains.is_empty() or squad.has("leader_level"):
		return
	var members: PackedInt32Array = native.get_squad_members(sid)
	if not members.is_empty():
		_learn_floor[members[0]] = ClassicShare._level(null, def)


# 今のレベルで覚えている技の型へ替える。詠唱・魔力などは保つ（switch_skill_profile）。
func _refresh_learned(unit: int) -> void:
	if _learn_chains.is_empty() or winner != -1 or unit >= utype.size() or unit >= alive.size() or alive[unit] == 0:
		return
	var kind := _learned_kind(utype[unit], _learn_level(unit))
	if kind == utype[unit]:
		return
	if native.switch_skill_profile(unit, kind):
		utype[unit] = kind
		unit_form_changed.emit(unit)
	else:
		_target_warn("兵種 %s の覚えた技へ替えられませんでした。" % type_ids[utype[unit]])


# 部隊の欄 leader_classic_charge（突撃、#1929）：{"skill": 原作式の技（func charge）, "classic": 解決した部品の組,
#   "consti": {地形の id: 地形の値（原作 movetype の consti、0〜100）}}。1つ目の技が原作式のときだけ読む。読めなければ {}。
func _classic_charge(squad: Dictionary, main_classic: bool, type_index: Dictionary, catalog: Dictionary) -> Dictionary:
	var entry: Variant = squad.get("leader_classic_charge")
	if not main_classic or not entry is Dictionary or not entry.get("classic") is Dictionary or (entry.classic as Dictionary).is_empty():
		return {}
	var skill: Variant = entry.get("skill")
	if not _supported_personal_skill(skill, type_index, catalog) or skill.kind != CombatSkill.Classic.KIND:
		return {}
	var consti: Variant = entry.get("consti", {})
	return {"skill": skill, "classic": entry.classic, "consti": consti if consti is Dictionary else {}}


# 突撃の地形の値を、C++ に渡す地形の番号の順に並べる（書いていない地形は原作の既定 5）。
func _classic_consti(values: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for id: String in _terrain_ids:
		var v: Variant = values.get(id, 5)
		out.append(clampi(int(v), 0, 100) if v is int or v is float else 5)
	return out


# 部隊の欄 leader_classic_more（#1797）：[{"skill": 原作式の技, "classic": 解決した部品の組}, ...]（先頭を除く）。
# 1つ目の技（leader_skill）が原作式のときだけ読む。読めない物は飛ばす。
func _classic_more(squad: Dictionary, main_classic: bool, type_index: Dictionary, catalog: Dictionary) -> Array:
	var out := []
	var list: Variant = squad.get("leader_classic_more", [])
	if not main_classic or not list is Array:
		return out
	for entry: Variant in list:
		if out.size() >= ClassicShare.MAX_SKILLS - 1:
			break
		if not entry is Dictionary or not entry.get("classic") is Dictionary or (entry.classic as Dictionary).is_empty():
			continue
		var skill: Variant = entry.get("skill")
		if not _supported_personal_skill(skill, type_index, catalog) or skill.kind != CombatSkill.Classic.KIND:
			continue
		# 技 ID を残す（ClassicShare.share が書く）。中身から探し直すと、中身が同じで ID の違う技を取り違える。
		out.append({"skill": skill, "classic": entry.classic, "id": ClassicShare._id_of(entry, _classic_skills)})
	# 1つ目の技と leader_classic_more の技と同じ ID の人材のほかの技は重ねない（#2834 D）。
	var have: Array = [String(squad.get("leader_skill_id", ""))]
	for entry: Dictionary in out:
		have.append(entry.id)
	out.append_array(_extra_rows(squad, true, type_index, catalog, ClassicShare.MAX_SKILLS - 1 - out.size(), have))
	return out


# 人材のほかの攻撃の技（#1112、部隊の欄 leader_extra_skills。SquadAuthoring.apply_person が作る）のうち、
#   classic が真なら原作式の技、偽なら新方式の攻撃の技だけを、並び順のまま limit 件まで返す。
#   原作式は {"skill", "classic", "id"}、新方式は {"id", "skill", "followup"}。方式の違う技は使えないので1回だけ警告して飛ばす。
#   have：型に既に付けた技の ID。同じ ID の技は足さない（#2834 D。兵種の技と人材のほかの技が重なると、同じ技が
#   枠（主1＋ほか31）を食って後ろの技が落ちていた）。名前が違う技・別の変種（#2295）は ID が違うのでまとめない。
func _extra_rows(squad: Dictionary, classic: bool, type_index: Dictionary, catalog: Dictionary, limit: int,
		have: Array = []) -> Array:
	var out := []
	var list: Variant = squad.get("leader_extra_skills", [])
	if not list is Array:
		return out
	for entry: Variant in list:
		if out.size() >= limit:
			break
		if not entry is Dictionary or not _supported_personal_skill(entry.get("skill"), type_index, catalog):
			continue
		var skill_id := String(entry.get("id", ""))
		if not skill_id.is_empty() and skill_id in have:
			continue
		var skill: Dictionary = entry.skill
		if String(skill.kind) in CombatSkill.EXTRA_SKIP_KINDS:
			continue
		if (skill.kind == CombatSkill.Classic.KIND) != classic:
			_target_warn("ほかの攻撃の技「%s」は1つ目の技と方式（原作式・新方式）が違うので、この戦闘では使いません。" % skill.name)
			continue
		if classic:
			if entry.get("classic") is Dictionary and not (entry.classic as Dictionary).is_empty():
				# 技 ID も残す（覚える技の鎖 #2834 A が、技の中身から ID を探し直さずに済むように）。
				var row := {"skill": skill, "classic": entry.classic}
				if not skill_id.is_empty():
					row["id"] = skill_id
				out.append(row)
		else:
			# 技ID も渡す（#2834：召喚の限度数 ⑨ の「この技」の鍵。主技と同じく _name_summon_skill で型に付ける）。
			out.append({"id": String(entry.get("id", "")), "skill": skill, "followup": _deployed_followup(skill, entry.get("followup"), catalog)})
	return out


# 型 index へ新方式のほかの技（#1112）を付ける。技ごとに技の型を作り、使う順に C++ へ渡す。
func _add_skill_alternates(index: int, more: Array, id: String, def: Dictionary, path: String, rig: Dictionary,
		type_index: Dictionary) -> void:
	if more.is_empty():
		return
	if not native.has_method(&"set_unit_type_skill_alternates"):
		_target_warn("この戦闘ライブラリはほかの攻撃の技（battle_extra_skills）にまだ対応していません。1つ目の技だけで戦います。")
		return
	var profiles := PackedInt32Array()
	for entry: Dictionary in more:
		profiles.append(_add_motion_type(id, def, path, rig, entry.skill, type_index, entry.followup))
		_name_summon_skill(profiles[-1], String(entry.get("id", "")))
	if not native.set_unit_type_skill_alternates(index, profiles):
		_target_warn("ほかの攻撃の技（battle_extra_skills）を登録できませんでした。1つ目の技だけで戦います。")


func _supported_personal_skill(skill: Variant, ids: Dictionary, catalog: Dictionary) -> bool:
	if not CombatSkill.valid(skill, catalog):
		return false
	if skill.kind == "ally_buff" and not native.has_method(&"set_unit_type_ally_buff"):
		_target_warn("この戦闘ライブラリは補助の技（%s）に対応していません。攻撃しない技として使わず、普通の兵として出します。" % skill.name)
		return false
	if skill.kind == CombatSkill.Classic.KIND and not native.has_method(&"supports_classic_skill"):
		_target_warn("この戦闘ライブラリは原作式の技（%s）にまだ対応していません。普通の兵として出します。" % skill.name)
		return false
	var pulses := int(skill.get("pulse_count", 1)) if skill.kind == "area_burst" else 1
	var method := CombatSkill.native_method(String(skill.kind), pulses, skill.has("arc_height"),
		skill.get("arc_drop", false), skill.has("orbit_radius"), skill.has("rehit_distance"))
	return (method.is_empty() or native.has_method(method)) \
		and (not skill.has("projectile_volley") or native.has_method(&"get_projectile_volleys")) \
		and (skill.kind != "summon_wave" or CombatSkill.summon_unit_ids(skill).all(func(id: String) -> bool: return ids.has(id)))


# 新方式の技の着弾後の続き（部隊の leader_impact_followup の形）を、この戦闘ライブラリで使える物だけに絞る。
#   隊長の1つ目の技と、ほかの攻撃の技（#1112）で同じ決め方を使う。使えなければ {}。
func _deployed_followup(skill: Dictionary, saved_followup: Variant, catalog: Dictionary) -> Dictionary:
	var followup: Dictionary = {}
	if skill.kind == "homing_shot" and native.has_method(&"set_unit_type_impact_field_effect"):
		if saved_followup is Dictionary:
			if _valid_deployed_followup(saved_followup, catalog):
				followup = saved_followup.duplicate()
				followup.erase("range_end")
				followup.erase("flight")
				followup.erase("child")
				followup.erase("field_choices")
				followup.erase("child_ends")
				followup.erase("mixed")
				followup.erase("chain_profiles")
			var range_end: Variant = saved_followup.get("range_end")
			if range_end is Dictionary and _valid_deployed_followup(range_end, catalog):
				followup.range_end = range_end
			var flight: Variant = saved_followup.get("flight")
			if flight is Dictionary:
				var field: Variant = flight.get("field")
				var interval: Variant = flight.get("interval")
				if CombatSkill.valid(field, catalog) and field.kind == "ground_field" \
						and (interval is int or interval is float) and float(interval) >= 0.1 and float(interval) <= 10.0:
					followup.flight = flight
			var child: Variant = saved_followup.get("child")
			if child is Dictionary and _valid_deployed_child(child, catalog):
				followup.child = child
			var groups: Variant = saved_followup.get("field_choices")
			if groups is Dictionary and _valid_deployed_field_choices(groups, catalog):
				followup.field_choices = groups
			var child_ends: Variant = saved_followup.get("child_ends")
			if child_ends is Dictionary:
				for branch: String in CombatSkill.CHILD_BRANCHES:
					var group: Variant = child_ends.get(branch)
					if group is Dictionary and _valid_deployed_child(group, catalog, false):
						if not followup.has("child_ends"):
							followup.child_ends = {}
						followup.child_ends[branch] = group
			var mixed: Variant = saved_followup.get("mixed")
			if CombatSkill.valid_resolved_mixed(mixed, catalog):
				followup.mixed = mixed
			var chain_profiles: Variant = saved_followup.get("chain_profiles")
			if CombatSkill.valid_chain_profiles(chain_profiles, catalog):
				followup.chain_profiles = chain_profiles
	elif skill.kind == "ground_field" and native.has_method(&"supports_ground_expiry_followup"):
		var saved: Variant = saved_followup
		if saved is Dictionary:
			var profiles: Variant = saved.get("chain_profiles")
			var root_profile: Variant = saved.get("ground_root")
			if profiles is Array and (root_profile is int or root_profile is float) \
					and float(root_profile) == floorf(float(root_profile)) and int(root_profile) >= 0 \
					and int(root_profile) < profiles.size() and CombatSkill.valid_chain_profiles(profiles, catalog, int(root_profile)):
				followup = {"chain_profiles": profiles, "ground_root": int(root_profile)}
	return followup


# 人材ごとの動き・技・装備は同じ兵種のほかの隊長や一般兵に波及させない。
func _leader_motion_types(squads: Array, unit_defs: Dictionary, type_index: Dictionary, catalog: Dictionary) -> PackedInt32Array:
	var overrides := {}
	var result := PackedInt32Array()
	for squad: Dictionary in squads:
		var id := String(squad["leader"])
		var index: int = type_index[id]
		var path := String(squad.get("leader_motion", ""))
		var skill: Variant = squad.get("leader_skill")
		var custom := _supported_personal_skill(skill, type_index, catalog)
		var followup: Dictionary = {}
		if custom and skill.kind == CombatSkill.Classic.KIND:
			# 原作式の技（#1493）：部品の一覧は型を足すときに C++ へ登録する（homing の続きの代わりにここで運ぶ）。
			followup = {"classic": squad.get("leader_classic", {})}
		if custom and skill.kind != CombatSkill.Classic.KIND:
			followup = _deployed_followup(skill, squad.get("leader_impact_followup"), catalog)
		var saved_gear: Variant = squad.get("leader_equipment", [])
		var gear: Array = saved_gear if saved_gear is Array else []
		var personal: Variant = squad.get("leader_battle_bonuses", {})
		var definition := Equipment.apply(unit_defs[id], gear, personal)
		# 原作式の能力を上げる技（#1584）：自分の個人・部隊の部品と、部下のアシストの部品を隊長の型に当てる。
		var statuses := ClassicStatus.leader_parts(ClassicStatus.parts_of(unit_defs[id], squad.get("leader_classic_status")),
			_troop_status_parts(squad, unit_defs))
		definition = ClassicStatus.apply(definition, statuses, vt_combat)
		var adjusted := not is_same(definition, unit_defs[id])
		# 人材のほかの攻撃の技（#1112）があれば、隊長だけの型を作る。
		var extras: Variant = squad.get("leader_extra_skills", [])
		var has_extras: bool = extras is Array and not (extras as Array).is_empty()
		if not path.is_empty() or custom or adjusted or has_extras:
			var more: Array = _classic_more(squad, custom and skill.kind == CombatSkill.Classic.KIND, type_index, catalog)
			var charge: Dictionary = _classic_charge(squad, custom and skill.kind == CombatSkill.Classic.KIND, type_index, catalog)
			var key := [id, path, skill, gear, personal, followup, squad.get("script_skill_id", ""), squad.get("leader_skill_id", ""), statuses, more, charge,
				extras if has_extras else []]
			if not overrides.has(key):
				var rig := MotionRig.load_file(path) if not path.is_empty() else {}
				var source := path
				if rig.is_empty() and (custom or adjusted):
					var base: Dictionary = motion_rigs.get(index, {})
					rig = base.get("data", {})
					source = base.get("path", "")
				if custom or not rig.is_empty() or adjusted or has_extras:
					# 部隊の技（leader_skill）が無いときは、兵種の欄 classic_skills の技を持たせる（#2089）。今までは、
					# 能力を上げる技などで型を作り直すと兵種の技が外れ、隊長だけ技を使わなくなっていた（部下は兵種の型のまま）。
					var own := _type_classic_list(definition) if not custom else []
					if not own.is_empty():
						followup = {"classic": own[0].classic}
						more = []
						for entry: Dictionary in own.slice(1):
							more.append(entry)
						# 人材の原作式のほかの技（#1112）は兵種の技の後ろに足す。兵種と同じ技は重ねない（#2834 D）。
						more.append_array(_extra_rows(squad, true, type_index, catalog, ClassicShare.MAX_SKILLS - 1 - more.size(),
							own.map(func(entry: Dictionary) -> String: return entry.id)))
					overrides[key] = _add_motion_type(id, definition, source, rig, skill if custom else (own[0].skill if not own.is_empty() else {}), type_index, followup)
					# 型の姿（段階 S5）：技の付け替え・unit_skills が今の兵種と攻撃の技を型から読む。
					unit_skills.forms[overrides[key]] = [id, String(squad.get("leader_skill_id", "")) if custom else ""]
					_name_summon_skill(overrides[key], String(squad.get("leader_skill_id", "")))
					_add_learned_extras(overrides[key], more, id, definition, source, rig, type_index, charge)
					# 1つ目が新方式の技（または兵種の既定の攻撃）なら、新方式のほかの技（#1112）を付ける。
					var new_extras: Array = []
					if has_extras and not (custom and skill.kind == CombatSkill.Classic.KIND) and own.is_empty():
						new_extras = _extra_rows(squad, false, type_index, catalog, CombatSkill.PERSON_EXTRA_LIMIT)
						_add_skill_alternates(overrides[key], new_extras, id, definition, source, rig, type_index)
					_add_leader_learn_chain(overrides[key], squad, definition, source, rig, type_index, custom, own, more, charge,
						not new_extras.is_empty())
				else:
					overrides[key] = index
			index = overrides[key]
		result.append(index)
	return result


# 補正や人材の技で作り直した隊長の型の鎖（#2672）。覚えた技はほかの技へ足し、replace は1つ目の技にも当てる。
func _add_leader_learn_chain(base: int, squad: Dictionary, def: Dictionary, path: String, rig: Dictionary,
		type_index: Dictionary, custom: bool, own: Array, more: Array, charge: Dictionary, new_extras := false) -> void:
	var id := String(squad.leader)
	# 台本が指定して撃つ技の型は、覚える技で変えない。
	if not def.has("learn") or squad.has("script_skill_id"):
		return
	var learn_rows := _learn_rows(id, def)
	if learn_rows.is_empty():
		return
	var entries := own.slice(0, 1)
	# 兵種の技が無く新方式のほかの技（#1112）を付けた隊長は、原作式の覚える技を足さない（#2834、A のレビューの残り②）。
	# 原作式の技と新方式のほかの技は1つの型に混ぜられない（C++ が断る）ので、覚えた型に替えるとほかの技が消えていた。
	# 1つ目が新方式の技の隊長（下の custom の分岐）と同じ扱い。決め事：覚えた後も新方式のほかの技を残す（2026-12-27）。
	# new_extras：この型に新方式のほかの技を付けたか。
	if new_extras:
		_target_warn("兵種 %s の隊長は新方式のほかの技を持つため、覚える技（learn）は足せません。" % id)
		return
	if custom:
		var skill: Dictionary = squad.leader_skill
		if skill.kind != CombatSkill.Classic.KIND:
			_target_warn("兵種 %s の隊長の技が原作式でないため、覚える技（learn）は足せません。" % id)
			return
		entries = [{"id": String(squad.get("leader_skill_id", "")), "skill": skill, "classic": squad.get("leader_classic", {})}]
	# 1つ目の技の後ろに、型に付けたほかの技（兵種の2番目以降の技と、人材のほかの技 #1112）を並べる。
	# 今までは兵種の技だけで鎖を作っていたので、覚えると人材のほかの技が抜けた（#2834 A）。
	if not entries.is_empty():
		for entry: Dictionary in more:
			entries.append(entry if entry.has("id") else entry.merged({"id": ClassicShare._id_of(entry, _classic_skills)}, true))
	_add_chain(base, entries, learn_rows, _build_leader_learned.bind(squad, custom, id, def, path, rig, type_index, charge))


func _build_leader_learned(entries: Array, squad: Dictionary, custom: bool, id: String, def: Dictionary, path: String,
		rig: Dictionary, type_index: Dictionary, charge: Dictionary) -> int:
	var index := _build_learned(entries, id, def, path, rig, type_index, charge)
	var skill_id := String(entries[0].id) if custom else ""
	unit_skills.forms[index] = [id, skill_id]
	_name_summon_skill(index, skill_id)
	return index


static func homing_chain_slot(flags: int) -> int:
	return (flags >> 13) - 1


static func homing_child_slot(flags: int) -> int:
	return ((flags >> HOMING_CHILD_SLOT_SHIFT) & 31) - 1


static func _child_lua_channel(slot: int) -> int:
	# 旧子弾は4〜12、設置先の候補は13〜36、終点からの子弾は37〜52。
	return 5 + slot + (3 * CombatSkill.CHILD_OPTION_LIMIT if slot >= CombatSkill.CHILD_OPTION_LIMIT else 0)


static func _field_option_lua_channel(channel: int, slot: int) -> int:
	return 5 + CombatSkill.CHILD_OPTION_LIMIT * (1 + channel) + slot


func _valid_deployed_field_choices(groups: Dictionary, catalog: Dictionary) -> bool:
	if groups.is_empty():
		return false
	for key: Variant in groups:
		var group: Variant = groups[key]
		if key not in CombatSkill.FIELD_OPTION_BRANCHES or not group is Dictionary:
			return false
		var options: Variant = group.get("fields")
		var seconds: Variant = group.get("time")
		var minimum := 0.1 if key == "flight" else 0.0
		if not options is Array or options.is_empty() or options.size() > CombatSkill.CHILD_OPTION_LIMIT \
				or group.get("mode") not in CombatSkill.CHILD_MODES \
				or not ((seconds is int or seconds is float) and float(seconds) >= minimum and float(seconds) <= 10.0):
			return false
		for field: Variant in options:
			if not CombatSkill.valid(field, catalog) or field.kind != "ground_field":
				return false
	return true


func _valid_deployed_child(value: Dictionary, catalog: Dictionary, periodic := true) -> bool:
	var interval: Variant = value.get("interval")
	var power: Variant = value.get("power")
	if not ((power is int or power is float) and float(power) >= 0.05 and float(power) <= 2.0):
		return false
	if periodic and not ((interval is int or interval is float) and float(interval) >= 0.1 and float(interval) <= 10.0):
		return false
	if not periodic and (not value.has("projectiles") or value.has("interval")):
		return false
	var options: Variant = value.get("projectiles", [value.get("projectile")])
	if not options is Array or options.is_empty() or options.size() > CombatSkill.CHILD_OPTION_LIMIT \
			or (value.has("projectiles") and value.get("mode") not in CombatSkill.CHILD_MODES):
		return false
	for skill: Variant in options:
		if not skill is Dictionary or not CombatSkill.usable_as_child(skill, catalog):
			return false
	return true


func _valid_deployed_followup(value: Dictionary, catalog: Dictionary) -> bool:
	var field: Variant = value.get("field")
	var delay: Variant = value.get("delay")
	return CombatSkill.valid(field, catalog) and field.kind == "ground_field" \
		and (delay is int or delay is float) and float(delay) >= 0.0 and float(delay) <= 10.0


func _add_motion_type(id: String, def: Dictionary, path: String, rig: Dictionary, skill := {}, type_index := {}, followup := {}) -> int:
	var index := types.size()
	if not rig.is_empty() and MotionRig.validate(rig).is_empty():
		motion_rigs[index] = {"data": rig, "path": path}
		var strike: Dictionary = rig.get("clips", {}).get("spear", {})
		var config: Dictionary = strike.get("spear", {})
		if not config.is_empty():
			def = def.duplicate()
			def["fixed_strike"] = {"duration": strike.duration, "hit_start": config.hit_start,
				"hit_end": config.hit_end, "radius": def.get("motion_hit_radius", 0.3)}
	var defer_classic := bool(followup.get("defer_classic", false))
	var classic: Dictionary = followup.get("classic", {})
	if followup.has("classic"):
		followup = {}
	if skill.is_empty():
		# 兵種に直接書いた hooks は読まない（兵全員に付けない。#1539 §12-3）。技（passive・hooks）経由だけ写す。
		if def.has("hooks"):
			def = def.duplicate()
			def.erase("hooks")
	else:
		def = CombatSkill.apply(def, skill, type_index)
		# 「技を使った」（#1539 段階 H3）を出せる型の印。常に効く技は攻撃の形を変えないので付けない。
		if skill.kind != "passive":
			def["_hook_cast"] = true
		if vt_combat:
			def = UnitStats.with_skill_damage(def, skill)
			# 原作式は入口の mp を発動時に引く。負の値も渡さないと、最大を超えて
			# 魔力を貯める技が消費なしの技になり、次の大技を使えない（#2092、#2328）。
			if skill.kind == CombatSkill.Classic.KIND and float(classic.get("mp", 0.0)) != 0.0:
				def[UnitStats.SKILL_MP] = float(classic.mp)
			# 移植作品の開幕動員。部品名や長い待機時間だけでは開幕技と判断しない。
			if not classic.is_empty():
				var start := int(classic.get("entry", -1))
				var parts: Array = classic.get("parts", [])
				if start >= 0 and start < parts.size() and is_same(parts[start].get("opening_summon"), true):
					def["_classic_opening_summon"] = true
	CombatSkill.apply_homing_followups(def, followup)
	# 召喚の設定（段階 S2）を出せない古い戦闘ライブラリでは、今の召喚の道（C++ が出す）で動かす。
	if def.has("summon_options") and not native.has_method(&"summon_units"):
		def = def.duplicate(true)
		def.erase("summon_options")
		def.summon_wave.erase("deferred")
		summons.warn_once("old_native", "この戦闘ライブラリでは召喚の設定（summon）を使えません。今の召喚の動きで出します。")
	# 追加で登録する型（召喚や変身など）にも適用。元の兵種や全軍の撤退条件は変更しない。
	if _disable_unit_retreat and def.has("retreat_hp_pct"):
		def = def.duplicate()
		def.erase("retreat_hp_pct")
	types.append(def)
	type_ids.append(id)
	if def.get("death_line") is String and not String(def.death_line).strip_edges().is_empty():
		_death_lines = true
	if def.get("retreat_line") is String and not String(def.retreat_line).strip_edges().is_empty():
		_retreat_lines = true
	if def.get("death_skill") is String and not String(def.death_skill).strip_edges().is_empty():
		_death_skill_types[index] = String(def.death_skill).strip_edges()
	native.add_unit_type(def)
	set_native_vt_type(index, def)
	if not defer_classic and not skill.is_empty() and skill.kind == CombatSkill.Classic.KIND:
		_register_classic_skill(index, String(skill.name), classic)
	var circle: Dictionary = def.get("area_burst", {})
	if circle.has("arc_height") and native.has_method(&"get_arc_shots"):
		area_pulses_enabled = true
	var pulse_count := int(circle.get("pulse_count", 1))
	if pulse_count > 1 and native.has_method(&"set_area_burst_repeat"):
		if native.set_area_burst_repeat(index, pulse_count, float(circle.get("pulse_interval", CombatSkill.PULSE_INTERVAL_DEFAULT))):
			area_pulses_enabled = true
	return index


# 部下のアシストの部品を探すための、部隊の兵種ごとの status の部品（#1584）。
func _troop_status_parts(squad: Dictionary, unit_defs: Dictionary) -> Array:
	var out: Array = []
	var seen := {}
	for tr: Variant in squad.get("troops", []):
		var id := String(tr.get("type", "")) if tr is Dictionary else ""
		if seen.has(id) or not unit_defs.get(id) is Dictionary:
			continue
		seen[id] = true
		out += ClassicStatus.parts_of(unit_defs[id])
	return out


# 部隊ごとに、能力を上げる技（#1584）を当てた兵の型を足す：[{兵種ID: 型の番号}…]（部隊の並び）。
#   当てる部品は隊長のリーダー・部隊の部品と、その兵種の個人の部品。同じ組は1つの型を分け合う。
func _status_troop_types(squads: Array, unit_defs: Dictionary, type_index: Dictionary) -> Array:
	var out: Array = []
	var made := {}
	for squad: Dictionary in squads:
		var row := {}
		var leader_def: Variant = unit_defs.get(String(squad.get("leader", "")))
		var leader_own := ClassicStatus.parts_of(leader_def if leader_def is Dictionary else {}, squad.get("leader_classic_status"))
		for tr: Variant in squad.get("troops", []):
			var id := String(tr.get("type", "")) if tr is Dictionary else ""
			if row.has(id) or not type_index.has(id) or not unit_defs.get(id) is Dictionary:
				continue
			var parts := ClassicStatus.troop_parts(leader_own, ClassicStatus.parts_of(unit_defs[id]))
			if parts.is_empty():
				continue
			var key := [id, parts]
			if not made.has(key):
				var index: int = type_index[id]
				var base: Dictionary = motion_rigs.get(index, {})
				# 個人・隊長補正用の型にも共有後の技をすべて登録する。辞書だけを複製すると
				# 表示にはあってもネイティブ側に入口がなく、部下が通常攻撃しかしなくなる。
				var adjusted := ClassicStatus.apply(types[index], parts, vt_combat)
				var path := String(base.get("path", ""))
				var rig: Dictionary = base.get("data", {})
				var profiles := PackedInt32Array()
				for entry: Dictionary in _type_classic_list(adjusted):
					profiles.append(_add_motion_type(id, adjusted, path, rig, entry.skill, type_index, {"classic": entry.classic}))
				if profiles.is_empty():
					made[key] = _add_motion_type(id, adjusted, path, rig)
				else:
					made[key] = profiles[0]
					if profiles.size() > 1 and not _classic_call(&"set_unit_type_classic_alternates", [profiles[0], profiles.slice(1)]):
						_target_warn("部下の補正後の技を登録できませんでした。")
				if adjusted.has("learn"):
					_add_chain(made[key], _type_classic_list(adjusted), _learn_rows(id, adjusted),
						_build_learned.bind(id, adjusted, path, rig, type_index, {}))
			row[id] = made[key]
		out.append(row)
	return out


# 原作式の技の効果音（#1776）：音の ID を番号にする。書いていない・"@"・空なら −1。
func _classic_sound_number(value: Variant) -> int:
	if not value is String:
		return -1
	var name := String(value).strip_edges()
	if name.is_empty() or name == "@":
		return -1
	if not _classic_sound_numbers.has(name):
		_classic_sound_numbers[name] = _classic_sound_names.size()
		_classic_sound_names.append(name)
	return int(_classic_sound_numbers[name])


# 部品が出た知らせ（EV_CLASSIC_SOUND）を、表示側への知らせ {"type": "sound", "name": 音の ID} にする。
#   台詞（#1805）：EV_CLASSIC_MSG と、倒れた人（EV_DEATH）の兵種の death_line を {"type": "line"} にする。
func _queue_classic_sounds(ev: PackedFloat32Array) -> void:
	for row in range(0, ev.size(), 5):
		var kind := int(ev[row])
		var number := int(ev[row + 4])
		var unit := int(ev[row + 1])
		if kind == EV_CLASSIC_SOUND:
			if number >= 0 and number < _classic_sound_names.size():
				view_events.append({"type": "sound", "name": _classic_sound_names[number], "unit": unit})
		elif kind == EV_CLASSIC_MSG:
			if number >= 0 and number < _classic_line_texts.size():
				view_events.append(_line_for(_classic_line_texts[number], unit))
				_talk.on_skill_line(unit, ClassicLooks.original_fps)
		elif kind == EV_CLASSIC_FLASH:
			# 3つ目は地図の世代（#2724）。切替の直後に作り直した表示が、新しい地図の命中だけを出すのに使う。
			classic_hit_flashes.append([unit, number, map_switches])
			if classic_hit_flashes.size() > 512:
				classic_hit_flashes.pop_front()
		elif kind == EV_CLASSIC_CUTIN:
			if number >= 0 and number < _classic_cutins.size():
				var cutin: Dictionary = _classic_cutins[number].duplicate()
				cutin["cutin_type"] = cutin["type"]
				cutin["type"] = "cutin"
				cutin["unit"] = unit
				view_events.append(cutin)
		elif kind == EV_RETREAT and number == 1 and _retreat_lines and unit >= 0 and unit < utype.size():
			var retreat_type := utype[unit]
			if retreat_type >= 0 and retreat_type < types.size() and types[retreat_type].get("retreat_line") is String:
				var said := String(types[retreat_type].retreat_line).strip_edges()
				if not said.is_empty() and said != "@":
					view_events.append(_line_for(said, unit))
		elif kind == 1 and _death_lines and unit >= 0 and unit < utype.size():
			var type_number := utype[unit]
			if type_number >= 0 and type_number < types.size() and types[type_number].get("death_line") is String:
				var text := String(types[type_number].death_line).strip_edges()
				if not text.is_empty() and text != "@":
					view_events.append(_line_for(text, unit))
	# 戦況の台詞（兵種の talk）：技の台詞を読んだ後に回す（技の台詞の後の待ちを先に入れるため）。
	if _talk.active:
		for said in _talk.step(self, ClassicLooks.original_fps):
			view_events.append(_line_for(String(said[1]), int(said[0])))


# 台詞の知らせに、話す人の顔の絵（兵種の face）と出ている長さ（決まりの btl_msgtime、コマ）を足す（#1818）。
func _line_for(text: String, unit: int) -> Dictionary:
	var ev := line_event(text, unit)
	var face := ""
	if unit >= 0 and unit < utype.size():
		var type_number := utype[unit]
		if type_number >= 0 and type_number < types.size() and types[type_number].get("face") is String:
			face = String(types[type_number].face)
	ev["face"] = face
	ev["frames"] = clampi(int(rules.get("btl_msgtime", LINE_FRAMES)), 1, 6000)
	if rules.has("face_colorkey"):
		ev["face_key"] = rules.face_colorkey
	return ev


# カットインの番号（#1923）。cutin が無い・一枚絵が無い（nopic でもない）なら −1。
func _classic_cutin_number(part: Dictionary, ref := "") -> int:
	var options := CombatSkill.Classic.cutin_options(part.get("cutin"))
	if options.is_empty():
		return -1
	var picture := String(part.get("cutin_picture", "")) if part.get("cutin_picture") is String else ""
	if picture.is_empty() and not options.nopic:
		return -1
	options["picture"] = picture
	var use_type1_exit: bool = (options.type == 1 and not options.nopic
		and int(options.get("phantom_visible", 0)) == 0
		and is_same(part.get("vt_type1_hold_then_exit"), true))
	if use_type1_exit:
		options["vt_type1_hold_then_exit"] = true
	var use_phantom_parent_wake: bool = (ref == "hk_sakenomiga_heaven#sakenomiga_heaven"
		and is_same(part.get("vt_chain"), true) and not picture.is_empty()
		and picture.get_file() == "cut_sakenomiga.png"
		and String(part.get("cutin")) == "type*1,y*50,zoom*100,stop,phantom*3,slide*45,wake_time*30")
	if use_phantom_parent_wake:
		options["vt_type1_phantom_parent_wake"] = true
	var key := "%s|%s|%d|%d" % [String(part.get("cutin")), picture, int(use_type1_exit), int(use_phantom_parent_wake)]
	if not _classic_cutin_numbers.has(key):
		_classic_cutin_numbers[key] = _classic_cutins.size()
		_classic_cutins.append(options)
	return int(_classic_cutin_numbers[key])


# 台詞の番号（#1805）。書いていない・"@"・空なら −1。
func _classic_line_number(value: Variant) -> int:
	if not value is String:
		return -1
	var text := String(value).strip_edges()
	if text.is_empty() or text == "@":
		return -1
	if not _classic_line_numbers.has(text):
		_classic_line_numbers[text] = _classic_line_texts.size()
		_classic_line_texts.append(text)
	return int(_classic_line_numbers[text])


# 「台詞@声の ID」を表示側への知らせにする（最後の @ の後ろが声。$ は改行。原作の書き方）。
static func line_event(text: String, unit: int) -> Dictionary:
	var words := text
	var voice := ""
	var at := text.rfind("@")
	if at >= 0:
		words = text.substr(0, at)
		voice = text.substr(at + 1).strip_edges()
	return {"type": "line", "unit": unit, "text": words.replace("$", "\n").strip_edges(), "voice": voice}


# #2290: 原作で幅を継承しないRUの光線だけ、表示上の幅を0から伸ばす。
static func _classic_ru_laser_render_eligible(ref: String, part: Dictionary) -> bool:
	if ref != "hk_b_sakenomi#b_sakenomi_nt7" or part.has("w") or not is_same(part.get("d360"), true):
		return false
	if not is_same(part.get("center"), "end") or not is_same(part.get("func"), "missile") \
			or not is_same(part.get("movetype", "straight"), "straight"):
		return false
	const FIELDS := {"damage": -3, "h": 300, "time": 16, "a": 220, "resize_interval": 3, "resize_w": 1, "resize_w_max": 6}
	for field: String in FIELDS:
		var value: Variant = part.get(field)
		if not (value is int or value is float) or float(value) != float(FIELDS[field]):
			return false
	if not str(part.get("image", "")).ends_with("/laser_1.png"):
		return false
	return not (part.get("homing") or part.get("homing2") or part.get("follow") or part.get("wave")
		or part.get("wave_rotate") or part.get("vt_d360_hitbox") or part.get("resize_h") or part.get("resize_y")
		or part.get("height") or part.get("ground"))


# #2522: Mark only the six imported stone clouds, not other uses of the cloud image.
static func _classic_stone_cloud_look_fields(ref: String, part: Dictionary) -> Dictionary:
	if part.has("stone_cloud_owner"):
		part = part.duplicate()
		part.erase("stone_cloud_owner")
	if (not is_same(part.get("center"), true)
			or not is_same(part.get("homing"), true) or part.get("func") != "missile"
			or part.get("w") != 48 or part.get("h") != 48 or part.get("a") != 150
			or part.get("damage") != -3 or String(part.get("image", "")).get_file() != "m_cloud_6.png"):
		return part
	for element: String in ["ligh", "fire", "wate", "eart", "wind", "thun"]:
		if ref == "hk_f_kenja_%s__mute#f_kenja_%s_nt1" % [element, element]:
			if element == "ligh" and not is_same(part.get("vt_draw"), true):
				return part
			if element != "ligh" and part.has("vt_draw"):
				return part
			var look := part.duplicate()
			look["stone_cloud_owner"] = "hk_kenja_" + element
			return look
	return part


# Preserve the terminal hude ground sprite's original minimum display width.
static func _classic_hude_ground_look_fields(ref: String, part: Dictionary) -> Dictionary:
	if part.has("hude_ground_width"):
		part = part.duplicate()
		part.erase("hude_ground_width")
	if ref != "hk_b_hude_a#b_hude_a_nt4" or not is_same(part.get("vt_draw"), true) or not is_same(part.get("ground"), true):
		return part
	if part.get("func") != "none" or String(part.get("image", "")).get_file() != "sakura_1.png":
		return part
	var expected := {"w": 68, "h": 84, "resize_w": -12, "resize_h": -4, "resize_a": -18, "a": 210, "time": 10}
	for key: String in expected:
		if part.get(key) != expected[key]:
			return part
	for key: String in part:
		if key.begins_with("resize_") and not expected.has(key):
			return part
	var look := part.duplicate()
	look["hude_ground_width"] = true
	return look


static func _classic_spin_look_fields(ref: String, part: Dictionary) -> Dictionary:
	# #2233: paired imported dark-magic overlays; only the post-native appearance copy changes.
	var spin := -30 if ref == "hk_m_dark#m_dark_nt4" else (30 if ref == "hk_m_dark#m_dark_nt4b" else 0)
	if spin != 0:
		if part.get("rotate") != spin or not is_same(part.get("d360"), true) or not is_same(part.get("center"), true) or part.get("func") != "missile" or part.get("movetype", "straight") != "straight":
			return part
		if part.get("damage") != -3 or part.get("w") != 53 or part.get("h") != 53 or part.get("time") != 23 or part.get("start_random_degree") != 360 or not str(part.get("image", "")).ends_with("/d_darklay_2.png"):
			return part
		if part.get("follow") or part.get("homing") or part.get("homing2") or part.get("wave") or part.get("wave_rotate") or part.get("send_image_degree") or part.get("d360_adj") or part.get("start_degree") or part.get("start_degree_type") or part.get("vt_d360_hitbox"):
			return part
		var overlay := part.duplicate()
		overlay["rotate"] = -float(spin)
		return overlay
	# #2233: only the verified imported bento graphic; do not change native rotation.
	if ref != "hk_b_bentou#b_bentou" or part.get("rotate") != -60 or not is_same(part.get("d360"), true) or part.get("movetype") != "throw":
		return part
	if part.get("func", "missile") != "missile" or part.get("follow") or part.get("homing") or part.get("homing2") or part.get("wave") or part.get("wave_rotate") or part.get("send_image_degree") or part.get("d360_adj") or part.get("start_degree") or part.get("start_degree_type") or part.get("vt_d360_hitbox"):
		return part
	var look := part.duplicate()
	look["rotate"] = 60.0
	return look


static func _classic_misya_flash_look_fields(ref: String, part: Dictionary) -> Dictionary:
	# #2229: the verified imported Misya hit light is white, independently of body RGB.
	if ref not in ["hk_misya_devour#misya_devour_nt2", "hk_misya_devour#misya_devour_nt3",
			"hk_misya_devour__mute#misya_devour_nt2", "hk_misya_devour__mute#misya_devour_nt3"]:
		return part
	if not is_same(part.get("vt_draw"), true) or part.get("flash") != 1 or part.get("flash_anime") != 9:
		return part
	if not part.get("flash_image") is String or part.flash_image.get_file() != "pipochi_9.png":
		return part
	if not part.get("color") is String or part.color.replace(" ", "") != "50,50,50":
		return part
	var look := part.duplicate()
	look["vt_misya_white_hit_flash"] = true
	return look


# 原作式の技を C++ に登録する呼び出しは、ここを通して記録する（#2770）。
# 途中保存には技の表（部品・つなぎ・兵種の技の番号）が入らないため、地図を切り替えた後の保存を読むときに
# 新しく作る計算（_checkpoint_candidate）へ、開始時までの呼び出しを同じ順で繰り返して同じ番号の表を作り直す。
func _classic_call(method: StringName, args: Array) -> Variant:
	_classic_calls.append([method, args.duplicate(true)])
	return native.callv(method, args)


# 原作式の技（#1493 段階2）：部品を C++ に足し、つなぎ（next など）を番号で入れ、兵種に持たせる。
# 解決できなかった技（resolve が空）は登録せず知らせる（兵種は普通の兵として動く）。
func _register_classic_skill(type_number: int, label: String, classic: Dictionary, known_types := {}) -> void:
	var parts: Variant = classic.get("parts")
	if not parts is Array or parts.is_empty():
		_target_warn("原作式の技（%s）の部品を読めませんでした。普通の兵として出します。" % label)
		return
	var numbers := PackedInt32Array()
	var names: Array = classic.get("names", [])
	var unit_index: Dictionary = known_types   # 兵種 ID → 素の型の番号（召喚の兵種、#1583）
	if unit_index.is_empty():
		unit_index = {}
		for i in range(type_ids.size() - 1, -1, -1):
			unit_index[type_ids[i]] = i
	for part: Dictionary in parts:
		if String(part.get("func", "")) == "summon":
			_classic_summons = true
		var ref := str(names[numbers.size()]) if numbers.size() < names.size() else ""
		var native_fields := CombatSkill.Classic.native_part(part, _vt_attr_index, unit_index)
		# #2312: for the two imported Scorpion Body Press entries, turning the caster
		# must not reverse its base sprite. All projectile and unit directions stay live.
		if ref in ["hk_ssrn_sw__525_ssrhm#ssrn_sw", "hk_ssrn_sw_weak#ssrn_sw_weak"] \
			and part.get("start_degree_turnunit", false) == true \
			and part.get("start_degree_type", 0) == 4 and part.get("start_degree", 0) == 180 \
			and part.get("slide", 0) == -400000 and part.get("slide_speed", 0) == 30000:
			native_fields["vt_keep_sprite_mirror"] = true
		if native_fields.get("flash_hit", false):
			_classic_flash_parts = true
		var sound_number := _classic_sound_number(part.get("sound"))
		if sound_number >= 0:
			native_fields["sound"] = sound_number
		# 入口・連鎖先を問わず、部下に付いた技には隊長の「台詞@声」を登録しない。
		# 効果音は上で別に登録する。声を含まないテキスト告知はそのまま残す。
		var message: Variant = part.get("msg")
		if classic.get("leader_grant", false) and message is String and "@" in message:
			message = null
		var line_number := _classic_line_number(message)
		if line_number >= 0:
			native_fields["msg"] = line_number
		var cutin_number := _classic_cutin_number(part, ref)
		if cutin_number >= 0:
			native_fields["cutin"] = cutin_number
		var number: int = _classic_call(&"add_classic_part", [native_fields])
		numbers.append(number)
		var look_fields := _classic_misya_flash_look_fields(ref, _classic_spin_look_fields(ref, part))
		_note_classic_look(number, _classic_hude_ground_look_fields(ref, _classic_stone_cloud_look_fields(ref, look_fields)))
		if number >= 0 and _classic_ru_laser_render_eligible(ref, part):
			classic_ru_laser_render_parts[number] = true
		# #2229: preserve every native number, not just the first registration of a ref.
		if number >= 0 and ref in ["hk_devour#devour_nt2", "hk_devour#devour_nt3"]:
			classic_devour_flash_parts[number] = true
	for link: Array in classic.get("next", []):
		var targets := PackedInt32Array()
		for to: int in link[2]:
			targets.append(numbers[to])
		_classic_call(&"set_classic_part_next", [numbers[link[0]], link[1], targets])
	for i in mini(names.size(), numbers.size()):
		# 外部から元の技を指定したときに、部下用の音声を除いた部品で置き換えない。
		if classic.get("leader_grant", false) and "@" in str(parts[i].get("msg", "")):
			continue
		if numbers[i] >= 0 and not _classic_ref_index.has(names[i]):
			_classic_ref_index[names[i]] = numbers[i]
	var skill_number: int = _classic_call(&"add_classic_skill", [numbers[int(classic.get("entry", 0))]])
	if skill_number < 0 or not _classic_call(&"set_unit_type_classic_skill", [type_number, skill_number,
			float(classic.get("range_min", 0.0)), float(classic.get("check", 0.0))]):
		_target_warn("原作式の技（%s）を兵種に登録できませんでした。普通の兵として出します。" % label)
		return
	classic_enabled = true
	# gun_delay（#1824）：入口の部品の「名前*回数」。同じ名前の技は、使った後その回数の行動のあいだ使わない。
	var entry_index := int(classic.get("entry", 0))
	if entry_index >= 0 and entry_index < parts.size() and native.has_method(&"set_unit_type_classic_gun_delay"):
		var gun := gun_delay_of(parts[entry_index].get("gun_delay"), label)
		if not gun.is_empty():
			if not _gun_keys.has(gun[0]):
				_gun_keys[gun[0]] = _gun_keys.size()
			if int(_gun_keys[gun[0]]) >= GUN_KEYS or not _classic_call(&"set_unit_type_classic_gun_delay", [type_number, int(_gun_keys[gun[0]]), gun[1]]):
				_target_warn("原作式の技（%s）の gun_delay を登録できませんでした。待ち無しで使います。" % label)


# gun_delay の値「名前*回数」を [名前, 回数] にする（#1824）。名前が無ければ技の名前、回数が無いか 1 未満なら無し（[]）。
static func gun_delay_of(value: Variant, fallback: String) -> Array:
	if value is int or value is float:
		return [fallback, int(value)] if int(value) >= 1 else []
	if not value is String:
		return []
	var text := String(value).strip_edges()
	if text.is_empty() or text == "@":
		return []
	var name := fallback
	var count_text := text
	var star := text.rfind("*")
	if star >= 0:
		name = text.substr(0, star).strip_edges()
		count_text = text.substr(star + 1).strip_edges()
		if name.is_empty():
			name = fallback
	if not count_text.is_valid_int() or int(count_text) < 1:
		return []
	return [name, mini(int(count_text), 10000)]


# ---------- 補助の技と対象選び（#1383 成長⑤） ----------
const EV_BUFF := 6
const TARGET_BASE_NUMBERS := {"self": 0, "impact": 2, "person": 3, "mark": 4}
const TARGET_SHAPE_NUMBERS := {"circle": 0, "fan": 1, "line": 2, "area": 3, "all": 4}
const TARGET_SIDE_NUMBERS := {"ally": 0, "enemy": 1, "both": 2}
const TARGET_ROLE_BITS := {"leader": 1, "troop": 2, "building": 4}
const TARGET_PICK_NUMBERS := {"all": 0, "nearest": 1, "hp_low": 2, "hurt": 3, "random": 4, "lua": 5}
const TARGET_UNKNOWN := -2   # 名前が無い（誰も当てはまらない）。-1 は「使わない」


# この戦闘の人材ID（出撃枠の本人。遅れて出る部隊も含む）を文字の順に並べた番号。
func _target_persons_of(stage: Dictionary) -> Dictionary:
	var ids := PackedStringArray()
	var owners: Array = stage.get("_owners", [])
	for slot in stage.get("squads", []).size():
		var id := _stage_person(owners, stage.squads[slot], slot)
		if not id.is_empty() and not ids.has(id):
			ids.append(id)
	ids.sort()
	var numbers := {}
	for i in ids.size():
		numbers[ids[i]] = i
	return numbers


# 補助の技を持つ型に、目印・対象選び・かける状態を登録する（部隊を置く前、begin の前）。
#   目印と人材の番号は、補助の技か select_units を使う Lua がある戦闘だけ登録する（無い戦闘の途中保存は版28以下のまま）。
func _register_target_select() -> void:
	_ally_buff_types.clear()
	_target_skill_types.clear()
	_target_points.clear()
	_target_areas.clear()
	for index in types.size():
		if types[index].get("ally_buff") is Dictionary:
			_ally_buff_types.append(index)
		elif _has_skill_target(types[index]):
			_target_skill_types.append(index)
	if _ally_buff_types.is_empty() and _target_skill_types.is_empty() and not _target_by_script:
		return
	if not native.has_method(&"set_unit_type_ally_buff"):
		_target_warn("この戦闘ライブラリは補助の技と select_units に対応していません。")
		_ally_buff_types.clear()
		_target_skill_types.clear()
		_target_by_script = false
		return
	_register_target_marks()
	for index: int in _ally_buff_types:
		_register_ally_buff_type(index)
	for index: int in _target_skill_types:
		_register_target_skill_type(index)


# 型 definition が target の欄を書いた範囲の技・回復の技か（#1792。補助の技は別に数える）。
static func _has_skill_target(definition: Dictionary) -> bool:
	return definition.get("target") is Dictionary and not definition.get("ally_buff") is Dictionary \
		and (definition.has("area_burst") or definition.has("ally_heal"))


# target の欄を書いた範囲の技・回復の技の型 index に、対象選びを登録する（#1792）。
#   C++ はこの登録があるときだけ、当てる相手・回復する相手を共通の対象選びで決める（無い型は今までの決め方）。
func _register_target_skill_type(index: int) -> void:
	var definition: Dictionary = types[index]
	var label := "%s（%s）" % ["範囲の技" if definition.has("area_burst") else "回復の技", type_ids[index]]
	if not native.set_unit_type_target(index, _native_target(definition.target, label)):
		_target_warn("%sの対象の指定を戦闘に登録できません。" % label)


# 地図の地点・区域を、名前の文字の順に目印として C++ へ登録する。
#   続けて、名前（event_name）の付いた地図の物（城門など）を、名前の文字の順に点の目印として足す（#1792）。
#   物の点は、物が占めるマスの真ん中の平均。地点・区域と同じ名前の物は足さない（地点・区域が先）。
#   目印は途中保存に入らないが、読み直すときも始めの地図からこの関数で同じ順に登録し直すので、番号は同じになる。
func _register_target_marks() -> void:
	var names := {}
	for point_name: Variant in map.points:
		names[String(point_name)] = true
	for point_name: Variant in map.areas:
		names[String(point_name)] = true
	var order := PackedStringArray(names.keys())
	order.sort()
	for mark_name: String in order:
		if map.points.has(mark_name):
			var point: Vector2 = map.points[mark_name]
			_target_points[mark_name] = native.add_target_mark(0, point, point)
		if map.areas.has(mark_name):
			var rect: Rect2i = map.areas[mark_name]
			_target_areas[mark_name] = native.add_target_mark(1, Vector2(rect.position), Vector2(rect.end - Vector2i.ONE))
	var objects := {}
	for ob: Variant in map.objects:
		var object_name := String(ob.get("event_name", "")).strip_edges() if ob is Dictionary else ""
		if not object_name.is_empty() and not names.has(object_name):
			objects[object_name] = true
	var object_order := PackedStringArray(objects.keys())
	object_order.sort()
	for object_name: String in object_order:
		var ob := map.object_by_event_name(object_name)   # 同じ名前の物が2つ以上なら空（どれか決まらないので足さない）
		if ob.is_empty():
			continue
		var cells: Array[Vector2i] = map.object_cells(ob)
		if cells.is_empty():
			continue
		var sum := Vector2.ZERO
		for cell: Vector2i in cells:
			sum += Vector2(cell) + Vector2(0.5, 0.5)
		var point := sum / float(cells.size())
		_target_points[object_name] = native.add_target_mark(0, point, point)


# 補助の技の型 index に、対象選びとかける状態を登録する（後から足した型にも使う）。
func _register_ally_buff_type(index: int) -> void:
	var definition: Dictionary = types[index]
	var buff: Dictionary = definition.ally_buff
	var label := String(buff.get("skill", type_ids[index]))
	var target: Dictionary = definition.get("target", {})
	var status := String(buff.get("status", ""))
	var effect := effect_ids.find(status) if not status.is_empty() else -1
	if not status.is_empty() and effect < 0:
		_target_warn("補助の技（%s）の状態 %s が作品にありません。" % [label, status])
		return
	if not native.set_unit_type_target(index, _native_target(target, "補助の技（%s）" % label)) \
			or not native.set_unit_type_ally_buff(index, effect, int(buff.get("stacks", 1)),
				bool(buff.get("cast_when_missing", true)), float(buff.get("first_delay", 0.0))):
		_target_warn("補助の技（%s）を戦闘に登録できません。" % label)


# 作品の名前で書いた対象選びを、戦闘の計算が読む番号の表に直す（§2.5）。label は警告の頭（例「補助の技（歌唱）」）。
func _native_target(target: Dictionary, label: String) -> Dictionary:
	var spec := {}
	var base := String(target.get("base", "self"))
	spec["base"] = int(TARGET_BASE_NUMBERS.get(base, 0))
	if base == "person":
		spec["base_ref"] = _target_number(_target_person_numbers, target.get("base_person"), "人材", label)
	elif base == "mark":
		var mark := String(target.get("base_mark", ""))
		spec["base_ref"] = int(_target_points[mark]) if _target_points.has(mark) \
			else _target_number(_target_areas, mark, "地点・区域", label)
	var shape := String(target.get("shape", "circle"))
	spec["shape"] = int(TARGET_SHAPE_NUMBERS.get(shape, 0))
	if shape == "area":
		spec["area"] = _target_number(_target_areas, target.get("area"), "区域", label)
	for key: String in ["radius", "angle", "length", "width", "hp_below"]:
		if target.has(key):
			spec[key] = float(target[key])
	spec["side"] = int(TARGET_SIDE_NUMBERS.get(String(target.get("side", "ally")), 0))
	if target.has("roles"):
		var bits := 0
		for role: Variant in target.roles:
			bits |= int(TARGET_ROLE_BITS.get(String(role), 0))
		spec["roles"] = bits
	spec["include_self"] = bool(target.get("include_self", true))
	spec["skip_affected"] = bool(target.get("skip_affected", false))
	if target.has("persons"):
		var persons := PackedInt32Array()
		for id: Variant in target.persons:
			persons.append(_target_number(_target_person_numbers, id, "人材", label))
		spec["persons"] = persons
	if target.has("unit_types"):
		var kinds := PackedInt32Array()
		for id: Variant in target.unit_types:
			var found := false
			for index in type_ids.size():
				if type_ids[index] == String(id):
					kinds.append(index)
					found = true
			if not found:
				kinds.append(TARGET_UNKNOWN)
				_target_warn("%sの兵種 %s がこの戦闘にいません。" % [label, String(id)])
		spec["unit_types"] = kinds
	if target.has("in_area"):
		spec["in_area"] = _target_number(_target_areas, target.in_area, "区域", label)
	for key: String in ["with_status", "without_status"]:
		if target.has(key):
			var found := effect_ids.find(String(target[key]))
			spec[key] = found if found >= 0 else TARGET_UNKNOWN
	spec["pick"] = int(TARGET_PICK_NUMBERS.get(String(target.get("pick", "all")), 0))
	spec["count"] = int(target.get("count", 1))
	return spec


# 名前 → 番号。無ければ「誰も当てはまらない」印にして、警告を戦闘ごとに1回だけ出す。
func _target_number(numbers: Dictionary, name: Variant, what: String, label: String) -> int:
	if name is String and numbers.has(name):
		return int(numbers[name])
	_target_warn("%sの%s %s がこの戦闘にありません（誰にもかけません）。" % [label, what, str(name)])
	return TARGET_UNKNOWN


func _target_warn(message: String) -> void:
	if not target_warnings.has(message):
		target_warnings.append(message)
		push_warning(message)


# 出撃枠の本人（部隊の先頭）に人材の番号を付ける。補助の技も select_units も無い戦闘では付けない（途中保存の版を変えない）。
func _mark_person_unit(person: String, squad: int) -> void:
	if (_ally_buff_types.is_empty() and _target_skill_types.is_empty() and not _target_by_script) \
			or not _target_person_numbers.has(person):
		return
	var members: PackedInt32Array = native.get_squad_members(squad)
	if not members.is_empty():
		native.set_unit_person(members[0], int(_target_person_numbers[person]))


# 命中時・かけたときの Lua の本文に select_units があるか（あれば人材の番号と目印を登録する）。
func _hit_lua_selects() -> bool:
	for entry: Array in _skill_hit_sources:
		if entry.size() > 1 and entry[1] is String and String(entry[1]).contains("select_units"):
			return true
	return false


# ギミックの開始条件（trigger.lua）の本文に select_units があるか（#1792）。あれば人材の番号と目印を登録する。
#   地図の切り替え先の台本も含める（開始時に登録しておかないと、途中から番号を付けられないため）。
static func _gimmick_trigger_selects(programs: Array) -> bool:
	for program: Variant in programs:
		var trigger: Variant = program.get("trigger") if program is Dictionary else null
		var source: Variant = trigger.get("lua") if trigger is Dictionary else null
		if source is String and String(source).contains("select_units"):
			return true
	return false


# 「Luaで選ぶ」（pick: "lua"）の本文を型ごとに組み立てる。同じ本文は1回だけ。
func _setup_target_pick_lua() -> void:
	_target_pick_runner = null
	_target_pick_mask = PackedByteArray()
	_target_pick_programs.clear()
	_target_pick_problems.clear()
	_target_person_ids = PackedStringArray()
	_target_person_ids.resize(_target_person_numbers.size())
	for id: Variant in _target_person_numbers:
		var number := int(_target_person_numbers[id])
		if number >= 0 and number < _target_person_ids.size():
			_target_person_ids[number] = String(id)
	_target_pick_compiled.clear()
	for index: int in _ally_buff_types:
		_setup_target_pick_type(index)


# 補助の技の型 index の「Luaで選ぶ」を組み立てる（後から足した型にも使う）。
func _setup_target_pick_type(index: int) -> void:
	var target: Variant = types[index].get("target", {})
	if not target is Dictionary or target.get("pick") != "lua":
		return
	var source: Variant = target.get("pick_lua", "")
	if not source is String or String(source).is_empty():
		return
	var label := String(types[index].ally_buff.get("skill", type_ids[index]))
	if _target_pick_runner == null:
		_target_pick_runner = TargetPickLua.new()
	if not _target_pick_compiled.has(source):
		var key := str(index)
		var problem := _target_pick_runner.compile(key, source)
		_target_pick_compiled[source] = key if problem.is_empty() else ""
		if not problem.is_empty():
			_target_warn("補助の技（%s）の「Luaで選ぶ」: %s" % [label, problem])
	var program: String = _target_pick_compiled[source]
	if program.is_empty():
		return
	if _target_pick_mask.size() < types.size():
		_target_pick_mask.resize(types.size())
	_target_pick_mask[index] = 1
	_target_pick_programs[index] = program


# 計算の途中で C++ から呼ばれる（§2.5）。rows は [番号, 体力, 最大, 距離, 隊長, 人材の番号, 型] の並び。
func _evaluate_target_pick_lua(profile: int, caster: int, rows: Array) -> PackedInt32Array:
	var program: String = _target_pick_programs.get(profile, "")
	if program.is_empty() or _target_pick_runner == null:
		return PackedInt32Array()
	var target: Dictionary = types[profile].get("target", {})
	var table: Array = []
	for row: Variant in rows:
		if not row is PackedFloat32Array or row.size() < 7:
			continue
		var person := int(row[5])
		var kind := int(row[6])
		table.append({"u": int(row[0]), "hp": row[1], "max_hp": row[2], "dist": row[3], "leader": row[4] != 0.0,
			"person": _target_person_ids[person] if person >= 0 and person < _target_person_ids.size() else "",
			"type": type_ids[kind] if kind >= 0 and kind < type_ids.size() else ""})
	var result := _target_pick_runner.evaluate(program, caster, int(target.get("count", 1)), table)
	var problem: String = result.problem
	if not problem.is_empty() and not _target_pick_problems.has(program):
		_target_pick_problems[program] = true
		var label := String(types[profile].get("ally_buff", {}).get("skill", type_ids[profile]))
		push_warning("補助の技（%s）の「Luaで選ぶ」: %s" % [label, problem])
	return result.chosen


# Lua の select_units{...}（刻みの外だけ）。誤りは文で返し、Lua の側で error にする。
func _script_select_units(caster: int, raw: Variant) -> Variant:
	if not raw is Dictionary:
		return "select_units には表 {...} を渡してください。"
	var target := {}
	for key: Variant in raw:
		var value: Variant = raw[key]
		if String(key) in ["roles", "persons", "unit_types"] and value is Dictionary and value.is_empty():
			value = []
		target[key] = value
	if target.get("pick") == "lua":
		return "select_units では pick = \"lua\" は使えません。"
	# 基準「指定のユニット」（#1468 段階C §1.6）：base_unit の人を「自分」にして選ぶ（倒れた人の場所も基準にできる）。
	#   味方・敵と include_self は base_unit の人から見た向き。技の欄 target には無い（Lua の select_units だけ）。
	var from := caster
	if target.get("base") == "unit" or target.has("base_unit"):
		if target.get("base") != "unit":
			return "select_units の base_unit は base = \"unit\" のときだけ書けます。"
		var chosen: Variant = target.get("base_unit")
		if not Growth.is_number(chosen):
			return "select_units の base = \"unit\" には base_unit（ユニット番号）が要ります。"
		if float(chosen) != floorf(float(chosen)) or float(chosen) < 0.0 or float(chosen) >= float(n):
			return "select_units の base_unit のユニットがいません。"
		from = int(chosen)
		target.erase("base_unit")
		target["base"] = "self"
	# 同じ人物（段階 S3 §2.4）：origins＝その人材の本人と写し、same_origin＝そのユニットと同じ人物（そのユニット以外）。
	#   技の欄 target には無い（Lua の select_units だけ）。
	var origins: Variant = target.get("origins")
	var same: Variant = target.get("same_origin")
	target.erase("origins")
	target.erase("same_origin")
	if origins != null and (not origins is Array or (origins as Array).any(func(id: Variant) -> bool: return not id is String)):
		return "select_units の origins は人材IDの配列です。"
	if same != null and not _whole_in(same, 0, n - 1):
		return "select_units の same_origin はユニット番号です。"
	var problem := CombatSkill.target_problem(target, {}, effect_defs)
	if not problem.is_empty():
		return "select_units: " + problem
	if not native.has_method(&"select_units"):
		return []
	var spec := _native_target(target, "Lua の select_units")
	if origins != null:
		var numbers := PackedInt32Array()
		for id: String in origins:
			# 戦闘に居ない人材は誰にも当たらない番号にする（C++ は origin が負の人を当てない）。
			numbers.append(int(_origin_numbers.get(id, -2)))
		if numbers.is_empty():
			numbers.append(-2)
		spec["origins"] = numbers
	if same != null:
		spec["same_origin_of"] = int(same)
	return Array(native.select_units(from, spec))


# ギミックの開始条件の select_units{...}（#1792）。誤りは文で返し、Lua の側で error にする。
#   ギミックには技を使う人（自分）がいないので、基準は unit（base_unit）・mark・person だけ。
#   味方・敵は、base = "unit" なら base_unit の人から（技の Lua と同じ）、mark・person なら team（0/1）の陣営から見る。
#   開始条件は何度も評価されるので、戦闘の乱数を引く pick = "random" は誤り（引くと戦闘の結果が変わる）。
#   mark・person のときは、その陣営の兵を1人「見る人」にして C++ の対象選びを使う。見る人は計算には何も残さない。
#   allow_random：戦闘の AI の台本（battle_ai_script.gd）は決まった時にだけ動くので、pick = "random"（戦闘の乱数）を使ってよい。
func _gimmick_select_units(raw: Variant, allow_random := false) -> Variant:
	if not raw is Dictionary:
		return "select_units には表 {...} を渡してください。"
	var target: Dictionary = (raw as Dictionary).duplicate()
	var base: Variant = target.get("base")
	if base in ["self", "target", "impact"]:
		return "開始条件には技を使う人がいないので、select_units の base = \"%s\" は使えません（unit・mark・person を使えます）。" % base
	if not base in ["unit", "mark", "person"]:
		return "開始条件の select_units には base（\"unit\"・\"mark\"・\"person\" のどれか）を書いてください。"
	if target.has("skip_affected"):
		return "開始条件の select_units では skip_affected（技の状態がまだ無い人）は使えません。"
	match target.get("pick"):
		"random":
			if not allow_random:
				return "ここでは乱数を使えません（select_units の pick = \"random\"）。"
		"lua":
			return "select_units では pick = \"lua\" は使えません。"
	var shape: Variant = target.get("shape", "circle")
	if shape in ["circle", "fan"] and not target.has("radius"):
		return "開始条件の select_units で shape = \"%s\" には radius（半径）が要ります。" % shape
	var has_team := target.has("team")
	var view: Variant = target.get("team")
	target.erase("team")
	if base == "unit":
		if has_team:
			return "開始条件の select_units で base = \"unit\" のときは team を書けません（味方・敵は base_unit の人から見ます）。"
		return _script_select_units(-1, target)
	if has_team and not _whole_in(view, 0, 1):
		return "select_units の team は 0 か 1 で指定してください。"
	if shape in ["fan", "line"]:
		return "開始条件の select_units で base = \"%s\" のときは向きが決まらないので、shape = \"%s\" は使えません（base = \"unit\" なら使えます）。" % [base, shape]
	if target.has("include_self"):
		return "開始条件の select_units の include_self は base = \"unit\" のときだけ書けます。"
	var side: Variant = target.get("side", "ally")
	if side in ["ally", "enemy"] and not has_team:
		return "開始条件の select_units で side = \"%s\" のときは、どちらの陣営から見た味方・敵かを team = 0 か 1 で書いてください。" % side
	var view_team := int(view) if has_team else 0
	var viewer := _gimmick_select_viewer(view_team, side == "enemy")
	if viewer < 0:
		return []
	if side == "ally" and team[viewer] != view_team:
		return []   # その陣営の兵が1人もいない
	if side == "enemy" and team[viewer] != view_team:
		target["side"] = "both"   # その陣営の兵が1人もいない：全員から、下でその陣営を除く
	var chosen: Variant = _script_select_units(viewer, target)
	if side == "enemy" and chosen is Array:
		# 見る人の技が味方にも当たる（friendly_fire）ときの巻き込みを除く。ふつうは何も変わらない。
		chosen = (chosen as Array).filter(func(unit: int) -> bool: return team[unit] != view_team)
	return chosen


# ギミックの select_units の「見る人」：陣営 view_team の一番小さい番号のユニット（倒れていてもよい）。
#   敵を選ぶときは、技が味方に当たらない（friendly_fire 0）兵を先に選ぶ。陣営に誰もいなければ一番小さい番号。
func _gimmick_select_viewer(view_team: int, enemy: bool) -> int:
	var first := -1
	var count := mini(n, team.size())
	for unit in count:
		if team[unit] != view_team:
			continue
		if first < 0:
			first = unit
		if not enemy:
			return unit
		var kind: int = utype[unit] if unit < utype.size() else -1
		if kind >= 0 and kind < types.size() and int(types[kind].get("friendly_fire", 0)) == 0:
			return unit
	if first < 0 and count > 0:
		first = 0
	return first


# 技の Lua の人材の写しを用意する（#1721 段階Q4）。写しが無い・壊れているときは、この戦闘の出撃枠の人材だけで作る。
func _setup_person_snapshot(stage: Dictionary, owners: Array) -> void:
	_person_rows = []
	_person_snapshot_by_id = {}
	_person_query_warned = {}
	person_query_warnings = []
	var raw: Variant = stage.get("_person_snapshot")
	var checked: Variant = PersonQuery.check_snapshot(raw) if raw != null else null
	if checked is Array:
		_person_rows = checked
	else:
		if checked is String:
			_person_query_warn("人材の写しが正しくないので、出撃している人材だけで探します（%s）。" % checked)
		var squads: Variant = stage.get("squads", [])
		for i in (squads as Array).size() if squads is Array else 0:
			var squad: Variant = squads[i]
			if not squad is Dictionary:
				continue
			var id := _stage_person(owners, squad, i)
			if id.is_empty() or _person_snapshot_by_id.has(id):
				continue
			var row := _sortie_person_row(id, squad)
			_person_rows.append(row)
			_person_snapshot_by_id[id] = row
		return
	for row: Dictionary in _person_rows:
		_person_snapshot_by_id[String(row.id)] = row


# 写しの無い戦闘の1人分：部隊から分かる欄だけ（勢力・拠点は分からないので ""）。
static func _sortie_person_row(id: String, squad: Dictionary) -> Dictionary:
	var troop := String(squad.get("_base_troop", ""))
	var troops: Variant = squad.get("troops", [])
	if troop.is_empty() and troops is Array and not troops.is_empty() and troops[0] is Dictionary:
		troop = String(troops[0].get("type", ""))
	var name: Variant = squad.get("name", "")
	var level: Variant = squad.get("leader_level", 1)
	return {"id": id, "name": name if name is String else "", "faction": "", "base": "",
		"leader": String(squad.get("leader", "")), "troop": troop,
		"level": int(level) if Growth.is_number(level) else 1, "alive": true}


func _person_query_warn(message: String) -> void:
	if not _person_query_warned.has(message):
		_person_query_warned[message] = true
		person_query_warnings.append(message)
		push_warning(message)


# 出撃枠の人材（出撃した本人と、まだ着いていない援軍）。生死を問わない。
func _in_battle_persons() -> Dictionary:
	var out := {}
	for id: Variant in _battle_person_slots:
		out[String(id)] = true
	for id: Variant in _reserves:
		out[String(id)] = true
	return out


# 写しの行。出撃していて成長のある戦闘なら、レベルを戦闘中の値にしてから返す。
func _person_query_rows() -> Array:
	if growth != null:
		for id: Variant in _battle_person_slots:
			var row: Variant = _person_snapshot_by_id.get(String(id))
			var unit := _person_unit(String(id))
			if row is Dictionary and unit >= 0 and growth.has(unit):
				row["level"] = growth.level_of(unit)
	return _person_rows


# 技の Lua の人材・時間・乱数の読み取り（#1721 段階Q4）。ユニット番号を使わない。
func _person_query_read(what: String, extra: Variant) -> Variant:
	match what:
		"person_filter":
			if not extra is Dictionary:
				return "find_persons には表 {...} を渡してください"
			return PersonQuery.filter(_person_query_rows(), extra, {"in_battle": _in_battle_persons()})
		"person_sort":
			var ids: Variant = PersonQuery.as_list(extra.get("ids")) if extra is Dictionary else null
			if ids == null or not extra.get("key") is String:
				return "find_persons の sort の指定が正しくありません"
			_person_query_rows()
			return PersonQuery.sort_ids(ids, extra["key"], _person_snapshot_by_id)
		"person_get":
			var id: Variant = extra.get("id") if extra is Dictionary else null
			var key: Variant = extra.get("key") if extra is Dictionary else null
			if key != "state" and not PersonQuery.known_field(key):
				return ["err", "person_get に知らない欄 %s があります" % str(key)]
			if not id is String or not _person_snapshot_by_id.has(id):
				return ["ok", null]
			if key == "state":
				return ["ok", battle_person_state(id)]
			_person_query_rows()
			return ["ok", PersonQuery.read(_person_snapshot_by_id[id], key, {"in_battle": _in_battle_persons()})]
		"person_warn":
			_person_query_warn(str(extra))
			return null
		"person_units":
			var units: Array = []
			if extra is String:
				for squad: int in _battle_person_slots.get(extra, []):
					if squad < squad_members.size() and not squad_members[squad].is_empty():
						var unit: int = squad_members[squad][0]
						if unit >= 0 and unit < alive.size() and alive[unit] != 0 and not units.has(unit):
							units.append(unit)
			units.sort()
			return units
		"battle_time_left":
			return remaining_seconds() if time_limit_ticks() > 0 else null
		"rand_index":
			if not native.has_method(&"rng_index") or not Growth.is_number(extra) or int(extra) < 1:
				return null
			return int(native.rng_index(int(extra)))
	return null


# Lua の unit_*（刻みの外だけ）。倒れた人は nil（真偽は false）。
func _unit_read(what: String, unit: int, extra: Variant) -> Variant:
	var living := unit < alive.size() and alive[unit] != 0
	if what == "unit_alive":
		return living
	if not living:
		return null
	match what:
		"unit_hp":
			return hp[unit]
		"unit_max_hp":
			return max_hp[unit]
		"unit_side":
			return team[unit]
		"unit_is_leader":
			var squad: int = squad_of[unit] if unit < squad_of.size() else -1
			return squad >= 0 and squad < squad_leader.size() and squad_leader[squad] == unit
		"unit_is_building":
			var fixed: PackedByteArray = native.get_fixed_units()
			return unit < fixed.size() and fixed[unit] != 0
		"unit_person":
			return _unit_person_id(unit)
		# 写し（段階 S3 §2.4）：元の人材（本人も写しも）と、写しかどうか。
		"unit_origin":
			return unit_origin_id(unit)
		"unit_is_copy":
			return summons.origins.has(unit)
		"unit_type":
			return type_ids[utype[unit]] if utype[unit] >= 0 and utype[unit] < type_ids.size() else ""
		"unit_pos":
			return [pos[unit].x, pos[unit].y]
		# 地点（マス）との距離（#1721 段階Q4）。extra は [x, y]。
		"unit_distance_to":
			var point: Variant = PersonQuery.as_list(extra)
			if point == null or point.size() != 2 or not Growth.is_number(point[0]) or not Growth.is_number(point[1]):
				return null
			return pos[unit].distance_to(Vector2(float(point[0]), float(point[1])))
		"unit_distance":
			var other := int(extra) if Growth.is_number(extra) else -1
			if other < 0 or other >= n or other >= alive.size() or alive[other] == 0:
				return null
			return pos[unit].distance_to(pos[other])
		"unit_has_status":
			var effect := effect_ids.find(String(extra)) if extra is String else -1
			if effect < 0:
				return false
			var list: PackedInt32Array = native.get_unit_effects(unit)
			for row in range(0, list.size(), 3):
				if list[row] == effect:
					return true
			return false
		"unit_stat":
			return _unit_stat(unit, String(extra)) if extra is String else null
		"unit_stat_consti":
			return _unit_stat_consti(unit, String(extra)) if extra is String else null
		"unit_stat_custom":
			var custom: Variant = _unit_stat_def(unit).get("custom")
			var value: Variant = custom.get(extra) if custom is Dictionary and extra is String else null
			return float(value) if Growth.is_number(value) else null
	return null


# Lua の unit_stat（#1582、BATTLE-VT-COMBAT.md §1）：原作と同じ名前の能力を読む（読むだけ）。
#   兵種の値にレベルの加算（attack・defense・move・hp）を足した値。効果・装備の一時的な倍率は入れない。
#   speed は行動の速さ（書いていなければ今の cooldown と同じ間隔になる値）、move は移動の速さ。知らない名前は nil。
func _unit_stat(unit: int, stat: String) -> Variant:
	var def := _unit_stat_def(unit)
	var bonus := _unit_stat_bonus(unit)
	match stat:
		"hp":
			return max_hp[unit]
		"attack":
			return _unit_stat_number(def, "atk", 1.0) + float(bonus.get("atk", 0.0))
		"defense":
			return _unit_stat_number(def, "def", 0.0) + float(bonus.get("def", 0.0))
		"move":
			return _unit_stat_number(def, "speed", 1.0) + float(bonus.get("speed", 0.0))
		"speed":
			if Growth.is_number(def.get(UnitStats.ACTION_SPEED)):
				return maxf(0.0, float(def[UnitStats.ACTION_SPEED]))
			var vt_rules: Variant = rules.get("vt")
			var border: Variant = vt_rules.get("action_border", 4000.0) if vt_rules is Dictionary else 4000.0
			return (float(border) if Growth.is_number(border) else 4000.0) / (maxf(_unit_stat_number(def, "cooldown", 1.0), dt) * 100.0)
		"mp", "magic", "magdef", "dext", "hprec", "mprec", "brave":
			return _unit_stat_number(def, stat, 0.0)
		"summon_max":
			var value: Variant = def.get("summon_max")
			return float(value) if Growth.is_number(value) else null
	return null


# 耐性 consti の1つの属性（ID・表示名のどちらでも）。書いていなければ 5。属性の一覧に無い名前は nil。
func _unit_stat_consti(unit: int, attr: String) -> Variant:
	var index := _vt_attr_index
	if index.is_empty():
		if _unit_stat_attr_index.is_empty():
			_unit_stat_attr_index = UnitStats.attribute_index(UnitStats.load_attributes())
		index = _unit_stat_attr_index
	var table: Variant = _unit_stat_def(unit).get("consti")
	if table is Dictionary:
		for key: Variant in table:
			var same: bool = String(key) == attr or (index.has(String(key)) and index.get(String(key)) == index.get(attr, -1))
			if same and Growth.is_number(table[key]):
				return float(clampi(roundi(float(table[key])), 0, UnitStats.CONSTI_MAX))
	return float(UnitStats.CONSTI_DEFAULT) if index.has(attr) else null


# ユニットの今の型（変身の後はその型）の定義。
func _unit_stat_def(unit: int) -> Dictionary:
	return types[utype[unit]] if unit < utype.size() and utype[unit] >= 0 and utype[unit] < types.size() else {}


# レベルの能力の加算。経験値の記録があればそこから求める（巻き戻し・途中保存でもレベルと合う）。
#   無ければ C++ に渡したときの控え（経験値の無い戦闘で出撃時のレベルだけ効く場合）。
func _unit_stat_bonus(unit: int) -> Dictionary:
	if growth != null and growth.units.has(unit):
		var info: Dictionary = growth.units[unit]
		var bonus := Growth.stat_bonus(info.def, int(info.level), info.personal, growth.rules)
		var extra: Variant = info.get("extra", {})
		for stat: String in Growth.STATS:
			bonus[stat] = float(bonus[stat]) + (float(extra.get(stat, 0.0)) if extra is Dictionary else 0.0)
		return bonus
	return _unit_stat_growth.get(unit, {})


# 定義の数の欄（数でなければ既定の値）。
static func _unit_stat_number(def: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = def.get(key, fallback)
	return float(value) if Growth.is_number(value) else fallback


# 出撃枠の本人（出撃時に部隊の先頭だった隊長）なら人材ID、それ以外は ""。
func _unit_person_id(unit: int) -> String:
	for id: Variant in _battle_person_slots:
		for squad: int in _battle_person_slots[id]:
			if squad < squad_members.size() and not squad_members[squad].is_empty() and squad_members[squad][0] == unit:
				return String(id)
	return ""


func order_move(squad_id: int, p: Vector2) -> void:
	if player_locked_squads.has(squad_id):
		return
	native.order_move(squad_id, p)
	order_log.append([tick, squad_id, "move", p])
	_pull()


# 着いたときに facing の向きを向く移動命令（右クリック長押しドラッグ）。
func order_move_facing(squad_id: int, p: Vector2, facing: Vector2) -> void:
	if player_locked_squads.has(squad_id):
		return
	native.order_move_facing(squad_id, p, facing)
	order_log.append([tick, squad_id, "move", p])
	_pull()


func order_attack(squad_id: int, target: int) -> void:
	if player_locked_squads.has(squad_id):
		return
	# 狙われない（段階 S4 §3）：相手の陣営の隊長が狙われない部隊は、攻撃の指示を受け付けない。
	if target >= 0 and target < squad_leader.size() and squad_id >= 0 and squad_id < squad_leader.size() \
			and unit_untargetable(squad_leader[target], team[squad_leader[squad_id]]):
		return
	native.order_attack(squad_id, target)
	order_log.append([tick, squad_id, "attack", target])
	_pull()


# 狙われない状態（状態の定義の untargetable、段階 S4 §3）が unit にかかっているか。
#   viewer_team を渡すと、その陣営から見て狙えないか（同じ陣営なら偽）。古い戦闘ライブラリでは効かないので偽。
func unit_untargetable(unit: int, viewer_team := -1) -> bool:
	if _untargetable_defs.is_empty() or unit < 0 or unit >= n or unit >= alive.size() or alive[unit] == 0:
		return false
	if viewer_team >= 0 and viewer_team == team[unit]:
		return false
	var list: PackedInt32Array = native.get_unit_effects(unit)
	for row in range(0, list.size(), 3):
		if _untargetable_defs.has(list[row]) and list[row + 1] > 0:
			return true
	return false


func set_auto(t: int, on: bool) -> void:
	auto_teams[t] = on
	native.set_auto_team(t, on)


func alive_count(t: int) -> int:
	return native.alive_count(t)


func checksum() -> String:
	return native.checksum()


# 測定用：グリッド・部隊・ユニット・押し合いにかかった時間の合計（ms）
func profile() -> PackedFloat32Array:
	return native.get_profile()


func type_of(i: int) -> Dictionary:
	return types[utype[i]]


# ---------- マップの切り替え ----------
# 戦闘を続けたまま、地図を m（地図ファイルの中身）に差し替える。mode は keep（同じ位置）か arrive（到着区域）
func switch_map(m: Dictionary, gimmick_list: Array, mode: String, checkpoint_path := "", register_structures := false) -> void:
	register_structures = register_structures and native.has_method("get_fixed_units")
	var nm := BattleMap.new()
	nm.gates_closed = register_structures
	nm.setup(m, map.common_terrain_defs, map.rules, map.common_object_defs, map.terrain_library_root)
	nm.freeze_auto_objects()
	if register_structures and not structures.list.is_empty():
		if not structures.retire_at_switch():
			push_error("切替前の固定建物を退役できません。")
			return
		_pull()
	scenery.setup(nm)
	nm.moves=move_defs
	var positions := Deploy.relocate(nm, self, mode)
	map.cover_changed.disconnect(_on_cover_changed)
	map = nm
	if register_structures:
		object_cells_changed.clear()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	var tfx := PackedInt32Array()
	_select_terrains()
	_fill_cell_properties(walk, cost, tfx)
	native.switch_map(map.width, map.height, map.surface_heights(), walk, cost, tfx, positions)
	# 切替で取り消された台本の移動は「着いた」ではないので、on_arrive を呼ばずに見張りから外す（#2722）。
	ai_scripts.map_switched()
	_enable_defeated_skills(gimmick_list)
	_register_kinds()
	_send_layers()
	_add_zones()
	ObjectShots.send(self)   # 地図の切り替えで C++ 側は消えるので、新しい地図の物の値を送る
	ObjectUnder.send(self)   # 橋の下の面（#49）も同じく送り直す
	if register_structures:
		structures.add_types(map, types, type_ids)
		structures.add_units(map, true)
		send_gates(true)
	# 新しい地図のマップギミックは、切り替えた刻みから数える
	gimmicks = GimmickRunner.new()
	gimmicks.setup(self, gimmick_list, tick)
	map.cover_changed.connect(_on_cover_changed)
	map_switches += 1
	rewind_cut("地図の切り替え")
	_pull()
	if register_structures:
		structures.link_units()
		ObjectShots.send_owners(self)   # 止められた弾が当たる耐久物（#3117 の続き）
	# 新しい地図で名前を引き直し、占領の進みを 0 に戻す（警告は出さない。§2.4）。
	_bind_objectives()
	if _checkpoint_ready():
		var entry := [checkpoint_path, tick, _checkpoint_terrain_hash()]
		if register_structures:
			entry.append(true)
		_checkpoint_route.append(entry)
		_remember_checkpoint_map()

# ---------- 戦闘の巻き戻し（#1447、docs/codex/tasks/BATTLE-REWIND.md） ----------
# 巻き戻しの技（命中時・かけたときの Lua に rewind_save( がある）を持つ戦闘だけ、保存の係を作る。
func _setup_rewind() -> void:
	_rewind = null
	_rewound_ticks = 0
	_rewind_loaded_used = 0
	rewind_capture_calls = 0
	if _uses_rewind_lua():
		_start_rewind()


# 保存の係を作る（試験からも呼ぶ）。保存はまだ何も持たない。
func _start_rewind() -> void:
	_rewind = BattleRewind.new()
	_rewind.setup(rules)
	_rewind_units = native.unit_count()
	_rewind_squads = native.squad_count()


# 読み込んだ技の Lua（命中時・かけたとき・印の Lua など）の本文に rewind_save( があるか。
#   戻る直前の Lua の中の rewind_save は必ず false なので数えない（#1468 段階C §1.1）。
func _uses_rewind_lua() -> bool:
	for row: Array in _skill_hit_sources:
		if row.size() > 2 and row[2] == "rewind":
			continue
		if String(row[1]).contains("rewind_save("):
			return true
	return false


# caster（使い手）が今、holder（持ち主。省略・負なら使い手）を持ち主にして巻き戻しの保存をできるか。
#   保存の係がある・勝敗が決まっていない・使い手がこの戦闘でまだ戻っていない・持ち主が生きている。
#   持ち主を書いたとき（#1468 段階C）は、持ち主が建物でなく、使い手と同じ陣営であること（使い手の生死は見ない）。
func rewind_can_save(caster: int, holder := -1) -> bool:
	if _rewind == null or winner != -1 or caster < 0 or caster >= n or not _rewind.can_save(caster):
		return false
	var named := holder >= 0
	if not named:
		holder = caster
	if holder >= n or holder >= alive.size() or alive[holder] == 0:
		return false
	if named and holder != caster:
		if caster >= team.size() or holder >= team.size() or team[holder] != team[caster]:
			return false
		var fixed: PackedByteArray = native.get_fixed_units() if native.has_method("get_fixed_units") else PackedByteArray()
		if holder < fixed.size() and fixed[holder] != 0:
			return false
	return true


# unit が巻き戻しの保存を持っているか（この刻みの最後に写す予定も含む）。
func rewind_saved(unit: int) -> bool:
	return _rewind != null and _rewind.has_save(unit)


# 保存の要求を受け付ける（すぐには写さない。この刻みの最後に写す）。受け付けたら true。
#   caster は使い手、holder は持ち主（省略で使い手）、skill_type はその Lua の技の型番号（戻る直前の Lua を引く。無ければ -1）。
func request_rewind_save(caster: int, holder := -1, skill_type := -1) -> bool:
	if not rewind_can_save(caster, holder):
		return false
	_rewind.request(caster, holder, skill_type)
	return true


# 使い手の保存の持ち主（この刻みの最後に写す予定を含む）。無ければ -1。
func rewind_holder(caster: int) -> int:
	return _rewind.holder_of(caster) if _rewind != null else -1


# 区切り：戻すと GDScript 側とずれる出来事が起きた。保存の係が無い戦闘では何もしない。
func rewind_cut(reason: String) -> void:
	if _rewind != null:
		_rewind.cut(reason)


# 刻みの最後に毎回1回：ユニット・部隊が増えたかの区切り → 倒れた持ち主の巻き戻し（戻る直前の Lua → 復元 → 消えない要求）
#   → 保存（技の要求・区切りの取り直し）。#1468 §2.1 の 2。
func _rewind_end_of_step() -> void:
	if winner != -1:
		# 勝敗が決まった刻みでは戻らず、新しく保存もしない。
		_rewind.pending.clear()
		_rewind.end_step()
		return
	if native.unit_count() > _rewind_units or native.squad_count() > _rewind_squads:
		rewind_cut("ユニット・部隊が増えた")
	_rewind_units = native.unit_count()
	_rewind_squads = native.squad_count()
	# 持ち主が倒れた（体力 0）使い手を集める。持ち主が撤退した（体力が残ったまま戦場を出た）保存は戻さずに捨てる。
	#   使い手が倒れても保存は残る（持ち主が倒れたら戻り、使い手も生き返る）。
	var fallen: Array = []
	for caster: int in _rewind.saves.keys():
		var holder := int(_rewind.saves[caster].get("holder", caster))
		if holder < alive.size() and alive[holder] != 0:
			continue
		if holder < hp.size() and hp[holder] > 0.0:
			_rewind.drop(caster)
		else:
			fallen.append(caster)
	if not fallen.is_empty():
		var chosen := BattleRewind.oldest(_rewind.saves, fallen)
		# 戻る直前の Lua は戻る前の戦場で動かし、巻き戻しでも消えない要求（封印・印）だけを取っておく。
		#   復元が失敗する場合も Lua は先に動く（失敗は復元してみるまで分からないため。そのときは要求を捨てる）。
		var kept := _run_rewind_lua(chosen)
		var rewound := _rewind_restore(chosen) > 0
		# 戻れたときだけ、取っておいた要求を §2.2 の 5・6 の順（封印 → 印）に適用する（戻った後の生死で印を捨てるかを決める）。
		#   封印の表は _rewind_restore の中で C++ へ入れ直し済み。ここで変えた分もその場で C++ に入る。
		if rewound and not kept.is_empty():
			_apply_seal_requests(kept.get("seals", []))
			_apply_timer_requests(kept.get("timers", []), chosen, int(kept.type))
			_apply_watch_requests(kept.get("watches", []), chosen, int(kept.type))
		# 持ち主が倒れたのに戻らなかった保存（撤退・戻れなかった・ほかの人で戻った後も倒れたまま）は捨てる。
		for caster: int in fallen:
			if not _rewind.saves.has(caster):
				continue
			var holder := int(_rewind.saves[caster].get("holder", caster))
			if holder >= alive.size() or alive[holder] == 0:
				_rewind.drop(caster)
		if rewound:
			_rewind.end_step()
			return
	if not _rewind.pending.is_empty():
		_rewind_capture()
	_rewind.end_step()


# 待っている使い手（持ち主が生きている人だけ。使い手の生死は見ない）のために、C++ の状態・経験値・城攻めの計画・
#   耐久物の状態の名前を写す。写せない刻み（発動の予約が残る）は要求を残して次の刻みで試す。
func _rewind_capture() -> void:
	var casters: Array = []
	for caster: int in _rewind.pending.keys():
		var holder := int(_rewind.pending[caster].get("holder", caster))
		if holder < alive.size() and alive[holder] != 0 and _rewind.can_save(caster):
			casters.append(caster)
		else:
			_rewind.pending.erase(caster)
	if casters.is_empty():
		_rewind.pending.clear()
		return
	casters.sort()
	rewind_capture_calls += 1
	var core: PackedByteArray = native.capture_checkpoint()
	if core.is_empty():
		return
	_rewind.store(casters, {"native_tick": native_tick, "story_tick": tick, "core": core,
		"growth": growth.checkpoint_state() if growth != null else {},
		"siege_plans": siege.plans.duplicate(true), "structures": structures.rewind_states(),
		"units": native.unit_count(), "squads": native.squad_count(), "bytes": core.size(),
		"objective_progress": _objective_progress.duplicate(), "unit_passives": unit_skills.carried.duplicate(true)})


# 持ち主が倒れた使い手 caster の保存の時へ戻す（刻みの最後に1回だけ）。戻した秒数（切り捨て、最低1）を返す。0 は戻れなかった。
func _rewind_restore(caster: int) -> int:
	if _rewind == null or winner != -1 or not _rewind.saves.has(caster):
		return 0
	var snapshot: Dictionary = _rewind.saves[caster]
	if int(snapshot.units) != native.unit_count() or int(snapshot.squads) != native.squad_count():
		push_warning("巻き戻しの保存と今の部隊の数が合わないため戻しません（区切りの漏れ）。")
		rewind_cut("保存と部隊の数が合わない")
		return 0
	var before_left := time_limit_ticks() - native_tick
	if not native.restore_checkpoint(snapshot.core):
		push_warning("巻き戻しの保存を読み戻せませんでした。戦闘はそのまま続けます。")
		return 0
	# 封印は巻き戻しで戻らない（#1468 §2.3）。C++ の封印は復元で消えるので、表を全部入れ直す。
	_push_skill_seals()
	summons.reapply(self)
	# 戦闘中だけ付けた常に効く技（段階 S5b）は戻る。状態は C++ の保存で戻る。
	unit_skills.carried = (snapshot.get("unit_passives", {}) as Dictionary).duplicate(true)
	# 合図の見張りと使った回数は巻き戻しで戻らない。持ち越した出来事は戻る前の時間のものなので捨てる（#1539 §3.3）。
	_hooks.clear_carry()
	_hook_damage.clear()
	_hook_levelups.clear()
	var back := native_tick - int(snapshot.native_tick)
	if growth != null and not growth.restore_checkpoint((snapshot.growth as Dictionary).duplicate(true)):
		push_warning("巻き戻しの経験値の保存が部隊と合いません。")
	siege.plans = (snapshot.siege_plans as Dictionary).duplicate(true)
	var changed_structures := structures.apply_rewind_states(snapshot.structures)
	# 占領の進みも位置と一緒に戻す（BATTLE-OBJECTIVES-2 §2.6）。
	var saved_progress: PackedInt32Array = snapshot.get("objective_progress", PackedInt32Array())
	if saved_progress.size() == _objective_progress.size():
		_objective_progress = saved_progress.duplicate()
	for t in 2:
		native.set_auto_team(t, auto_teams[t])
	_rewound_ticks += back
	# 残り時間が戻す前と同じか少し短くなるよう、秒単位で締め切りを補う（プレイヤーに不利な側へ切り捨て）。
	if time_limit_ticks() > 0 and native.has_method("change_deadline"):
		var after_left := time_limit_ticks() - int(snapshot.native_tick)
		var shift := clampi(floori(float(before_left - after_left) / rate()), -3600, 3600)
		if shift != 0:
			native.change_deadline(shift)
	squad_members.clear()
	var forms_before := utype.duplicate()
	_sync_unit_info(0, native.unit_count())
	_sync_squad_members(0, native.squad_count())
	_pull()
	_hook_rebaseline()
	# 戦闘中だけの技の付け替え・変身は型ごと戻る（段階 S5 §9.2）。姿が替わった人を表示に知らせる。
	for unit in mini(forms_before.size(), utype.size()):
		if forms_before[unit] != utype[unit]:
			unit_form_changed.emit(unit)
	events.clear()
	order_log.clear()
	siege.log.clear()
	# 1秒未満しか戻らなかったとき（保存の直後に倒れたなど）も、戻ったことが分かるよう 1 とする。
	var whole_seconds := maxi(1, floori(float(back) / rate()))
	view_events.append({"type": "rewind", "seconds": whole_seconds, "source": caster,
		"holder": int(snapshot.get("holder", caster))})
	for k in changed_structures:
		view_events.append({"type": "object_state", "index": k, "state": String(structures.list[k].state), "map": map})
	_rewind.consume(caster, int(snapshot.native_tick))
	return whole_seconds


# 戻る直前の Lua（技の rewind_lua、#1468 段階C §1.2）。持ち主が倒れた刻みの終わり（戻る前）の戦場で1回動かす。
#   hit_attacker は使い手、hit_target は倒れた持ち主。印の下限は戻り先の C++ の刻み。
#   返すのは巻き戻しでも消えない要求だけ {"seals": [...], "timers": [...], "type": 技の型番号}（無ければ空）。
#   ほかの要求（状態・体力・経験値・apply_status）は捨て、本文ごとに1回警告。誤りで止まったら全部捨てる（巻き戻しは行う）。
#   呼ぶのは復元の前なので、この後の復元が失敗する場合も Lua は動く（そのときは返した要求を呼び手が捨てる）。
func _run_rewind_lua(caster: int) -> Dictionary:
	if _skill_hit_runner == null or not _rewind.saves.has(caster):
		return {}
	var saved: Dictionary = _rewind.saves[caster]
	var type_number := int(saved.get("skill_type", -1))
	if type_number < 0 or type_number >= type_ids.size():
		return {}
	var program: String = _skill_hit_programs.get(Vector2i(type_number, REWIND_LUA_CHANNEL), "")
	if program.is_empty():
		return {}
	var holder := int(saved.get("holder", caster))
	var to_tick := int(saved.native_tick)
	var result := _skill_hit_runner.evaluate(program, 0.0, tick, _skill_hit_effects, caster, holder, _hit_lua_read,
		_lua_context("rewind", {"floor": to_tick, "rewind_holder": holder, "rewind_caster": caster,
			"rewind_fallen_tick": native_tick, "rewind_to_tick": to_tick}, type_number))
	if not String(result.problem).is_empty():
		if not _skill_hit_problems.has("rewind:" + program):
			_skill_hit_problems["rewind:" + program] = true
			push_warning("戻る直前のLua（%s）: %s" % [type_ids[type_number], result.problem])
		return {}
	var dropped: bool = result.has("status") or result.has("exp") or result.has("hp") or result.has("fires") or result.has("summon_limits") \
		or result.has("skill_changes") or result.has("objects") \
		or not String(result.get("effect", "")).is_empty() or not String(result.get("remove", "")).is_empty()
	if dropped and not _skill_hit_problems.has("rewind-drop:" + program):
		_skill_hit_problems["rewind-drop:" + program] = true
		push_warning("戻る直前のLua（%s）: unit_damage などの要求は巻き戻しで消えるため使われません。timer_set で戻った後に行ってください。"
			% type_ids[type_number])
	return {"seals": result.get("seals", []), "timers": result.get("timers", []), "watches": result.get("watches", []),
		"type": type_number}


func record_battle_signal(id: String) -> void:
	_battle_signals[id] = true


func battle_signals() -> Array:
	return _battle_signals.keys()


# ギミック開始時に、出撃時に固定した記録を返す。
func battle_chapter_value(id: String) -> Variant:
	return _battle_chapter_values.get(id)


# この戦闘の保存が、出撃時の章の記録を照合に使うか返す。
func has_battle_chapter_values() -> bool:
	return not _battle_chapter_values.is_empty()


# ---------- 完了した刻みの保存と復元 ----------
# この入口は内部試験用。通常の出撃に地図全体の照合処理を追加しない。
func prepare_checkpoint() -> bool:
	checkpoint_problem = ""
	_checkpoint_origin.clear()
	_checkpoint_initial.clear()
	_checkpoint_start.clear()
	if tick != 0 or map_switches != 0 or not _checkpoint_supported() or not native.has_method("capture_checkpoint"):
		return _checkpoint_error("同じ戦場の開始時に保存の準備をしてください。")
	var initial: PackedByteArray = native.capture_checkpoint()
	if initial.is_empty():
		return _checkpoint_error("戦闘の初期状態を保存できません。")
	_checkpoint_type_count = types.size()
	_late_base = _late_types.size()
	_late_base_keys = _late_keys.duplicate()
	_remember_checkpoint_map()
	# 初回の保存まで地図の文字列化と照合を保留する。止めていた初期状態だけを使う。
	_checkpoint_initial = [
		initial, map.editor_snapshot(), type_ids.duplicate(), effect_ids.duplicate(), tag_ids.duplicate(),
		move_ids.duplicate(), stage_squad_ids.duplicate(), siege.cfg.duplicate(true), siege.roles.duplicate(true),
		map.rules.duplicate(true), map.terrain_defs.duplicate(true), map.common_terrain_defs.duplicate(true),
		move_defs.duplicate(true),
		_checkpoint_object_definitions(),
		stage_events.events.duplicate(true), stage_events.maps.duplicate(true), stage_events.gimmick_files.duplicate(true),
		_checkpoint_programs.duplicate(),
	]
	if _checkpoint_has_battle_result():
		_checkpoint_initial.append({"battle_result_attack_team": _attack_team,
			"battle_result_people": _battle_person_slots.duplicate(true)})
	if structures.fortification_percent != 100:
		_checkpoint_initial.append({"defender_fortification_percent": structures.fortification_percent})
	if not _reserves.is_empty():
		_checkpoint_initial.append(_reserves.duplicate(true))
	# スクリプトがある作品だけ初期照合に加え、別の本文のまま再開できないようにする。
	if not _skill_hit_sources.is_empty():
		_checkpoint_initial.append(_skill_hit_sources.duplicate(true))
	if not _period_lua_sources.is_empty():
		_checkpoint_initial.append({"effect_period_lua": _period_lua_sources.duplicate(true),
			"supported": not _period_lua_mask.is_empty(), "invalid": _period_lua_issues.keys()})
	if not _cast_lua_sources.is_empty():
		_checkpoint_initial.append({"skill_cast_lua": _cast_lua_sources.duplicate(true),
			"supported": not _cast_lua_mask.is_empty(), "invalid": _cast_lua_compile_issues.duplicate()})
	if not stage_events.maps.is_empty():
		# 宣言済みの地図切替がある戦闘だけ、別の計算候補を作るため初期記録を保持する。
		_checkpoint_start = {"native": initial, "programs": _checkpoint_programs.duplicate(),
			"types": types.duplicate(), "type_ids": type_ids.duplicate(),
			"structure_types": structures._type_of.duplicate(), "structures": structures.checkpoint_state(),
			"kinds": _kind_index.duplicate(), "effects": effect_names.duplicate(),
			"terrain_hash": _checkpoint_terrain_hash(), "destinations": _checkpoint_destination_hash(),
			"gates_closed": map.gates_closed, "classic_calls": _classic_calls.duplicate()}
	if not _battle_chapter_values.is_empty():
		_checkpoint_initial.append({"chapter_values": _battle_chapter_values.duplicate()})
	return true


# 切り替え先にだけ勝敗を決める台本が置かれている作品も対象にする。
func _checkpoint_has_battle_result() -> bool:
	if GimmickRunner.has_battle_result(_checkpoint_programs):
		return true
	for programs: Array in stage_events.gimmick_files.values():
		if GimmickRunner.has_battle_result(programs):
			return true
	return false


func _checkpoint_ready() -> bool:
	return not _checkpoint_initial.is_empty() or not _checkpoint_origin.is_empty()


# 照合値の材料と古い保存との比較順は同じまま、重い変換を最初の読み書きに移す。
func _resolve_checkpoint_origin() -> void:
	if _checkpoint_initial.is_empty():
		return
	var start_map := map.encode_saved_grid(_checkpoint_initial[1])
	_checkpoint_initial[1] = start_map
	_checkpoint_origin = _checkpoint_hash(var_to_bytes(_checkpoint_initial))
	_checkpoint_initial.clear()
	if not _checkpoint_start.is_empty():
		_checkpoint_start.map = start_map


func _remember_checkpoint_map() -> void:
	_checkpoint_programs.clear()
	for row: Dictionary in gimmicks.gimmicks:
		_checkpoint_programs.append(row.data.duplicate(true))
	for row: Dictionary in gimmicks._pending:
		_checkpoint_programs.append(row.data.duplicate(true))
	_checkpoint_object_ids.clear()
	for ob: Dictionary in map.objects:
		_checkpoint_object_ids.append(String(ob.get("_initial_id", ob.id)))


func _checkpoint_terrain_hash() -> PackedByteArray:
	return _checkpoint_hash(var_to_bytes([map.terrain_defs, map.terrain_aliases]))


# この先に切り替わる世界を含め、地図の外にある地形定義も照合に含める。
func _checkpoint_destination_hash() -> PackedByteArray:
	var catalog := {}
	for path: String in stage_events.maps:
		var document: Dictionary = stage_events.maps[path]
		if document.has(TerrainAssets.FIELD):
			catalog[["terrain", path]] = document[TerrainAssets.FIELD]
			continue
		var world := String(document.get("world", ""))
		if not catalog.has(world):
			var aliases := {}
			var definitions := CheckpointTerrainWorld.resolve(map.common_terrain_defs, world, map.terrain_library_root, aliases)
			catalog[world] = [definitions, aliases]
	return _checkpoint_hash(var_to_bytes(catalog))


func _checkpoint_object_definitions() -> Dictionary:
	var definitions := {}
	for id in map.object_defs:
		var def: Dictionary = map.object_defs[id].duplicate()
		# 画像リソースは除き、後から差し替える物も含めて足場などの定義を照合する。
		def.erase("_img")
		def.erase("_link_img")
		definitions[id] = def.duplicate(true)
	return definitions


func capture_checkpoint() -> PackedByteArray:
	checkpoint_problem = ""
	if not _checkpoint_ready() or not _checkpoint_supported():
		_checkpoint_error("この戦場では保存できません。")
		return PackedByteArray()
	if map_switches != _checkpoint_route.size() or (map_switches > 0 and _checkpoint_start.is_empty()):
		_checkpoint_error("戦闘の台本で宣言されていない地図切替は保存できません。")
		return PackedByteArray()
	if map_switches > 0 and _checkpoint_route[-1].size() == 3 and not structures.list.is_empty():
		_checkpoint_error("耐久建物を持ち越す旧方式の地図切替は保存できません。")
		return PackedByteArray()
	for row: Array in _checkpoint_route:
		if not stage_events.maps.has(row[0]):
			_checkpoint_error("戦闘の台本で宣言されていない地図切替は保存できません。")
			return PackedByteArray()
	var core: PackedByteArray = native.capture_checkpoint()
	if core.is_empty():
		_checkpoint_error("戦闘の状態が保存できる大きさを超えています。")
		return PackedByteArray()
	_resolve_checkpoint_origin()
	var objects: Array = []
	for ob: Dictionary in map.objects:
		objects.append([String(ob.id), String(ob.get("_initial_id", "")), String(ob.get("state", ""))])
	var started: Array = []
	for row: Dictionary in gimmicks.gimmicks:
		started.append([_checkpoint_programs.find(row.data), int(row.start)])
	var pending: Array = []
	for row: Dictionary in gimmicks._pending:
		pending.append([_checkpoint_programs.find(row.data), int(row.delay)])
	var payload := {
		"version": CHECKPOINT_BASE_VERSION, "origin": _checkpoint_origin, "native": core,
		"route": _checkpoint_route, "effect_names": effect_names,
		"destinations": _checkpoint_start.get("destinations", PackedByteArray()),
		"auto": auto_teams, "height": map.heights, "terrain": map.terrain, "cover": map.cover,
		"objects": objects, "started": started, "pending": pending, "slides": gimmicks._slides,
		"floods": gimmicks.checkpoint_flood_state(),
		"object_changes": gimmicks._object_changes, "fired": stage_events._fired,
		"scheduled": stage_events._scheduled, "siege_plans": siege.plans,
		"structures": structures.checkpoint_state(), "scenery": scenery.checkpoint_state(),
	}
	if not _reserves.is_empty():
		payload.reserve_arrivals = _arrived_reserves.duplicate()
	if not scripted_squad_holds.is_empty():
		payload.scripted_squad_holds = scripted_squad_holds.keys()
	if not player_locked_squads.is_empty():
		payload.player_locked_squads = player_locked_squads.keys()
	if not _lasting_awakenings.is_empty():
		payload.awakenings = _lasting_awakenings
	if not _battle_signals.is_empty():
		payload.battle_signals = battle_signals()
	# 削れきった瓦礫（#3117 の続き）の置いた物の番号：あるときだけ。版は上げない（#1482 の保存の方針）。
	var cleared_rubble: Array = []
	for i in map.objects.size():
		if bool(map.objects[i].get("rubble_cleared", false)): cleared_rubble.append(i)
	if not cleared_rubble.is_empty():
		payload.rubble_cleared = cleared_rubble
	# イベント・Lua で変えた置いた物の印（#3120）：あるときだけ。版は上げない（#1482 の保存の方針）。
	var object_flags := structures.lua_flag_rows()
	if not object_flags.is_empty():
		payload.object_flags = object_flags
	if growth != null:
		payload.growth = growth.checkpoint_state()
	# 途中で足した型（BATTLE-SUMMON-SKILLS §9.1）：あるときだけ。開発中は版を上げない（#1482 の保存の方針）。
	if not _late_types.is_empty():
		payload.late_types = _late_types.duplicate(true)
	# 巻き戻しを使った戦闘だけ版6にして、物語の時計と C++ の刻みの差を残す（#1427）。
	if _rewound_ticks != 0:
		payload.version = 6
		payload.rewound_ticks = _rewound_ticks
		payload.rewind_used = mini(99, _rewind.rewinds if _rewind != null else _rewind_loaded_used)
	# 占領の進みがあるときだけ版7にして残す（BATTLE-OBJECTIVES-2 §2.6）。
	if _objective_progress.count(0) != _objective_progress.size():
		payload.version = 7
		payload.objective_progress = _objective_progress.duplicate()
	# 時限の印があるときだけ版8にして残す（#1468 §3。版8は版6・7の欄も持てる）。
	if not _timers.is_empty():
		payload.version = 8
		payload.timers = _timers.checkpoint_rows()
		payload.timer_seq = _timers.seq
	# 技の封印があるときも版8にして残す（#1468 §3。消えると再開した後に封印が外れるため）。
	if not _skill_seals.is_empty():
		payload.version = 8
		payload.skill_seals = _sorted_skill_seals()
	# 召喚の係の召喚物（段階 S2 §9.1）：あるときだけ。版は上げない（#1482 の開発中の保存方針）。
	if not summons.rows.is_empty():
		payload.summons = summons.checkpoint_rows()
	# 原作式の技で呼ばれたユニットのレベル（#2526）：あるときだけ。最初からいる部隊のレベルは組み直しで戻る。
	var summoned_levels := _summoned_unit_levels()
	if not summoned_levels.is_empty():
		payload.summon_levels = summoned_levels
	# ⑨ の数え・Lua の上限の足し引き（段階 S2b §9.1）：あるときだけ。
	if not summons.counts.is_empty():
		payload.summon_counts = summons.checkpoint_counts()
	if not summons.limit_adds.is_empty():
		payload.summon_limit_adds = summons.limit_adds.duplicate(true)
	# ⑨ forever のこの戦闘で増えた分（段階 S6b）。戦闘の前までの分はステージから読み直す。
	if not summons.forever_added.is_empty():
		payload.summon_forever = summons.checkpoint_forever()
	# 天気（#1558）：晴れのまま一度も変えていない戦闘では書かない。版は上げない（#1482 の開発中の保存方針）。
	if not _weather_plain_clear():
		payload.weather = weather.to_dict()
	# 戦闘の AI の台本（#2438）：台本があるときだけ。版は上げない（#1482 の開発中の保存方針）。
	var ai_state := ai_scripts.checkpoint_state()
	if not ai_state.is_empty():
		payload.ai_scripts = ai_state
	# 写しの元の人材（段階 S3 §9.1）。C++ の origin は保存に入らないので、読み込みで入れ直す。
	if not summons.origins.is_empty():
		payload.origins = summons.checkpoint_origins()
	# Lua の permanent の変身（段階 S5 §9.1）：あるときだけ。人材の順に並べる。
	if not unit_skills.lasting.is_empty():
		payload.lua_lasting_forms = unit_skills.checkpoint_lasting()
	# ずっと残る技の変更（段階 S6 §9.1）：あるときだけ。版は上げない。
	if not unit_skills.permanent.is_empty():
		payload.permanent_skills = unit_skills.checkpoint_permanent()
	# 戦闘中だけ付けた常に効く技（段階 S5b §9.1）：あるときだけ。版は上げない。
	if not unit_skills.carried.is_empty():
		payload.unit_passives = unit_skills.checkpoint_carried()
	# 合図の見張り・使った回数・持ち越しがあるときだけ版9にして残す（#1539 §6。版9は版6〜8の欄も持てる）。
	if not _hooks.is_idle():
		payload.version = 9
		payload.hooks = _hooks.checkpoint_rows()
		payload.hook_seq = _hooks.seq
		payload.hook_used = _hooks.checkpoint_used()
		payload.hook_queue = _hooks.checkpoint_queue()
	# 戦闘のイベントを待っているときだけ版9にして残す（#1603 §6。待っている要求と次の通し番号）。
	if not _battle_events.is_empty():
		payload.version = 9
		var event_rows: Array = []
		for request: Dictionary in _battle_events:
			event_rows.append(request.duplicate())
		payload.battle_events = event_rows
		payload.battle_event_seq = _battle_event_seq
	var bytes := var_to_bytes(payload)
	if bytes.size() > CHECKPOINT_LIMIT - 32:
		_checkpoint_error("戦闘の状態が保存できる大きさを超えています。")
		return PackedByteArray()
	bytes.append_array(_checkpoint_hash(bytes))
	return bytes


func restore_checkpoint(bytes: PackedByteArray) -> bool:
	checkpoint_problem = ""
	if not _checkpoint_ready() or not _checkpoint_supported():
		return _checkpoint_error("保存に対応する戦場の開始状態を用意してください。")
	if bytes.size() <= 32 or bytes.size() > CHECKPOINT_LIMIT:
		return _checkpoint_error("保存した戦闘データの大きさが正しくありません。")
	var payload := bytes.slice(0, bytes.size() - 32)
	if _checkpoint_hash(payload) != bytes.slice(bytes.size() - 32):
		return _checkpoint_error("保存した戦闘データが壊れています。")
	var state: Variant = bytes_to_var(payload)
	if not state is Dictionary or not state.get("version") is int or state.version < 1 or state.version > CHECKPOINT_VERSION:
		return _checkpoint_error("この版の戦闘データを読めません。")
	if _checkpoint_rewound(state) < 0:
		return _checkpoint_error("この版の戦闘データを読めません。")
	var progress: Variant = _checkpoint_objective_progress(state)
	if progress == null:
		return _checkpoint_error("保存された勝ち条件の進みが今の勝ち条件と合いません。")
	_resolve_checkpoint_origin()
	if state.get("origin") != _checkpoint_origin:
		return _checkpoint_error("保存時と別の戦場か戦闘設定です。")
	if state.version >= 4 and state.get("destinations") != _checkpoint_start.get("destinations", PackedByteArray()):
		return _checkpoint_error("切替先の地形定義が保存時と異なります。")
	var route: Variant = state.get("route") if state.version >= 4 else []
	if not route is Array or (state.version >= 4 and
			(not _validate_checkpoint_route(state, route) or not _validate_checkpoint_effect_names(state.get("effect_names")))):
		return _checkpoint_error("保存された地図切替または効果の記録を読めません。")
	if not native.has_method("get_fixed_units") and route.any(func(row: Array) -> bool: return row.size() == 4):
		return _checkpoint_error("この環境は新しい耐久建物の地図切替の読み込みに対応していません。")
	if growth != null and state.has("growth") and not BattleGrowth.checkpoint_valid(state.growth):
		return _checkpoint_error("保存された経験値の記録を読めません。")
	var late: Variant = _checkpoint_late_types(state)
	if late == null:
		return _checkpoint_error("保存された途中で足した兵種の記録を読めません。")
	if route != _checkpoint_route:
		var candidate = _checkpoint_candidate(route, late)
		if candidate == null:
			return _checkpoint_error("保存された戦場の地図切替を作り直せません。")
		if not candidate._restore_checkpoint_state(state):
			return _checkpoint_error(candidate.checkpoint_problem)
		if not route.is_empty() and route[-1][1] >= candidate.tick:
			return _checkpoint_error("保存された地図切替の時刻を読めません。")
		_install_checkpoint_candidate(candidate)
		_restore_growth(state)
		_rewind_after_load()
		_restore_objective_progress(progress)
		ai_scripts.restore(state.get("ai_scripts"))
		# 待っている戦闘のイベントを、この画面側の sim から知らせ直す（候補の sim の知らせは画面に届かない）。
		if not auto_finish_battle_events:
			_announce_battle_events()
		return true
	# C++ の状態を入れる前に、足した型を同じ順・同じ番号で足し直す（C++ と係の検査が型の番号の範囲を見るため）。
	if not _restore_late_types(late):
		return _checkpoint_error("保存した戦闘で途中で足した兵種が、今の戦闘と合いません。")
	if not _restore_checkpoint_state(state):
		return false
	_restore_growth(state)
	_rewind_after_load()
	_restore_objective_progress(progress)
	# 戦闘の AI の台本（#2438）：欄が無ければ初期値（BATTLE-AI-SCRIPT.md の「途中保存」）。
	ai_scripts.restore(state.get("ai_scripts"))
	return true


# 版7の占領の進みを読む。版6以前は全部 0。長さが今の条件の数と違う・型違い・負の値は null（読み込みを拒否）。
func _checkpoint_objective_progress(state: Dictionary) -> Variant:
	var zeros := PackedInt32Array()
	zeros.resize(objectives.size())
	if int(state.version) < 7:
		return zeros
	# 版8は印・封印のための版で、占領の進みが無ければ欄を持たない（#1468）。
	if int(state.version) >= 8 and not state.has("objective_progress"):
		return zeros
	var saved: Variant = state.get("objective_progress")
	if not saved is PackedInt32Array or saved.size() != objectives.size():
		return null
	for value: int in saved:
		if value < 0:
			return null
	return saved


# 途中保存の読み込みの後：地図が入れ替わっていることがあるので名前を結び直し、保存した進みを入れる。
func _restore_objective_progress(progress: PackedInt32Array) -> void:
	_bind_objectives()
	_objective_progress = progress.duplicate()


# 版6の巻き戻しの欄を読む。版5以前は 0。版6で欄が無い・0 以下・型違い、使用回数が負・型違いは -1（読み込みを拒否）。
static func _checkpoint_rewound(state: Dictionary) -> int:
	if int(state.version) < 6:
		return 0
	# 版7は占領の進みのための版で、巻き戻していなければ rewound_ticks を持たない。
	if int(state.version) >= 7 and not state.has("rewound_ticks"):
		return 0
	var rewound: Variant = state.get("rewound_ticks")
	var used: Variant = state.get("rewind_used", 0)
	if not rewound is int or rewound <= 0 or rewound > 2000000000 or not used is int or used < 0 or used > 99:
		return -1
	return rewound


# 途中保存を読んだ後：巻き戻しの保存はファイルに無いので全部消す（取り直さない。もう一度技で保存するまで戻れない）。
#   戻った回数だけ版6の rewind_used から戻す（だれが戻ったかはファイルに無いので、1人1回の印は読み込みで消える）。
func _rewind_after_load() -> void:
	if _rewind != null:
		_rewind.rewinds = _rewind_loaded_used
		_rewind.used.clear()
		_rewind.clear("途中保存の読み込み")
		_rewind_units = native.unit_count()
		_rewind_squads = native.squad_count()


# 経験値の記録を保存の値へ戻す。欄の無い古い途中保存は出撃時の値から始める。
#   遅れて出た部隊は、保存時に着いていた分だけ登録し直してから値を入れる。
func _restore_growth(state: Dictionary) -> void:
	if growth == null:
		return
	for person: String in _reserves:
		growth.forget_person(person)
	for person: String in _arrived_reserves:
		var squad: int = _arrived_reserves[person]
		if squad >= 0:
			_register_growth(squad, _reserve_growth.get(person, {}))
	if not growth.restore_checkpoint(state.get("growth", {})):
		push_warning("保存された経験値の記録が部隊と合わないため、出撃時の値から始めます。")
		growth.restore_checkpoint({})


func _restore_checkpoint_state(state: Dictionary) -> bool:
	if not _validate_checkpoint(state):
		return _checkpoint_error("戦闘の地図または予約に不正な参照があります。")
	var arrivals: Variant = state.get("reserve_arrivals", {})
	if not arrivals is Dictionary or (_reserves.is_empty() and not arrivals.is_empty()):
		return _checkpoint_error("保存された予備隊の記録を読めません。")
	var awakenings: Variant = state.get("awakenings", {})
	if not _valid_lasting_awakenings(awakenings, arrivals):
		return _checkpoint_error("保存された覚醒の人材・兵種・技が戦場の台本と一致しません。")
	var lua_lasting: Variant = unit_skills.read_lasting(self, state.get("lua_lasting_forms", []))
	if lua_lasting == null:
		return _checkpoint_error("保存された Lua の変身の人材・兵種・技を読めません。")
	var permanent_skills: Variant = unit_skills.read_permanent(self, state.get("permanent_skills", {}))
	if permanent_skills == null:
		return _checkpoint_error("保存されたずっと残る技の変更の人材・技を読めません。")
	# 天気（#1558）：欄が無ければ戦闘の始めの天気。あれば確かめてから使う。
	var weather_state: Variant = BattleWeather.read(state.weather) if state.has("weather") else _weather_start
	if not weather_state is Dictionary or weather_state.is_empty():
		return _checkpoint_error("保存された天気の状態を読めません。")
	var signals: Variant = state.get("battle_signals", [])
	if not signals is Array:
		return _checkpoint_error("戦闘で起きた合図の一覧を読めません。")
	var restored_signals: Dictionary[String, bool] = {}
	for id: Variant in signals:
		if not id is String or id.is_empty() or id != id.strip_edges() or id.to_utf8_buffer().size() > 64 or restored_signals.has(id):
			return _checkpoint_error("保存された戦闘の合図の名前が正しくありません。")
		restored_signals[id] = true
	var held: Variant = state.get("scripted_squad_holds", [])
	if not held is Array:
		return _checkpoint_error("保存された部隊の待機状態を読めません。")
	var locked: Variant = state.get("player_locked_squads", [])
	if not locked is Array:
		return _checkpoint_error("保存された部隊の操作権を読めません。")
	var relink: bool = not _checkpoint_route.is_empty() and _checkpoint_route[-1].size() == 4
	# 時限の印（#1468 §3）：版8だけが持てる。中身は保存の C++ の状態（ユニット数・刻み）と照らして確かめる。
	var has_timers: bool = state.has("timers") or state.has("timer_seq")
	if has_timers and (int(state.version) < 8 or not state.has("timers") or not state.has("timer_seq")):
		return _checkpoint_error("保存された時限の印を読めません。")
	# 技の封印（#1468 §3）：版8だけが持てる。番号は保存の C++ の状態のユニット数と照らして確かめる。
	var has_seals: bool = state.has("skill_seals")
	var has_summons: bool = state.has("summons")
	var summon_rows: Variant = []
	var summon_counts: Variant = {}
	var summon_forever: Variant = {}
	var summon_adds: Variant = []
	var summon_origins: Variant = {}
	var unit_passives: Variant = {}
	if has_seals and (int(state.version) < 8 or not state.skill_seals is PackedInt32Array):
		return _checkpoint_error("保存された技の封印を読めません。")
	# 合図（#1539 §6）：版9だけが持てる。4つの欄がそろっていること。中身は保存の C++ の状態のユニット数と照らして確かめる。
	var has_hooks: bool = state.has("hooks") or state.has("hook_seq") or state.has("hook_used") or state.has("hook_queue")
	if has_hooks and (int(state.version) < 9 or not state.has("hooks") or not state.has("hook_seq")
			or not state.has("hook_used") or not state.has("hook_queue")):
		return _checkpoint_error("保存された合図の見張りを読めません。")
	# 戦闘のイベント（#1603 §6）：版9だけが持てる。2つの欄がそろっていること。
	var has_events: bool = state.has("battle_events") or state.has("battle_event_seq")
	if has_events and (int(state.version) < 9 or not state.has("battle_events") or not state.has("battle_event_seq")):
		return _checkpoint_error("保存された戦闘のイベントの要求を読めません。")
	if state.version == 1:
		if not structures.list.is_empty() or not scenery.list.is_empty():
			return _checkpoint_error("この版では耐久物と景観の状態を読めません。")
	elif not structures.checkpoint_valid(state.get("structures"), relink) or not scenery.checkpoint_valid(state.get("scenery")):
		return _checkpoint_error("保存された耐久物や景観の状態を読めません。")
	var started: Array = []
	for row: Array in state.started:
		started.append({"data": _checkpoint_programs[row[0]], "start": row[1]})
	var floods: Variant = gimmicks.checkpoint_floods(state.get("floods") if state.version >= 3 else [], started)
	if floods == null:
		return _checkpoint_error("保存された洪水の浸水順を読めません。")
	var monitors: Array[Dictionary] = []
	for row: Array in state.pending:
		var program: Dictionary = _checkpoint_programs[row[0]]
		var trigger: Dictionary = program.trigger
		var monitor := CheckpointTrigger.new()
		monitor.prepare(String(trigger.lua), String(program.get("name", "台本")))
		if not monitor.problem.is_empty():
			return _checkpoint_error("待機中の開始条件を読み直せません。")
		monitors.append({"data": program, "delay": row[1], "monitor": monitor,
			"area": String(trigger.get("area", "")), "object": String(trigger.get("object", ""))})
	var restored_locks := {}
	# ここまで実行中の地図は変えない。C++ 側も成功した場合だけ状態を入れ替える。
	if not structures.list.is_empty() or relink or not _reserves.is_empty() or not held.is_empty() or not locked.is_empty() \
			or has_timers or has_seals or has_hooks or has_summons or state.has("unit_passives") or state.has("summon_levels"):
		# 保存された部隊と物の対応も、実行中の戦闘へ入れる前に確かめる。
		var probe = ClassDB.instantiate("BattleNative")
		if not probe.restore_checkpoint(state.native):
			return _checkpoint_error("保存された部隊の状態を読めません。")
		if (not structures.list.is_empty() or relink) and not structures.checkpoint_matches_units(probe, state.structures):
			return _checkpoint_error("保存された部隊と耐久物の対応を読めません。")
		if not _valid_reserve_arrivals(probe, arrivals):
			return _checkpoint_error("保存された予備隊の対応を読めません。")
		var count: int = probe.get_squad_state().size() / 4
		if held.size() > count or held.any(func(id): return not _checkpoint_index(id, count)):
			return _checkpoint_error("保存された部隊の待機先を読めません。")
		for squad: Variant in locked:
			if not _checkpoint_index(squad, count) or restored_locks.has(squad):
				return _checkpoint_error("保存された操作権の部隊を読めません。")
			restored_locks[squad] = true
		if has_timers and not BattleTimers.checkpoint_valid(state.timers, state.timer_seq, probe.unit_count(),
				probe.get_tick(), type_ids):
			return _checkpoint_error("保存された時限の印を読めません。")
		if has_seals and not _checkpoint_seals_valid(state.skill_seals, probe.unit_count()):
			return _checkpoint_error("保存された技の封印を読めません。")
		if has_summons:
			summon_rows = BattleSummons.read_rows(state.summons, probe.unit_count(), probe.squad_count(), types.size())
			if summon_rows == null:
				return _checkpoint_error("保存された召喚物の記録を読めません。")
		if state.has("summon_counts"):
			summon_counts = BattleSummons.read_counts(state.summon_counts, probe.unit_count(), probe.squad_count())
			if summon_counts == null:
				return _checkpoint_error("保存された召喚の数えを読めません。")
		if state.has("summon_forever"):
			summon_forever = BattleSummons.read_forever(state.summon_forever)
			if summon_forever == null:
				return _checkpoint_error("保存されたずっと数える召喚の数えを読めません。")
		if state.has("summon_limit_adds"):
			summon_adds = BattleSummons.read_limit_adds(state.summon_limit_adds, probe.unit_count())
			if summon_adds == null:
				return _checkpoint_error("保存された召喚の上限の足し引きを読めません。")
		if state.has("origins"):
			summon_origins = BattleSummons.read_origins(state.origins, probe.unit_count())
			if summon_origins == null:
				return _checkpoint_error("保存された写しの元の人材を読めません。")
		if state.has("summon_levels") and not _checkpoint_unit_levels_valid(state.summon_levels, probe.unit_count()):
			return _checkpoint_error("保存された召喚ユニットのレベルを読めません。")
		if state.has("unit_passives"):
			unit_passives = unit_skills.read_carried(self, state.unit_passives, probe.unit_count())
			if unit_passives == null:
				return _checkpoint_error("保存された常に効く技の付与を読めません。")
		if has_hooks and not BattleHooks.checkpoint_valid(state.hooks, state.hook_seq, state.hook_used, state.hook_queue,
				probe.unit_count(), type_ids, types):
			return _checkpoint_error("保存された合図の見張りを読めません。")
		if has_events and not BattleHooks.events_valid(state.battle_events, state.battle_event_seq, probe.unit_count(), type_ids):
			return _checkpoint_error("保存された戦闘のイベントの要求を読めません。")
	if not native.restore_checkpoint(state.native):
		return _checkpoint_error("保存された部隊・移動・技の状態を読めません。")
	# 台本の指示・結果の合図の組み直しより前、_pull() より前に、物語の時計との差を戻す（#1427 §3.1）。
	_rewound_ticks = maxi(0, _checkpoint_rewound(state))
	_rewind_loaded_used = int(state.get("rewind_used", 0)) if _rewound_ticks > 0 else 0
	if has_timers:
		_timers.restore(state.timers, state.timer_seq, type_ids)
	else:
		_timers.restore([], 0)
	# 合図の見張り・使った回数・持ち越し（欄が無ければ空）。
	if has_hooks:
		_hooks.restore(state.hooks, state.hook_seq, state.hook_used, state.hook_queue)
	else:
		_hooks.reset()
	_hook_damage.clear()
	_hook_levelups.clear()
	_hook_warned_carry = false
	# 戦闘のイベントを待っている要求（欄が無ければ空）。読んだ要求は知らせ直す対象にする（下の _finish の後）。
	_battle_events.clear()
	_battle_event_fresh.clear()
	_battle_event_new.clear()
	_battle_event_warned_wait = false
	# 通し番号は戦闘の中で増えるだけ（再利用しない）。欄が無い保存でも今の値を下げない。
	if has_events:
		_battle_event_seq = maxi(_battle_event_seq, int(state.battle_event_seq))
		for request: Dictionary in state.battle_events:
			_battle_events.append(request.duplicate())
			_battle_event_fresh.append(request.duplicate())
	# C++ への入れ直しは _finish_checkpoint_restore（_pull の前）で行う。
	_skill_seals = {}
	if has_seals:
		for unit: int in state.skill_seals:
			_skill_seals[unit] = true
	_restore_summoned_levels(state.get("summon_levels", {}))
	# 召喚物の表（つなぎ・cpu_always の入れ直しは _finish_checkpoint_restore）。
	summons.rows = summon_rows
	summons.counts = summon_counts
	summons.forever_added = summon_forever
	summons.limit_adds = summon_adds
	summons.origins = summon_origins
	scripted_squad_holds.clear()
	for squad: int in held:
		scripted_squad_holds[squad] = true
		native.set_squad_hold(squad, true)
	player_locked_squads = restored_locks
	_lasting_awakenings = awakenings.duplicate(true)
	unit_skills.lasting = lua_lasting
	unit_skills.permanent = permanent_skills
	unit_skills.carried = unit_passives
	weather.from_dict(weather_state)
	# 旧保存の天気は空文字と晴れを共に clear とする。開始時の指定と移行記録で復元する。
	sunny_sky = weather.target == BattleWeather.CLEAR and (_sunny_start or weather.to_tick>0 or _weather_start.get("kind")!=BattleWeather.CLEAR)
	_battle_signals = restored_signals
	_restore_reserve_arrivals(arrivals)
	map.heights = state.height
	map.terrain.assign(state.terrain)
	map.cover = state.cover
	for i in map.objects.size():
		var ob: Dictionary = map.objects[i]
		var saved: Array = state.objects[i]
		ob.id = saved[0]
		ob.def = map.object_defs[ob.id]
		ob.erase("_initial_id")
		ob.erase("state")
		ob.erase("rubble_cleared")
		if saved[1] != "": ob["_initial_id"] = saved[1]
		if saved[2] != "": ob.state = saved[2]
	for i: Variant in state.get("rubble_cleared", []):   # 削れきった瓦礫（#3117 の続き、欄が無ければ無し）
		if (i is int or i is float) and int(i) >= 0 and int(i) < map.objects.size():
			map.objects[int(i)]["rubble_cleared"] = true
	if state.version >= 2:
		structures.restore_checkpoint(state.structures)
		scenery.restore_checkpoint(state.scenery)
	structures.restore_lua_flags(state.get("object_flags", []))
	structures.relink_rubble()   # 削れる途中の瓦礫の印（C++ の残りの体力から）
	map.rebuild_objects()
	map._edges.clear()
	for i in map.terrain.size():
		_selected[i] = _terrain_numbers[map.cover.get(i, map.terrain[i])]
	gimmicks.gimmicks = started
	var base_tick := 0 if _checkpoint_route.is_empty() else int(_checkpoint_route[-1][1])
	# 台本の開始刻みは物語の時計なので、C++ の刻みに巻き戻した分を足して渡す。
	gimmicks.restore_person_orders(native.get_tick() + _rewound_ticks, base_tick)
	gimmicks.restore_result_signals(native.get_tick() + _rewound_ticks)
	gimmicks._floods = floods
	gimmicks._pending = monitors
	gimmicks._slides = state.slides
	gimmicks._object_changes.assign(state.object_changes)
	gimmicks.changed.clear()
	gimmicks.flooded_recent.clear()
	gimmicks.object_track_changed = false
	stage_events._fired = state.fired
	stage_events._scheduled = state.scheduled
	siege.plans = state.siege_plans
	auto_teams.assign(state.auto)
	if state.version >= 4:
		effect_names.assign(state.effect_names)
	_finish_checkpoint_restore()
	# 待っている戦闘のイベントを知らせ直す。画面の無い戦闘（auto_finish）は次の step() で終える。
	if not auto_finish_battle_events:
		_announce_battle_events()
	return true


func _valid_reserve_arrivals(probe, arrivals: Variant) -> bool:
	if not arrivals is Dictionary or arrivals.size() > _reserves.size():
		return false
	var seen := {}
	var state: PackedInt32Array = probe.get_squad_state()
	for person: Variant in arrivals:
		var squad: Variant = arrivals[person]
		if not person is String or not _reserves.has(person) or not squad is int \
				or squad < _initial_squad_count or squad >= state.size() / 4:
			return false
		if seen.has(squad) or state[squad * 4 + 3] != _reserves[person].team:
			return false
		var members: PackedInt32Array = probe.get_squad_members(squad)
		if members.size() != _reserves[person].troops.size() + 1:
			return false
		seen[squad] = true
	return true


func _restore_reserve_arrivals(arrivals: Dictionary) -> void:
	_arrived_reserves = arrivals.duplicate()
	for person: String in _reserves:
		var squad: int = arrivals.get(person, -1)
		stage_squad_ids[_reserves[person].slot] = squad
		_battle_person_slots.erase(person)
		if squad >= 0:
			_record_person(person, squad)


# 途中保存の skill_seals：ユニットの番号が範囲内（0 以上、保存のユニット数未満）で重ならない。
static func _checkpoint_seals_valid(units: PackedInt32Array, unit_count: int) -> bool:
	var seen := {}
	for unit: int in units:
		if unit < 0 or unit >= unit_count or seen.has(unit):
			return false
		seen[unit] = true
	return true


func _finish_checkpoint_restore() -> void:
	# 技の封印は C++ のチェックポイントに入らないので、読み込んだ表を _pull() の前に C++ へ入れ直す（#1468 §3）。
	_push_skill_seals()
	# 召喚物のつなぎ・cpu_always も C++ の保存に入らない（段階 S2 §7）。
	summons.reapply(self)
	# 版28以前の途中保存は人材の番号を持たないので、出撃枠の本人へ付け直す（版29でも同じ値になる）。
	for person: String in _battle_person_slots:
		for squad: int in _battle_person_slots[person]:
			_mark_person_unit(person, squad)
	# 元の初期編成に加わった召喚部隊も取り直す。表示通知は次の刻みから受け取る。
	squad_members.clear()
	_sync_unit_info(0, native.unit_count())
	_sync_squad_members(0, native.squad_count())
	_pull()
	# 天気の強さは刻みから計算し直す（保存の値と同じ式・同じ刻みなので同じ値になる）。
	weather.step(tick)
	_hook_rebaseline()
	view_events.clear()
	object_cells_changed.clear()
	events.clear()
	order_log.clear()
	siege.log.clear()


# 初期の兵種と地形の登録を持つ別候補へ、宣言済みの地図だけを同じ順で通す。
func _checkpoint_candidate(route: Array, late: Array = []):
	if _checkpoint_start.is_empty():
		return null
	var candidate = get_script().new()
	# 途中で足した型を作り直すための表（BATTLE-SUMMON-SKILLS §8）。開始時の型の絵だけを渡す。
	candidate._late_source = _late_source
	candidate._late_types = _late_types.slice(0, _late_base).duplicate(true)
	candidate._late_keys = _late_base_keys.duplicate()
	candidate._late_base = _late_base
	candidate._late_base_keys = _late_base_keys
	candidate._origin_numbers = _origin_numbers.duplicate()
	candidate._person_origin_units = _person_origin_units.duplicate()
	candidate.effect_defs = effect_defs
	candidate.resist_ids.assign(resist_ids)
	for index: int in motion_rigs:
		if index < _checkpoint_start.types.size():
			candidate.motion_rigs[index] = motion_rigs[index]
	candidate._scripted_skill_types = _scripted_skill_types.duplicate()
	# gun_delay の名前の番号（#1824）。足し直す型が同じ名前に同じ番号を使うよう、今の表を渡す（#2770）。
	candidate._gun_keys = _gun_keys.duplicate()
	candidate.awakening_types = awakening_types.duplicate()
	candidate.awakening_keeps_bonuses = awakening_keeps_bonuses
	candidate._awakening_bonuses_by_person = _awakening_bonuses_by_person
	candidate._persistent_awakening_forms = _persistent_awakening_forms
	candidate._battle_person_slots = _battle_person_slots.duplicate(true)
	candidate._battle_chapter_values = _battle_chapter_values.duplicate()
	candidate._weather_start = _weather_start
	candidate._sunny_start = _sunny_start
	candidate._attack_team = _attack_team
	candidate._reserves = _reserves
	candidate._reserve_growth = _reserve_growth
	candidate._initial_squad_count = _initial_squad_count
	candidate.stage_squad_ids = stage_squad_ids.duplicate()
	candidate.native = ClassDB.instantiate("BattleNative")
	if not candidate.native.restore_checkpoint(_checkpoint_start.native):
		return null
	# 原作式の技の表は途中保存に入らないので、開始時までと同じ呼び出しで登録し直す（#2770）。
	for call: Array in _checkpoint_start.get("classic_calls", []):
		candidate._classic_call(call[0], call[1])
	# 途中保存に入らない型の欄（逃げる・押し合いの半径・召喚の上限など）も、今の戦闘が登録した値を写す（#2817）。
	if candidate.native.has_method(&"adopt_registered_from"):
		candidate.native.adopt_registered_from(native)
	candidate.rules = rules
	candidate.dt = dt
	candidate.types = _checkpoint_start.types.duplicate()
	candidate.type_ids.assign(_checkpoint_start.type_ids)
	# 覚える技（#2672）の鎖は開始時の型の分を渡す（後から足す型の分は、足し直すときに入る）。
	if not _learn_chains.is_empty():
		candidate._classic_skills = _classic_skills
		candidate._learn_floor = _learn_floor.duplicate()
		for kind: int in _learn_chains:
			if kind < _checkpoint_start.types.size():
				candidate._learn_chains[kind] = _learn_chains[kind]
		for kind: int in _learn_diff:
			if kind < _checkpoint_start.types.size():
				candidate._learn_diff[kind] = _learn_diff[kind]
	candidate.effect_ids.assign(effect_ids)
	candidate.tag_ids.assign(tag_ids)
	candidate.move_ids.assign(move_ids)
	candidate.move_defs = move_defs
	candidate._kind_index = _checkpoint_start.kinds.duplicate()
	candidate.effect_names.assign(_checkpoint_start.effects)
	candidate._read_summon_sources = _read_summon_sources
	candidate.structures = Structures.new()
	candidate.structures.sim = candidate
	candidate.structures.swap_teams = structures.swap_teams
	candidate.structures.fortification_percent = structures.fortification_percent
	candidate.stage_events = EventRunner.new()
	candidate.stage_events.sim = candidate
	candidate.stage_events.events = stage_events.events
	candidate.stage_events.maps = stage_events.maps
	candidate.stage_events.gimmick_files = stage_events.gimmick_files
	var start := BattleMap.new()
	start.gates_closed = _checkpoint_start.gates_closed
	start.setup(_checkpoint_start.map, map.common_terrain_defs, map.rules, map.common_object_defs, map.terrain_library_root)
	# 初期記録には既に固定した配置物が入っているため、自動配置を再度追加しない。
	start.auto_placement = null
	start._auto_physical.clear()
	start.freeze_auto_objects()
	start.rebuild_objects()
	start.moves = move_defs
	candidate.map = start
	# 新しく作った計算には型の対象選び・補助・目印が無いので、同じ値で登録し直す（警告は元の戦闘と共有）。
	candidate._target_person_numbers = _target_person_numbers
	candidate._target_by_script = _target_by_script
	candidate.target_warnings = target_warnings
	candidate._register_target_select()
	# 新方式の表と型の欄も途中保存に入らないので、新しい計算へ登録し直す。
	candidate.vt_combat = vt_combat
	candidate._vt_attr_index = _vt_attr_index
	candidate._register_vt_types()
	candidate.structures.bind_checkpoint_start(start, _checkpoint_start.structures, _checkpoint_start.structure_types)
	if candidate._checkpoint_terrain_hash() != _checkpoint_start.terrain_hash:
		return null
	start.cover_changed.connect(candidate._on_cover_changed)
	candidate._select_terrains()
	candidate._sync_unit_info(0, candidate.native.unit_count())
	candidate._sync_squad_members(0, candidate.native.squad_count())
	candidate._pull()
	for row: Array in route:
		var path: String = row[0]
		# 足した型は、地図切替で耐久物の型が増える前後の順を番号で守って足す。
		if not candidate._restore_late_types(late, true):
			return null
		# 版4では切替先の耐久物を登録していなかった。過去の経路だけ旧状態を再現する。
		candidate.switch_map(stage_events.maps[path], stage_events.gimmick_files[path], "keep", "", row.size() == 4)
		if candidate._checkpoint_terrain_hash() != row[2]:
			return null
	if not candidate._restore_late_types(late):
		return null
	if route.is_empty():
		candidate.scenery.setup(start)
		candidate.gimmicks = GimmickRunner.new()
		candidate.gimmicks.sim = candidate
		candidate.gimmicks.map = start
		candidate.gimmicks.rate = rate()
		candidate._remember_checkpoint_map()
		candidate._checkpoint_programs.assign(_checkpoint_start.programs)
	else:
		candidate._remember_checkpoint_map()
	candidate._checkpoint_route = route
	return candidate


# 別候補で復元が成立してから、盤面・計算・地図ごとの状態を入れ替える。
func _install_checkpoint_candidate(candidate) -> void:
	map.cover_changed.disconnect(_on_cover_changed)
	candidate.map.cover_changed.disconnect(candidate._on_cover_changed)
	map = candidate.map
	map.cover_changed.connect(_on_cover_changed)
	native = candidate.native
	if not _learn_chains.is_empty():
		_learn_chains = candidate._learn_chains
	_learn_diff = candidate._learn_diff
	_rewound_ticks = candidate._rewound_ticks
	_rewind_loaded_used = candidate._rewind_loaded_used
	_timers = candidate._timers
	_hooks = candidate._hooks
	# 合図の出来事の持ち越しと警告は、古い戦闘の分を残さない（前の刻みの記録は _finish_checkpoint_restore が取り直す）。
	_hook_damage.clear()
	_hook_levelups.clear()
	_hook_warned_carry = false
	# 戦闘のイベントの待ち：保存の要求へ置き換える。古い要求・未通知・待ちの警告は消す。通し番号は下げない。
	_battle_events = candidate._battle_events.duplicate(true)
	_battle_event_fresh.clear()
	for request: Dictionary in _battle_events:
		_battle_event_fresh.append(request.duplicate())
	_battle_event_new.clear()
	_battle_event_warned_wait = false
	_battle_event_seq = maxi(_battle_event_seq, candidate._battle_event_seq)
	_skill_seals = candidate._skill_seals
	# 候補は組み直しを通らないので、呼ばれたユニットの分だけを入れ替える（最初からいる部隊の分は残す）。
	_restore_summoned_levels(candidate._unit_levels)
	summons.rows = candidate.summons.rows
	summons.counts = candidate.summons.counts
	summons.forever_added = candidate.summons.forever_added
	summons.limit_adds = candidate.summons.limit_adds
	summons.origins = candidate.summons.origins
	types = candidate.types
	type_ids = candidate.type_ids
	_scripted_skill_types = candidate._scripted_skill_types
	_install_late_types(candidate)
	_summon_due = types.any(func(def: Dictionary) -> bool: return def.has("summon_options"))
	_setup_skill_cast_lua()
	_setup_skill_hit_lua()
	_hook_native_cursor = 0
	_hook_native_flags()
	structures = candidate.structures
	structures.sim = self
	gimmicks = candidate.gimmicks
	gimmicks.sim = self
	scenery = candidate.scenery
	map_switches = candidate.map_switches
	_checkpoint_route = candidate._checkpoint_route
	_checkpoint_programs = candidate._checkpoint_programs
	_checkpoint_object_ids = candidate._checkpoint_object_ids
	_terrain_ids = candidate._terrain_ids
	_terrain_numbers = candidate._terrain_numbers
	_selected = candidate._selected
	_kind_index = candidate._kind_index
	effect_names.assign(candidate.effect_names)
	auto_teams.assign(candidate.auto_teams)
	stage_events._fired = candidate.stage_events._fired
	stage_events._scheduled = candidate.stage_events._scheduled
	siege.plans = candidate.siege.plans
	scripted_squad_holds = candidate.scripted_squad_holds
	player_locked_squads = candidate.player_locked_squads
	_lasting_awakenings = candidate._lasting_awakenings
	unit_skills = candidate.unit_skills
	weather = candidate.weather
	sunny_sky = candidate.sunny_sky
	_battle_signals = candidate._battle_signals
	_restore_reserve_arrivals(candidate._arrived_reserves)
	_finish_checkpoint_restore()


# 候補で足し直した型の記録・絵・読む出来事の印・補助の技の登録を受け取る（足した型が無ければ何もしない）。
func _install_late_types(candidate) -> void:
	var start: int = _checkpoint_start.types.size()
	if candidate._late_types.is_empty() and _late_types.is_empty():
		return
	_late_types = candidate._late_types
	_late_keys = candidate._late_keys
	_late_warned = _late_warned or candidate._late_warned
	for index: int in motion_rigs.keys():
		if index >= start:
			motion_rigs.erase(index)
	for index: int in candidate.motion_rigs:
		if index >= start:
			motion_rigs[index] = candidate.motion_rigs[index]
	area_pulses_enabled = area_pulses_enabled or candidate.area_pulses_enabled
	classic_enabled = classic_enabled or candidate.classic_enabled
	homing_splash_enabled = homing_splash_enabled or candidate.homing_splash_enabled
	_read_area_impacts = _read_area_impacts or candidate._read_area_impacts
	_read_summon_sources = _read_summon_sources or candidate._read_summon_sources
	_ally_buff_types = candidate._ally_buff_types
	_target_skill_types = candidate._target_skill_types
	_target_by_script = candidate._target_by_script
	_target_points = candidate._target_points
	_target_areas = candidate._target_areas
	_setup_target_pick_lua()
	if types.size() > start:
		types_added.emit(start, types.size() - start)


func _validate_checkpoint_route(state: Dictionary, route: Array) -> bool:
	if not _validate_checkpoint_events(state):
		return false
	var completed := {}
	for id: int in state.fired:
		for action: Dictionary in stage_events.events[id].get("do", []):
			var path: String = action.get("map", "")
			if action.get("type") == "switch_map" and stage_events.maps.has(path):
				completed[path] = int(completed.get(path, 0)) + 1
	for slot: Array in state.scheduled:
		var action: Dictionary = slot[1]
		var path: String = action.get("map", "")
		if action.get("type") == "switch_map" and completed.has(path):
			completed[path] -= 1
	var previous := -1
	for row: Variant in route:
		if not row is Array or row.size() not in [3, 4] or (row.size() == 4 and (state.version < 5 or not row[3] is bool or not row[3])) \
				or not row[0] is String or not stage_events.gimmick_files.has(row[0]) \
				or not _checkpoint_tick(row[1]) or row[1] < previous \
				or not row[2] is PackedByteArray or row[2].size() != 32 or int(completed.get(row[0], 0)) <= 0:
			return false
		completed[row[0]] -= 1
		previous = row[1]
	return completed.values().all(func(count: int) -> bool: return count == 0)


static func _validate_checkpoint_effect_names(names: Variant) -> bool:
	if not names is Array:
		return false
	var seen := {}
	for id: Variant in names:
		if not id is String or seen.has(id):
			return false
		seen[id] = true
	return true


func _checkpoint_supported() -> bool:
	return native != null and map._auto_frozen and gimmicks != null


func _checkpoint_error(problem: String) -> bool:
	checkpoint_problem = problem
	return false


static func _checkpoint_hash(payload: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(payload)
	return context.finish()


func _validate_checkpoint(state: Dictionary) -> bool:
	if not state.get("native") is PackedByteArray or not state.get("auto") is Array \
			or state.auto.size() != 2 or not state.auto[0] is bool or not state.auto[1] is bool \
			or not state.get("height") is PackedInt32Array or state.height.size() != map.heights.size() \
			or not state.get("terrain") is Array or state.terrain.size() != map.terrain.size() \
			or not state.get("cover") is Dictionary or not state.get("objects") is Array \
			or state.objects.size() != map.objects.size():
		return false
	for i in state.terrain.size():
		if not state.terrain[i] is String or not _terrain_numbers.has(state.terrain[i]) \
				or absi(state.height[i]) > 65536:
			return false
	for id: Variant in state.cover:
		if not _checkpoint_index(id, state.terrain.size()) or not state.cover[id] is String \
				or not _terrain_numbers.has(state.cover[id]):
			return false
	for i in state.objects.size():
		var row: Variant = state.objects[i]
		if not row is Array or row.size() != 3 or not row[0] is String or not map.object_defs.has(row[0]) \
				or not row[1] is String or not row[2] is String \
				or (row[2] != "" and row[2] not in Structures.CHECKPOINT_STATES and not _known_object_state(row)) \
				or (row[0] if row[1] == "" else row[1]) != _checkpoint_object_ids[i] \
				or (state.version == 1 and map.object_defs[row[0]].has("hp")):
			return false
	return _validate_checkpoint_programs(state) and _validate_checkpoint_events(state)


# 途中保存の物の状態が、その物（差し替えた後の物）の足せる状態か（#3121）
func _known_object_state(row: Array) -> bool:
	var id := String(row[0]) if String(row[1]) == "" else String(row[1])
	return map.object_defs.has(id) and ObjectStates.known_state(map.object_defs[id], String(row[2]))


func _validate_checkpoint_programs(state: Dictionary) -> bool:
	if not state.get("started") is Array or not state.get("pending") is Array \
			or state.started.size() + state.pending.size() > _checkpoint_programs.size() \
			or not state.get("slides") is Array or not state.get("object_changes") is Array:
		return false
	var object_tracks: Array = []
	var slide_count := 0
	for row: Variant in state.started + state.pending:
		if not row is Array or row.size() != 2 or not _checkpoint_index(row[0], _checkpoint_programs.size()) \
				or not _checkpoint_tick(row[1]):
			return false
	for row: Array in state.pending:
		var trigger: Variant = _checkpoint_programs[row[0]].get("trigger")
		if not trigger is Dictionary or not trigger.get("lua") is String:
			return false
	for row: Array in state.started:
		for track: Dictionary in _checkpoint_programs[row[0]].get("tracks", []):
			if track.type == "object_change":
				object_tracks.append(track)
			elif track.type == "terrain":
				slide_count += 1
	if state.slides.size() != slide_count or state.object_changes.size() > object_tracks.size():
		return false
	for row: Variant in state.object_changes:
		if not row is Dictionary or not object_tracks.has(row.get("track")) or not _checkpoint_tick(row.get("tick")):
			return false
		object_tracks.erase(row.track)
	for slide: Variant in state.slides:
		if not slide is Dictionary or not _checkpoint_tick(slide.get("t0")) or not _checkpoint_tick(slide.get("dur")) \
				or slide.dur < 1 or not slide.get("first") is int or not slide.get("last") is int \
				or not slide.get("ease") is String or not slide.get("cells") is Array:
			return false
		for cell: Variant in slide.cells:
			if not cell is Dictionary or not _checkpoint_index(cell.get("i"), map.terrain.size()) \
					or not cell.get("h0") is int or absi(cell.h0) > 65536 \
					or not cell.get("dh") is int or absi(cell.dh) > 65536 \
					or not cell.get("delay") is int or absi(cell.delay) > 2000000000 \
					or not cell.get("switched") is bool or not cell.get("finished") is bool \
					or not cell.get("terrain") is String or (cell.terrain != "" and not _terrain_numbers.has(cell.terrain)):
				return false
	return true


func _validate_checkpoint_events(state: Dictionary) -> bool:
	if not state.get("fired") is Dictionary or not state.get("scheduled") is Array \
			or not state.get("siege_plans") is Dictionary:
		return false
	var actions: Array = []
	for id: Variant in state.fired:
		if not _checkpoint_index(id, stage_events.events.size()) or state.fired[id] != true:
			return false
		actions.append_array(stage_events.events[id].get("do", []))
	for row: Variant in state.scheduled:
		if not row is Array or row.size() != 2 or not _checkpoint_tick(row[0]) or not actions.has(row[1]):
			return false
		actions.erase(row[1])
	for id: Variant in state.siege_plans:
		var plan: Variant = state.siege_plans[id]
		if not id is int or id < 0 or not plan is Dictionary \
				or not plan.get("kind") is String or not plan.get("target") is int \
				or not plan.get("score") is float:
			return false
	return true


# 原作式の技で呼ばれたユニットのレベルだけを取り出す（途中保存用、#2526）。
func _summoned_unit_levels() -> Dictionary:
	var out := {}
	for unit: int in _unit_levels:
		if unit < summon_sources.size() and summon_sources[unit] >= 0:
			out[unit] = int(_unit_levels[unit])
	return out


# 呼ばれたユニットのレベルを保存の分に入れ替える。今の表の呼ばれたユニットの分は先に消す
# （保存より後に呼ばれたユニットの古いレベルを残さない）。summon_sources は読み戻す前の表。
func _restore_summoned_levels(saved: Dictionary) -> void:
	for unit: int in _unit_levels.keys():
		if unit < summon_sources.size() and summon_sources[unit] >= 0:
			_unit_levels.erase(unit)
	_unit_levels.merge(saved, true)


# 保存された {ユニット番号: レベル} を確かめる。レベルは 1〜9999。
static func _checkpoint_unit_levels_valid(value: Variant, unit_count: int) -> bool:
	if not value is Dictionary or value.size() > unit_count:
		return false
	for unit: Variant in value:
		var level: Variant = value[unit]
		if not _checkpoint_index(unit, unit_count) or not level is int or level < 1 or level > 9999:
			return false
	return true


static func _checkpoint_index(value: Variant, size: int) -> bool:
	return value is int and value >= 0 and value < size


static func _checkpoint_tick(value: Variant) -> bool:
	return value is int and value >= 0 and value <= 2000000000


# 情報パネルに出す「部隊の中で付いた技」（#2126）：[[見出し, [技の名前…]]…]。無ければ []。
func given_skill_lines(unit: int) -> Array:
	if unit < 0 or unit >= squad_of.size() or unit >= utype.size():
		return []
	for stage_index: int in _given_lines:
		if stage_index >= stage_squad_ids.size() or stage_squad_ids[stage_index] != squad_of[unit]:
			continue
		var row: Dictionary = _given_lines[stage_index]
		var type_id := type_ids[utype[unit]] if utype[unit] < type_ids.size() else ""
		if row.troops.has(type_id):
			return row.troops[type_id]
		if type_id == row.leader:
			return row.leader_lines
	return []

