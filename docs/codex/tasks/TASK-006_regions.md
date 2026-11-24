# TASK-006：歩いて行ける所の「区域番号」と、届かない敵を追わない動き（C++）

- 依頼した人：Claude
- 作業する人：Codex
- 元のブランチ：`prototypes-02-09`（`git log --oneline -5` に `f773252`（PR #9 の取り込み）があることを確かめる。無ければ始めずにユーザーに伝える）
- 作業ブランチ：`codex/TASK-006-regions`
- 報告書：`docs/codex/reports/YYYY-MM-DD_TASK-006.md`
- 合格の試験（**Claude が書いた。変えてはいけない**）：`prototypes/09_strategy/tests/check_climb.gd`
- **C++ を変えてよいタスク**です。`AGENTS.md` 7 章「C++ を変えるとき」を必ず読んでから始めてください。

---

## 0. 何のための作業か
高さのある地図では、すぐ近くにいる敵でも、崖の上にいて歩いて行けないことがあります。
今の戦闘では、近接の兵（剣など）がそういう敵を狙ってしまい、崖の下で動けなくなります。

そこで、地図のマスに**「歩いてつながっている所ごとの番号（区域番号）」**を付けます（ペンキの塗りつぶしと同じ考え方）。
- 同じ番号のマスどうしは、歩いて行き来できる。違う番号なら、歩いては行けない。
- 近接の兵と近接の部隊は、**違う区域にいる敵を狙わない**。
- 同じ区域でも、高さの差が大きくて今は殴れない敵（例：階段の先の城壁の上）は、兵が1人で真っすぐ向かわず、**部隊ごと道を探して（階段を通って）向かう**。

決まっていること：1マスに歩ける面は1枚だけ（橋の上と下を同時に歩く、のような重なりは作らない）。区域番号は地面を歩くユニット用で、空を飛ぶユニットには使わない。

## 1. さわってよいファイル

```scope
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/core/battle_core.cpp
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
deny: prototypes/09_strategy/tests/check_climb.gd
deny: prototypes/09_strategy/bin/libbattle.linux.x86_64.so
deny: prototypes/09_strategy/native/third_party/**
```

- 報告書（`docs/codex/reports/`）はいつでも書いてよい。
- Linux 用の `.so` は変えない（Claude が組み立て直して比べる）。

## 2. 変えること（全部で6か所。下の「差分」をそのまま当ててよい）
この仕様書と同じフォルダの **`TASK-006.diff`** に、Claude が作業用の環境で試した差分（変更の一覧）があります。
`git apply docs/codex/tasks/TASK-006.diff` で当ててかまいません（当たらなければ、下の説明どおりに手で直す）。

### 2-1. `battle_core.h`
- `public:` の `find_path(...)` の次に：`const std::vector<int> &regions() const { return region; }`
- `private:` の `std::vector<int64_t> heap;` の次に：
  - `std::vector<int> region;`（マスごとの区域番号。歩けないマスは -1）
  - `void build_regions();`
  - `bool same_region(const Unit &a, const Unit &b) const;`
  - `bool melee_walker(const Unit &u) const;`

### 2-2. `battle_core.cpp`：区域番号を作る
- `build_regions()`：
  - `region` を全部 -1 にする。
  - マスの番号 `i = 0, 1, 2, …` の順に見て、`walk[i] == 1` でまだ番号の無いマスから塗りつぶしを始める。番号は 0 から順に増やす。
  - 塗りつぶしは、待ち行列（`std::vector<int>` を先頭から順に読む）で、`in_nb[0][c * 8 + k]`（k = 0〜7）に入っているマスのうち、歩けて番号の無いマスに同じ番号を付けて行列に足す。
  - **この順番を変えない**（番号の付き方が「同じ種なら同じ結果」に関わるため）。`std::unordered_map` などは使わない。
- `same_region(a, b)`：2体がいるマス（`cidx(pos)`）の区域番号が同じなら真。**どちらかが -1（歩けないマスの上）なら真**（分からないときは今までどおり狙ってよい）。
- `melee_walker(u)`：飛ばず（`!u.fly`）、飛び道具でもない（`!types[u.type].ranged`）なら真。
- `build_regions()` を呼ぶ所：`finish_setup()`・`switch_map()`・`set_cells()` の、`build_edges(...)` の**後**（`in_nb[0]` を使うため）。

### 2-3. `battle_core.cpp`：敵の選び方
- `nearest_enemy()`：候補にする条件に、`(o.fixed || o.fly || !melee_walker(u) || same_region(u, o))` を「かつ」で足す。
  （建物・飛んでいる敵・自分が近接でない場合は今までどおり。近接の歩兵は、違う区域の敵を候補にしない）
