# #643 「返し潮の灯台」攻城地図

作業場所 C:/Users/Saito/AppData/Local/Temp/vahren-tide-keep-siege。起点 fc1a8dc、枝 codex/tide-keep-siege。

| 項目 | 結果 |
|---|---|
| 海上の城 | 70×46マス。両側から石桟橋で中央の島へ入る。この地図の深い沖だけは歩兵の通行不可 |
| 両勢力の配置 | 攻め側の方角ごとに別の桟橋。守り側は中庭。双方、既存の耐久700の門を使う |
| 通行と地図検査 | 両方の城壁に階段をつないだ。指摘0件。地形・高さ・配置区域は保存と再読込で一致 |
| 戦闘 | 人材と技は #692 の作品データ。各4部隊32体でラズとムロの2部隊を攻める。CPUが近い門を破壊し、隊長が中庭に入って攻め側が勝つ |
| 画面 | 1920×1080の通常戦闘シーンで、西／東どちらからも出現位置・桟橋・城の表示を確認 |

| 出撃 | 門の破損 | 中庭への進入 | 決着 |
|---|---:|---:|---:|
| 西 | 464刻み | 494刻み | 2221刻み、攻め勝利 |
| 東 | 456刻み | 570刻み | 1761刻み、攻め勝利 |

専用試験は成功20、失敗0。種は643。初回は西からの攻め手が入城後に敗れた。守備の初期配置を中央からやや東へ寄せ、持ち場を守る設定にして、西からも部隊を展開できるようにした。地図の形式と製品スクリプトに変更はない。

- 地図エディターで「返し潮の灯台：灯台城」を開く。
- 区域・配置で西と東の攻め口、中庭の守備を確かめる。
- 専用試験を実行して両方の門の破損と勝敗を見る。戦略のシナリオは #643 で結ぶ。

[西の石桟橋](images/tide-keep-west.png) ／ [東の石桟橋](images/tide-keep-east.png)

浮上イベント、同じ作品での章の継続・敗北・撤退・時間切れ、別環境での通し試験はこの地図の試験に含まれない。

```scope
allow: prototypes/09_strategy/data/maps/siege_tide_keep.json
allow: prototypes/09_strategy/tests/check_tide_keep_siege.gd
allow: docs/codex/reports/images/tide-keep-west.png
allow: docs/codex/reports/images/tide-keep-east.png
allow: docs/codex/reports/2026-12-04_ISSUE-643-tide-keep.md
```
