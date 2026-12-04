# 指名した人材に部隊を追従させる

起点 `6a341467`。作業枝 `codex/gimmick-person-follow`。作業場所 `%TEMP%/vahren-vt-coverage-followup`。

| 項目 | 確認したこと |
| --- | --- |
| 作者画面 | 「人材の部隊を追従させる」と「部隊の追従を解除する」をギミックに追加。操る部隊と追従先を人材IDで指定し、時刻を設定できる。真上と斜めで表示し、相手を変更してから作業地図を保存・再読した。 |
| 動く相手 | 味方・敵を指定できる。本人の移動に合わせて既存の経路探索で行き先を更新し、近づいたら待つ。攻城AIの作戦や射程外の敵への近接追跡で作者の追従が消えない。射程に入った敵とは通常どおり戦う。 |
| 終わり方 | タイムラインの解除、プレイヤーや台本の別の移動命令、本人の戦闘不能・撤退で追従を終える。戦闘不能になった追従先を後任の隊長で置き換えない。 |
| 再開と帰還 | 通常出撃の追従中に保存し、再開して相手が向きを変えると追従先も変わる。予定時刻に追従を解除し、時間切れ後に所属拠点へ帰還した。活動中の追従を含む場合だけネイティブ戦闘記録を版18で書く。 |

![追従と解除を真上・斜めで開いた北の渡し場](images/2026-12-05_person-follow.png)

## 手で確かめる

1. 戦略作品編集で `data/strategy/north_ferry_hold/scenario.json` を開いて遊び、「渡し守」を選ぶ。
2. 舟小屋からミオ・スズ・ナギを出撃させる。北口にナギが到着したらナギを選び、右クリックで移動を指示する。
3. スズが追従している間に「保存してタイトルへ」を使う。再開後にナギの進路を変えるとスズの行き先も変わり、5秒で追従をやめる。
4. 地図の「ギミック」では「渡し守の護衛隊」を開く。区域に着いた後に解除したい場合は別台本を作り、Luaの開始条件に `return battle_person_in_area("nagi", "抜け道")` を指定できる。

## 変更範囲

- `gimmick_schema.gd`、`gimmick_runner.gd`、`lua_author_reference.gd`、`battle_sim.gd` にトラック・実行・関数一覧を追加。
- ネイティブの `order_follow` と `stop_follow` で部隊を操作。`get_following_squads` を `siege_ai.gd` が参照し、追従中の部隊に古い攻城作戦を重ねない。チェックポイントは追従元と追従先の本人を保存する。
- 「北の渡し場」に4つ目のイベントと移動できる護衛役を追加。試験は `check_person_follow.gd` と `editor_person_follow.gd`。Windows DLLを更新し、地図形式は従来どおり。
- Linux同梱ライブラリで追従を使うには再組み立てが必要。追従は既存の経路探索で進む。直線だけで進む命令は別の確認項目。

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
Linking Shared Library libbattle.windows.x86_64.dll（長い引数とパスを省略）
scons: done building targets.
```

## 試験

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 部隊追従・保存・解除・対象消失 | 11 | 0 |
| 追従の作者画面と実戦（1920×1080） | 16 | 0 |
| 既存の移動と発技 | 83 | 0 |
| 既存の個別撤退（計算／画面） | 14／15 | 0 |
| 既存の護衛決着・時間切れと帰還の見本 | 13／31 | 0 |

照合値7本は `cb28a9fe94cc8b20`、`cff916ab0a8e1e91`、`dcedb91280542acf`、`13ab8986ad71cb77`、`82ce807572a4cf71`、`e98d8714e5bed192`、`e451754a4e21329a`。攻城AIの旧作戦と近接の横道が追従を妨げるケースを追加で再現・修正し、最終DLLで新規試験と照合値を再実行した。全試験の一括実行は行っていない。範囲検査は OK 18、NG 0。