- `update_squad()` の CPU の部隊が狙いを選び直す所：`if (ol.fixed && !ol.auto_target) continue;` の次に、
  `if (melee_walker(leader) && !ol.fixed && !ol.fly && !same_region(leader, ol)) continue;   // 歩いて行けない所にいる部隊は選ばない`

### 2-4. `battle_core.cpp`：殴れない高さの敵へは、部隊ごと向かう
`update_unit()` の、`if (!t.ranged) { move_to(u, o.pos, 1.0f); return; }` を次にする：

```cpp
		if (!t.ranged) {
			if (u.fly || std::abs(u.h - o.h) <= rules.melee_max_height_diff) {
				move_to(u, o.pos, 1.0f);
				return;
			}
			// 高さの差が大きくて今は殴れない。真っすぐ向かわず、CPU の部隊なら狙いをその敵の部隊に変えて、
			// 部隊の道探し（階段を通る）に任せる。下の「隊長／隊列」の動きへ進む（return しない）
			if (auto_team[sq.team] && !sq.manual && !sq.hold && o.squad >= 0 && squads[o.squad].alive
					&& (sq.order != ORDER_ATTACK || sq.target_squad != o.squad)) {
				sq.order = ORDER_ATTACK;
				sq.target_squad = o.squad;
				sq.path_tick = -1000;
			}
		}
```

### 2-5. `battle_native.h / .cpp`：Godot から読めるようにする
- `PackedInt32Array get_regions() const;`：`battle.regions()` をそのまま写して返す（マスの番号の順）。
- `PackedInt32Array get_targets() const;`：ユニットごとの今の狙い（`battle.units[i].target`、無ければ -1）を id の順に返す（試験で使う）。
- `_bind_methods()` に `get_regions`・`get_targets` を足す（`get_unit_info` の次）。

### 2-6. コメント
足した関数・変数には、日本語で「何のためか」を1〜2行書く（今あるコードと同じ書き方）。

## 3. 組み立て
- `prototypes/09_strategy/native` で：`scons platform=windows target=template_release use_mingw=yes`
- 注意：PC の `%LOCALAPPDATA%\CodexCpp\godot-cpp-4.5` の土台（`libgodot-cpp...a`）は、前回の途中で止めたため消してある。最初の組み立ては土台から作り直しになり、時間がかかる（30分以上かかることがある）。途中で止めない。

## 4. 確認の手順（全部やって、出力をそのまま報告書に貼る）
`--headless` で動かす。

1. `res://tests/check_climb.gd` → 最後に `回り込みの試験：成功 15、失敗 0`、終了コード 0。途中の `階段あり：[...]` の行も貼る。
2. 今までの照合値が**変わらない**こと（この地図たちは全部歩いてつながっているので、結果は変わらないはず）：
   - `res://tests/check_determinism.gd` → `hash=cb28a9fe94cc8b20` と `同じ種で同じ結果：はい`
   - `res://tests/check_switch.gd` → `hash=cff916ab0a8e1e91` と `同じ種で同じ結果：はい`
   - `res://tests/check_strategy.gd` → `同じ種で同じ結果：はい　hash=dcedb91280542acf`
   - `res://tests/check_structures.gd` → エラーなく最後まで動く
   1文字でも違ったら失敗。直さずに原因の見当を報告書に書いて止める。
3. 攻城戦（城壁がある地図）は結果が変わってよい。`遊ぶ_攻城戦.bat` を起動して最後まで見て、①城壁の上の弓兵の真下で、近接の兵が固まって動かなくなっていないか、②勝敗と、かかった時間、を報告書に書く（画像を1枚 `docs/codex/reports/images/TASK-006/` に）。
4. 範囲の検査：`python tools/check_scope.py --spec docs/codex/tasks/TASK-006_regions.md --base origin/prototypes-02-09` → NG 0 件。
5. `git status` がきれい。

## 5. やってはいけないこと
- `check_climb.gd` を変える。
- `SConstruct`・`native/third_party/` を変える。組み立てに最適化の設定を足す。
- 2 章に書いていない動き（攻撃の強さ、道探しの重さ、敵を探す範囲など）を変える。
- 区域番号の付け方の順番を変える（2-2）。

## 6. 終わったときの状態（チェックリスト）
- [ ] 4 章の 1〜5 が全部できた
- [ ] 報告書：4 章の出力、組み立てのコマンドと最後の20行、MinGW・SCons・godot-cpp の版、攻城戦を見た結果
- [ ] `AGENTS.md` 3 章の「終わり方」どおりに push して、プルリクエストを出した（取り込みはしない）
