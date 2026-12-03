# 立ち絵に表情と独立した口の形を付ける

## 1. まとめ

「ボーン・動き」で口のパーツに「開く」「丸める」などのPNGを登録する。戦略イベントの立ち絵で「口の形」のキーを置き、表情を変えずに口だけ切り替える。作品を移して開き直し、戦略・通常戦闘中の演出でも同じ絵が出ることを確認した。

![灯守の表情を保ったまま開いた口を編集する](images/mouth-studio.png)

## 2. 決めたこと

- 口だけを差し替える場合は口を独立したパーツにする。表情の差分を適用した後、選んだ口のPNGをそのパーツに重ねる。「基本／解除」を選ぶと、表情や素材で決めた口に戻る。
- 口の形はキーの位置で切り替わる。再生位置を戻しても、同じ時刻に同じ口が出る。キーは作者が音と台詞に合わせて置く。
- 動きの保存時は口のPNGを同梱し、作品の書き出しでは戦略と戦闘地図内の演出が参照する口のPNGも移す。地図JSONだけを渡す場合は、参照する素材も渡す必要がある。
- 作業元 `0fa49aa`、作業場所 `C:/Users/Saito/AppData/Local/Temp/vahren-mouth-cues-dec03`。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 1920×1080で口のPNGを選ぶ・元に戻す・保存・元画像を移動して再読込 | 12 | 0 |
| 1920×1080で口のキーと実画素・戦略と通常戦闘中の演出・作品の移動 | 44 | 0 |
| 既存の表情の編集 | 10 | 0 |
| リグ／演出時間／作品の持ち運び／戦闘の演出 | 21／9／27／24 | 0 |

1. 「ボーン・動き」→「口の形を追加…」で名前を付け、口のパーツで「口の形の PNG を選ぶ…」を押す。
2. 戦略イベントで「立ち絵」の素材を開き、「項目」→「口の形」でキーを置く。
3. 音の始まる所や止まる所に再生位置を合わせ、口を開く・丸める・戻すの順で置く。

## 4. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_cutscene-mouths.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/mouth-studio.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/motion_rig.gd（許可：prototypes/09_strategy/scripts/motion_rig.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_sample.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_sample.gd）
OK  prototypes/09_strategy/scripts/strategy/scenario_assets.gd（許可：prototypes/09_strategy/scripts/strategy/scenario_assets.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_mouths.gd（許可：prototypes/09_strategy/tests/editor_cutscene_mouths.gd）
OK  prototypes/09_strategy/tests/editor_mouth_studio.gd（許可：prototypes/09_strategy/tests/editor_mouth_studio.gd）
結果：OK 11 件、NG 0 件
```
