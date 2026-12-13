# #1689 原作式の技 段階4：弾の見た目（絵で描く）

仕様書：docs/codex/tasks/CLASSIC-SKILL.md §3 段階4「見た目」（親 #1491、動きの型 #1495 の後）。ブランチ `claude-duet/1689-classic-shot-looks`（prototypes-02-09 の 8d8873b3 から）。C++ は変えていない。

## 作ったもの
- `scripts/classic_shot_looks.gd`（新規）：戦闘画面と技のエディターの再生が同じ決まりで描くための部品。
  - 部品の欄を描く形（style）にする：image・anime・anime_interval・bright・color・rotate・d360・wave_rotate・alpha_butt・alpha_tip・flash・flash_image・shake・ground。
  - 弾の「突き合わせ」：C++ の弾の並び（`get_classic_shots`）には弾の名札が無いので、前の刻みと今の刻みを「同じ部品・同じ撃ち手・進み方から見て近い」で同じ弾とみなし、弾ごとの経過時間・進んだ向き・出た弾・消えた弾を出す。
  - 絵（PNG）を1回だけ読んでおく。読めない絵は警告を1回出し、今までの光の線で描く。
- `scripts/battle_view.gd`（原作式の弾の描き方の所だけ）：原作式の弾の層を `ClassicShotLayer` に替えた（今までは仮の光の線 `StraightBoltLayer`）。
  - 高さ・不透明度・向きは C++ の値（#1495 の `get_classic_shot_looks`：[高さ px, 不透明度 0〜255, 動きの型, drop の傾き]、`get_classic_shots` の向き）をそのまま使う。浮いた弾には地面に影を描く。
  - 描く順の違うものを4つの子に分けた：ふつう・加算（bright）・地面（ground。背景の上、ユニットの下）・地面の加算。加算は「光を足す描き方」（明るい所はより明るくなる）。
  - shake：揺れる部品の弾が出た時に、カメラの offset（画面のずらし）に揺れを足す。天気の雷の揺れなど、ほかの所が書いた値は残してその上に足し、収まったら自分の分を戻す。一時停止中は揺れを動かさない。
  - flash・flash_image：光る部品の弾が消えた所を、加算で少しの間光らせる（flash_image があればその絵）。
  - 射線（ray、§2.11 で「描き方は #1689 の側」とされていた所）：色があり、force_ray か撃った人が人の操作する側（`auto_teams` が切）のとき、出た所から弾まで線を引く。
- `scripts/strategy/classic_skill_playback.gd`：再生の記録に、刻みごとの見た目の値・射線・弾ごとの経過と向き・揺れ・光を足した。刻みの位置を動かしても同じ絵になるよう、記録を作る時に前もって数える。
- `scripts/strategy/classic_skill_playback_view.gd`：再生の小さな戦場に、同じ決まりで絵を描く（コマ送り・色・回転・透明度の傾き・高さと影・加算・光・揺れ・射線）。絵の無い部品は今までどおり部品ごとの色の四角。
  - この絵のファイルは Issue の「触るファイル」に名前が無いが、再生の絵を描いているのはこのファイルなので触った。
- 新しい試験：`tests/check_classic_shot_looks.gd`（画面なし）、`tests/editor_classic_shot_looks.gd`（画面あり。戦闘画面と再生）。絵は試験の中で作る小さな自作の絵（4コマの帯・光）だけ。

