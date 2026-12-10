# 護衛が抜け道に着いたら戦闘を終える

起点 `32c34cd0`。作業枝 `codex/gimmick-escort-outcome`。作業場所 `%TEMP%/vahren-vt-coverage-followup`。

| 項目 | 結果 |
| --- | --- |
| 作者画面 | 「戦闘の勝敗を決める」トラックの時刻と攻守を指定できる。Lua関数一覧の例から、名前付きの人材が区域に入った条件を書ける。真上・斜めで編集し、保存後に条件と勝つ側を読み直した。 |
| 本人の判定 | `battle_person_in_area(person_id, area_id)` は生存中の本人のいるマスを見る。欠場、重複、戦闘不能、未登録の区域では偽。 |
| 通常戦闘と再開 | 北の渡し場でナギを指定した抜け道に導き、通常の勝利と戦略での占領を確認。到着直前と、到着してから待ち時間中の保存を復元した。このトラックがある作品では、開始時の攻守と人材・部隊の対応が変わった記録を拒む。 |
| 同じ刻みの決着 | その刻みの通常計算を先に終え、全滅や時間切れで決まっていればその結果を使う。複数の勝敗指定が同じ刻みに来たときは処理順が先の指定を使う。 |

![護衛の条件と勝敗トラックの真上・斜め表示](images/2026-12-05_escort-outcome.png)

## 手で確かめる

1. 戦略作品編集で `data/strategy/north_ferry_hold/scenario.json` を開いて遊び、勢力「渡し守」を選ぶ。
2. 舟小屋からミオとナギを出撃させる。ナギが現れて見張り台へ動き始めたら、ナギの部隊を選び、北にある「抜け道」へ右クリックで移動させる。
3. 到着すると勝利画面が出る。Enterで戦略に戻り、北の渡し場の所属とナギの位置を確かめる。見張り台への命令のまま進める場合は従来の時間切れになる。
4. 地図の「ギミック」にある「抜け道への護衛」を開く。発生条件は `return battle_person_in_area("nagi", "抜け道")`。勝敗のトラックは0秒、攻め側の勝ちに設定してある。

## 変更範囲

- `gimmick_schema.gd` と `tool_gimmick.gd` にトラックの時刻・勝つ側の設定を追加。`lua_author_reference.gd` に開始条件の例を追加。
- `gimmick_trigger.gd`、`gimmick_runner.gd`、`battle_sim.gd` で条件判定と勝敗の通知を行う。
- `native/core/battle_core.{h,cpp}`、`native/godot/battle_native.{h,cpp}` と Windows DLL を更新。新しいネイティブ関数 `resolve_battle(team)` は未決着のときだけ勝者を設定し、既存の決着時と同じく未完了の攻撃を片づける。
- 見本 `north_ferry_hold/assets/ferry.json` に2つ目のイベントを追加。試験は `check_escort_outcome.gd` と `editor_escort_outcome.gd`。既存試験と保存形式は変更なし。
- 既存の Linux バイナリはリポジトリの手順に従い組み立てていない。同梱の既存 Linux ライブラリでこのトラックを使うには再組み立てが必要。Linux での実行は未確認。通常戦闘中の操作は、画面上のボタン、戦闘の移動命令、帰還時のEnterで確認した。

## 組み立て

`scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp `27d9dd2`。

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
godot-cpp の Windows template_release x86_64 ライブラリは作成済み（パスを省略）
Compiling shared core\battle_checkpoint.cpp ...
Compiling shared core\battle_core.cpp ...
Compiling shared godot\battle_native.cpp ...
Compiling shared godot\register_types.cpp ...
Compiling shared godot\sprite_batch.cpp ...
Linking Shared Library libbattle.windows.x86_64.dll（長い引数とパスを省略）
scons: done building targets.
```

## 試験

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 護衛条件・途中保存・勝敗の優先順位 | 15 | 0 |
| 護衛の作者画面と通常出撃（1920×1080） | 14 | 0 |
| 北の渡し場の時間切れと帰還（1920×1080） | 31 | 0 |
| 台本の部隊移動・発技（画面なし／あり） | 83／99 | 0 |
| 戦闘の時間切れ | 45 | 0 |
| 既存の照合値 | 7 | 0 |

照合値は `cb28a9fe94cc8b20`、`cff916ab0a8e1e91`、`dcedb91280542acf`、`13ab8986ad71cb77`、`82ce807572a4cf71`、`e98d8714e5bed192`、`e451754a4e21329a`。C++ と DLL の確定後に7本をまとめて実行。続いてこのトラックを使う作品だけにかかる保存照合を加え、対象の試験を再実行した。全試験の一括実行は行っていない。範囲検査は OK 17、NG 0。
