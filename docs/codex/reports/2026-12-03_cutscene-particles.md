# 演出の粒子と火の粉の見本

## 1. まとめ

戦略イベントの演出に「粒子」トラックを追加した。発生位置・直径・色・不透明度はキーとイージングで変えられる。火の粉が飛んで消える様子は、再生位置を戻しても、同じ時刻に同じ絵が出る。保存して読み返し、戦闘のギミックに取り込んだときも同じ描画を使う。

![水路の街でランタンの火の粉を編集する](images/cutscene-particles-city.png)

## 2. 決めたことと変更

- 発生数は1秒に1～60個、寿命は0.1～4秒。向き・広がり・初速・下向きの加速と、散り方の番号を設定する。最大同時数は1トラック240個。発生位置は一粒ずつ誕生時のキーから取り、色・直径・不透明度は下見の時刻に合わせる。
- `cutscene_sample.gd` の `particle_points(frame)` は時刻から位置と濃さを求める。発生順と散り方の番号は映像だけに使用。戦闘の乱数や判定には触れない。
- `cutscene_canvas.gd` は柔らかい縁の粒を既存のカメラに沿わせて描く。背景・立ち絵より手前、画面の色と字幕より奥になる。帯が場面の途中で終わると粒も消える。粒の画像ファイルは不要。
- `cutscene_editor.gd` の発生設定とキー欄、ガイド、機能対応表を更新。「水路の街」の勝利後に開く「灯のともる街」にランタンの火の粉を追加した。
- 作業開始時は `f09b8d0`、取り込み直前の照合元は `1e99864`。作業場所は `C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-particles-dec03`。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080で制作・逆方向のドラッグ・作品移動・戦略と通常戦闘の粒子の位置と描画色 | 35 | 0 |
| 演出の状態とキー | 9 | 0 |
| 戦闘の演出取り込み | 24 | 0 |
| 演出の外部音声 | 12 | 0 |
| 水路の街の勝利・敗北と物語の進行 | 24 | 0 |
| 戦略（`dcedb91280542acf`） | 合格 | 0 |

1920×1080の描画面で6つの粒子トラックを重ね、同時1,440粒の状態で時間を前後に240回切り替えた。再生位置の変更からそのフレームの描画完了まで、中央値5.01ms、95パーセンタイル7.06ms、最大8.96ms。Windows、Godot 4.7.2 Compatibility、AMD Radeon。計測用の場面は粒子のみで、他の演出や戦闘の処理は加えていない。

1. 戦略イベントの「演出」で「粒子」を選び、「トラックを足す」を押す。
2. 「素材と時間」で数や広がりを変え、再生位置を前後へドラッグする。色や位置を「項目」で選んでキーを置く。
3. 戦闘の地図で「ギミック」→「戦略演出」→「演出を読み込む…」を開き、保存した演出を選ぶ。

## 4. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_cutscene-particles.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/2026-12-03_reference-capability-inventory.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/cutscene-particles-city.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/data/strategy/city_workshop.json（許可：prototypes/09_strategy/data/strategy/city_workshop.json）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_particles.gd（許可：prototypes/09_strategy/tests/editor_cutscene_particles.gd）
結果：OK 9 件、NG 0 件
```