## 仮に決めたこと（原作の描き方をまだ確かめていない。どれも `classic_shot_looks.gd` の定数・関数1つで変えられる）
- image・flash_image は PNG のパス（res://・user://・絶対パス）。名前だけ（原作の `image = bolt` のような書き方）や読めないパスは光の線で描く。
- anime：絵を横に anime 枚に分けた1枚ずつを、anime_interval コマ（原作のコマ＝1秒100コマ）ごとに送る。最後の後は最初に戻る。
- rotate：数なら原作の1コマに回す角度（度）。`on` なら飛ぶ向きに回す（d360 と同じ）。絵は右向き（→）が前の向きとして描く。
- alpha_butt・alpha_tip：絵の左端（根元）から右端（先）へ不透明度を変える（0〜255）。片方だけ書いたら、もう片方は 255。
- color：「赤,緑,青」（0〜255）を絵に掛ける。読めない色は白（色を変えない）。
- flash：0 以外（または flash_image がある）なら、弾が消えた所を 0.25 秒光らせる。数の意味は未確認なので使っていない。当たって消えた時だけでなく、射程・時間で消えた時も光る（C++ の当たりの知らせには部品の番号が無いため）。
- shake：数なら揺れの幅（px、上限 32）、`on` なら 4px。弾が出た時に揺れ始め、0.3 秒で収まる。
- ground：ユニットの下（背景のすぐ上）に描く。地形の手前の坂に隠れる描き方まではしていない。
- 高さの px は画面の px のまま上へずらす。ground でない弾は今までの光の線と同じく、地面から 9px 上（ユニットの胸の辺り）を基準にする。drop は drop_degree だけ真上から傾けた所から落ちてくるように描く。
- wave_rotate：C++ は波のずれた向きを返さないので、前の刻みから進んだ向きに絵を回す。

## まだのこと・気づいたこと
- **同じ技を2人目以降が持ったときの絵**：表示は、戦闘が登録した「技ID#部品名 → 部品の番号」の表（battle_sim.gd の `_classic_ref_index`）から部品の欄を引いている。この表は同じ名前の1回目の番号しか覚えないので、同じ技を2つ目の兵種（2人目の隊長など）にも登録すると、その弾は光の線のまま。Lua の `shot{...}` で作った部品も同じ。
  - 直し方の案：battle_sim.gd の `_register_classic_skill` で「部品の番号 → 部品の欄」を残す（6行ほど）。表示の側は `sim.classic_part_looks`（番号 → 欄の配列）があればそれを先に使うように作ってあるので、足せばすぐ効く。battle_sim.gd はこの作業では触らない約束だったので入れていない。
- 作品フォルダーの中の絵（`./名前.png` のような作品からの相対パス）と、作品を書き出す時の絵の持ち出しはまだ。素材の一覧（scenario_assets.gd）に原作式の技の絵を足す作業が要る。
- 光の弾が消えずにユニットが止まる不具合（#1800）は別の担当。この変更の弾の層は、C++ の弾の並びが空になれば何も描かない（今までの層と同じ）ので、原因はこちらの描き方ではないと思われる（調べてはいない）。
- 仕様書 §2.10 の「まだ入れていないもの：rotate の絵の向き（#1689 の描き方の側）」と §2.11 の射線の描き方は、この変更で入れた。仕様書は直していない。

## 確かめたこと
| 試験 | 結果 |
|---|---|
| `tests/check_classic_shot_looks.gd`（新規） | 44 成功・0 失敗 |
| `tests/editor_classic_shot_looks.gd`（新規、xvfb） | 15 成功・0 失敗 |
| 原作式の技の試験（afterdeath 11、afterhit 11、cancel 12、heal 7、lua 62、missile 20、motion 13、ray 12、skill 157、sound 11、special 8、status 21、summon 15、wave 12、yorozu 11） | すべて失敗 0 |
| 技のエディター（editor_classic_skill 7、editor_classic_skill_tree 55） | すべて失敗 0 |
| 弾の画面（check_issue_1787_battle_view_smalls 28、editor_piercing_battle_view 6、editor_ally_heal_battle_view 6、editor_summon_battle_view 5、editor_area_pulse_battle_view 6） | すべて失敗 0 |
| 弾の計算（piercing 13、homing 18、chain 15、ricochet 17） | すべて失敗 0 |
| check_strategy の照合値 | `9d4e0516a15f36f1`（変わらない） |
| check_determinism | `CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20`（変わらない） |

- 戦闘画面と再生の絵を画像に保存して目で見た（`VAHREN_CLASSIC_LOOKS_CAPTURE=保存先.png`）：絵が飛ぶ向きに回り、根元から先へ透明度が変わり、加算で光り、射線が出る。
- gdlint：新しいファイルは問題なし。battle_view.gd は前からある 11 件だけ（増えていない）。
- C++・SConstruct・照合値・保存の版は変えていない。
