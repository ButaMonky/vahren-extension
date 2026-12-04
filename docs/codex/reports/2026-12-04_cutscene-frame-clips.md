# コマ送り素材を演出で使う（#540）

起点 `8ff99549683e959256b490c6c4f36721dfde15fa`。作業枝 `codex/cutscene-frame-clips`。

## 作者の操作

1. 「素材」か「物を作る」で登録した連番 PNG または横一列シートを用意する。
2. 演出の「トラックを足す」で「コマ送りの絵」を選ぶ。「素材と時間」から名前で素材を選び、「繰り返す区間」で「全体」か登録した区間を選ぶ。
3. 帯の端で表示時間を調整し、再生線を前後にドラッグする。表示中のコマは素材の秒数で切り替わり、各コマに共通の足元を基準に配置する。横位置などの移動やイージングは既存の項目を使う。
4. 作品を書き出す。受取先では作品に添付した画像と時間・区間を使う。画像を開けない場合は、作品の読込と素材の検査で場面・帯・素材の名前を確認できる。

帯は選んだ時点のコマ時間と区間を持つ。共有の素材台帳で後から時間や区間を変えた場合は、帯で素材を選び直すと反映される。作者の元の画像パスは保存に残し、書き出す作品には必要な PNG を添える。分割した帯は元の開始時刻からコマを数える。

## 試験

Windows、Godot 4.7.2、互換モード。専用画面試験では80・190・470msの3コマ、2〜3番目の区間、足元、横位置のイーズインを使用。タイムラインのドラッグ、190msの境界、470ms経過後の区間の折り返し、一回の取り消し、分割の前後と再読込を確認した。

作品を移設した際には元の台帳と戦場を参照できない場所へ外し、受け取り側を別の `APPDATA`／`LOCALAPPDATA` で起動した。受け取り側のライブラリに同じIDで黄色いPNGを置き、同梱した連番とシートは緑・青の2時点を描くことを戦略イベントと、通常戦闘で発動した取り込み演出の実画素から確認した。同じファイル名の上書きや台帳データの移植は不要。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 専用の再現、実装前 | 3 | 1（帯の種類がなかった） |
| 専用・ヘッドレス | 33 | 0 |
| 専用・作者の実画面 1920×1080 | 26 | 0 |
| 専用・受け取り側の実画面 1920×1080 | 15 | 0 |
| 既存の立ち絵からボーン編集・実画面 | 30 | 0 |
| 既存の戦略演出の評価 | 9 | 0 |
| 既存の戦略演出の通常戦闘への取り込みと持ち運び | 24 | 0 |
| 既存の帯の分割 | 25 | 0 |
| 既存の物のコマ送り | 10 | 0 |

専用試験 `prototypes/09_strategy/tests/editor_cutscene_frame_clip.gd`。通常は単独で実行できる。プロフィールを分ける場合は `VAHREN_CUTSCENE_FRAME_FIXTURE` に TEMP 直下の `vahren-540-relocated-` で始まる新しいフォルダーを指定し、`VAHREN_CUTSCENE_FRAME_PHASE` を制作側は `write`、受け取り側は `read` にする。 `VAHREN_CUTSCENE_FRAME_CAPTURE` を指定すると制作画面をPNGに保存する。ログと今回の画面は `%TEMP%/vahren-540-suite-dec04`。物・ユニットの素材を編集する窓や、Lua・戦闘計算の変更はなし。

## 範囲検査

```text
OK  docs/codex/reports/2026-12-04_cutscene-frame-clips.md（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/battle_cutscene.gd（許可：prototypes/09_strategy/scripts/battle_cutscene.gd）
OK  prototypes/09_strategy/scripts/map_anim_clip.gd（許可：prototypes/09_strategy/scripts/map_anim_clip.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_frame_clip.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_frame_clip.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_assets.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_assets.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_frame_clip.gd（許可：prototypes/09_strategy/tests/editor_cutscene_frame_clip.gd）
結果：OK 9 件、NG 0 件
```
