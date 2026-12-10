# 戦闘中に指定した部隊だけを撤退させる

起点 `f98991e5`。作業枝 `codex/gimmick-squad-withdrawal`。作業場所 `%TEMP%/vahren-vt-coverage-followup`。

| 項目 | 結果 |
| --- | --- |
| 作者画面 | 「人材の部隊を撤退させる」で時刻と人材IDを指定。台本の開始条件に区域への到着を書くと、退路へ誘導してから撤退させられる。真上・斜めの画面で変更して別名保存し、設定を再読した。 |
| 戦場 | 元の出撃枠にいる部隊の生存者がその場で戦場を離れる。残った部隊の戦闘は続き、陣営の最後の部隊が撤退すれば相手が勝つ。死亡通知を出さず、未発動の攻撃を取り消す。未到着・不在・重複した命令は部隊を変えない。 |
| 帰還 | 生き残った人数を戦果に記録。元の隊長が倒れていても生存兵を数える。撤退部隊は勝利経験を得ず、攻め側なら戦勝後も出撃元に戻る。守備側が敗れたときの退路は従来どおり。全軍の退却による分岐は個別撤退では発火しない。 |
| 保存 | 前後からの再開と、同じ撤退命令の二重発令を確認。実際に撤退した戦闘だけ内部のネイティブ戦闘記録を版17で書き、従来版も読む。 |

![二画面の舟着き場と部隊撤退のトラック](images/2026-12-05_squad-withdrawal.png)

## 手で確かめる

1. 戦略作品編集で `data/strategy/north_ferry_hold/scenario.json` を開いて遊び、「渡し守」を選ぶ。
2. 舟小屋からミオとナギを出撃させる。ナギが見張り台への移動を始めたら、ナギの部隊を選び、南の「舟着き場」へ右クリックで移動を指示する。
3. ナギの撤退後に「保存してタイトルへ」を押し、クイック枠からロード。ミオの戦闘が時間切れになったらEnterで戦略へ戻り、ナギに「部隊が撤退」と出ることを確かめる。
4. 地図の「ギミック」では「先発隊を舟へ戻す」を開く。発生条件は `return battle_person_in_area("nagi", "舟着き場")`。

## 変更範囲

- `gimmick_schema.gd`、`gimmick_runner.gd`、`lua_author_reference.gd` に設定欄、実行、Luaの例を追加。
- `battle_sim.gd` とネイティブ戦闘・保存・Godotの接続を更新。`withdraw_squad` が撤退を適用し、`get_squad_withdrawal` が元の隊長の生存と兵の人数を返す。`battle_person_state()` に生きて撤退した本人の `withdrawn` を追加。すでに倒れた本人は `defeated` のまま。
- `strategy_battle.gd`・`core.gd`・`strategy_main.gd` で帰還と戦果を扱う。「北の渡し場」の見本に3つ目のイベントを追加。
- Windows DLLを更新。既存Linux同梱ライブラリでこのトラックを使うには再ビルドが必要。地図形式は変更なし。

## 組み立て

`scons platform=windows target=template_release use_mingw=yes`。MinGW-w64 GCC 16.2.0、SCons 4.11.1、godot-cpp `27d9dd2`。初回のC++組み立てでは接続側の型名が解決されなかったため、既存と同じ型推論へ直して成功した。

```text
scons: Reading SConscript files ...
Auto-detected 16 CPU cores available for build parallelism. Using 15 cores by default. You can override it with the -j argument.
Building for architecture x86_64 on platform windows
scons: done reading SConscript files.
scons: Building targets ...
godot-cpp の Windows template_release x86_64 ライブラリは作成済み（パスを省略）
Compiling shared core\battle_checkpoint.cpp ...
Linking Shared Library libbattle.windows.x86_64.dll（長い引数とパスを省略）
scons: done building targets.
```

## 試験

| Windows・Godot 4.7.2 | 成功 | 失敗 |
| --- | ---: | ---: |
| 指定部隊の撤退と保存・帰還 | 14 | 0 |
| 撤退の作者画面と通常出撃（1920×1080） | 16 | 0 |
| 既存の時間切れ・護衛到着の作者見本 | 31／13 | 0 |
| 部隊移動・発技、時間指定の増援、時間切れ | 83／16／45 | 0 |
| 既存照合値 | 7 | 0 |

照合値は `cb28a9fe94cc8b20`、`cff916ab0a8e1e91`、`dcedb91280542acf`、`13ab8986ad71cb77`、`82ce807572a4cf71`、`e98d8714e5bed192`、`e451754a4e21329a`。撤退した生存者に死亡記録があるセーブを拒む照合を追加し、最終DLLで新規試験と照合値7本を再確認した。全試験の一括実行は行っていない。範囲検査は OK 19、NG 0。
