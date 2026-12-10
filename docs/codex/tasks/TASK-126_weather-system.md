# TASK-126：天気の仕組み（戦闘中に変わる・移り変わり・地図の反応）

- 元の Issue：#801、#816。ロードマップ：`MAP-GIMMICK-ROADMAP.md` の 1 番。
- 起点：`prototypes-02-09`（650b3df 以降）。試験：`tests/battle_weather_state.gd`（新規）。

## いまの作り（確認済み）
- 戦略画面が地方ごとに天気（clear・rain・storm・snow）を決め、`data/strategy/rules.json` の `weathers.<id>.gimmicks` の台本（`gimmicks/weather_rain.json` など）を戦闘に足すだけ。戦闘の間は変わらない。
- 地形の Lua からは `battle_weather()` で天気の id を読めるが、ギミックの開始条件（`gimmick_trigger.gd`）からは読めない。
- 雨の見た目は台本の `rain` トラック（強さのキー）。

## 作るもの
### 1. 天気の状態（計算側）
`scripts/battle_weather.gd`（新規、RefCounted）。戦闘の計算（BattleSim）が1つ持つ。
```gdscript
var current: String = "clear"      # いまの天気の id（rules.json の weathers のキー）
var strength: float = 0.0          # 0〜1。移り変わりの途中は 0 と 1 の間
var target: String = "clear"       # 移り変わり先
var from_tick: int = 0             # 移り変わりの始まり
var to_tick: int = 0               # 移り変わりの終わり（from_tick と同じなら即時）
func setup(id: String, rules: Dictionary, rate: int) -> void
func change(id: String, seconds: float, tick: int) -> void   # 何秒かけて id へ。途中で呼ばれたら、その時点の強さから続ける
func step(tick: int) -> void
func to_dict() -> Dictionary / func from_dict(d: Dictionary) -> void   # 途中保存・巻き戻し用
```
- 移り変わりは「いまの天気の強さが 1→0 に下がってから、次の天気が 0→1 に上がる」。晴れ（clear）は強さを持たない。`change("rain", 6)` を晴れから呼ぶと、6 秒で雨が 0→1。雨から `change("clear", 8)` で 8 秒かけて止む。雨から雪は、前半で雨が止み、後半で雪が強まる。
- 変わり方の形は「ゆっくり始まりゆっくり終わる」（inout）で固定。

### 2. 天気の定義（データ）
`data/strategy/rules.json` の `weathers.<id>` に項目を足す（無ければ既定値）。
```json
"rain": {
  "name": "雨",
  "color": "#5a8ad8",
  "gimmicks": ["gimmicks/weather_rain.json"],
  "fade_in_sec": 6.0,
  "fade_out_sec": 8.0,
  "look": {"rain": 0.6, "darken": 0.22, "tint": "#c8d4ec", "sound": "rain_loop", "volume": -14}
}
```
- `look` があるときは、見た目（雨粒・暗さ・色合い・音）を天気の強さに比例して出す（強さ 0.5 なら雨粒 0.3）。`look` があれば `gimmicks` の台本は使わない（古い作品のために `look` が無いときだけ台本を使う）。

### 3. 天気を変える命令
- 技：技の定義（battle skill）に効果 `{"type": "weather", "to": "rain", "seconds": 6}` を足す。技を使った瞬間に `change` を呼ぶ。技を作る画面に「天気を変える：［雨▼］［6.0］秒かけて」の欄を足す。
- Lua：技の Lua（skill_cast_lua）と地形の Lua に `set_weather(id, seconds)`、どちらの Lua にも `weather()`（いまの id）と `weather_strength()`（0〜1）を足す。
- ギミックの開始条件（gimmick_trigger.gd）に `battle_weather()`・`weather_strength()` を足す（#816）。開始条件の画面に、コードを書かなくても選べる「天気が［雨▼］のとき（強さ［0.5］以上）」の欄を足す。

### 4. 天気ごとの地図の反応（地図のデータ）
地図ファイルに `weather_reactions` を足す。天気の強さに合わせて効く。
```json
"weather_reactions": [
  {"weather": "rain", "type": "water_rise", "area": [[40, 0], [66, 63]], "rise": 2, "terrain": "shallow"},
  {"weather": "snow", "type": "terrain_cover", "area": [[0, 0], [95, 63]], "cover": "snow", "threshold": 0.7}
]
```
- `water_rise`：つながった水のマスの水面を `rise × 強さ` 段上げ、沈んだ低い土地を `terrain` にする（今の flood の計算を使う。強さが下がれば戻る）。
- `terrain_cover`：強さが `threshold` を超えたら、範囲の地面に覆い（雪）をかける（今の覆いの仕組みを使う）。
- 地図エディターの「ギミック」モードの「天気への反応」の一覧で足す・消す・範囲を地図で引く（画面は TASK-130）。

### 5. 見た目
- `gimmick_view.gd` が天気の状態を毎フレーム読み、雨粒の量・暗さ・色合い・音量を強さに合わせる。降り始めは雨粒がまばらに始まり、止み際はまばらになって消える。
- 戦闘画面の上の帯に、いまの天気の名前（移り変わり中は「雨 → 晴れ」）。

## さわってよいファイル
`scripts/battle_weather.gd`（新規）、`scripts/battle_sim.gd`（天気の状態を持つ所・途中保存）、`scripts/gimmick_trigger.gd`、`scripts/terrain_lua.gd`、`scripts/skill_cast_lua.gd`、`scripts/combat_skill.gd`（効果の型）、`scripts/gimmick_view.gd`（天気の見た目）、`scripts/gimmick_runner.gd`（反応）、`scripts/data_loader.gd`、`scripts/strategy/strategy_battle.gd`（look があるとき台本を足さない）、`data/strategy/rules.json`、技を作る画面の該当部分、`tests/battle_weather_state.gd`（新規）、報告書。

## 試験（tests/battle_weather_state.gd）
1. 晴れから `change("rain", 6)`：0 秒で強さ 0、3 秒で 0.5 前後、6 秒で 1。途中で `change("clear", 4)` を呼ぶと、その時の強さから 4 秒で 0。
2. 雨から雪：前半で雨の強さが 0 になってから雪が上がる。
3. 技の効果 `weather` を持つ技を使うと天気が変わる。Lua の `set_weather` でも変わる。
4. 開始条件 `return battle_weather() == "rain"` の台本が、雨のときだけ始まる。晴れの戦闘では始まらない。
5. `water_rise` の地図で、雨の強さ 0.5 のとき水面が 1 段、1 のとき 2 段上がり、雨が止むと元に戻る。沈んだマスは歩けない（計算に効く）。
6. 途中保存して読み直すと、天気の状態（移り変わりの途中も）が同じ。
7. 古い作品（look の無い rules）で、天気の台本が今まで通り足される。照合値の試験を回す。
