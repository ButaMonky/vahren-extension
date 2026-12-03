# 演出の音声トラックに波形を表示

## 1. まとめ

演出の「帯」で、音の開始位置、強弱、無音、素材の終わりが分かる。帯を短くするとそこで波形が切れ、長くすると素材が終わった後ろは薄く表示する。タイムラインを前後にドラッグしても同じ位置に波形が残る。OGG・MP3の帯には波形がないことを表示し、従来のプレーヤーで再生できる。

![1920×1080の演出編集。素材の終わり、途中で切った音、波形非対応の音が並ぶ](images/cutscene-waveform.png)

## 2. 決めたことと変更

- cutscene_waveform.gd がPCM 8/16ビットWAVのモノラル・ステレオを読み、左右の最大の強さを最大1,024列にまとめる。1回で最大1,024フレームを読み、編集画面から約1.6msを目安に区切って呼ぶ。長い素材は読み終えた範囲から表示する。
- cutscene_editor.gd が、同じ素材を使う帯の波形を共有する。音声位置を帯の開始から数えて描き、表示幅に合わせた描線を再生位置の変更時にも再利用する。
- 波形は制作画面のデータ。作品の保存形式、戦略と戦闘の音声再生は従来どおり。WAV以外の波形を足す場合は、再生側を保ったまま、編集側でデコード時のピークを取得する方法を検討できる。
- 作業元は `80d985c`、取り込み直前の照合元は `78a9873`。「マップエディターの使い方」にも波形の表示条件を追記した。作業場所は C:/Users/Saito/AppData/Local/Temp/vahren-cutscene-waveform-dec03。

## 3. 確認

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| editor_cutscene_waveform（1920×1080、8/16ビット、逆方向のドラッグ、WAV・MP3実再生） | 18 | 0 |
| check_story_external_audio（既存の外部音声） | 12 | 0 |
| check_battle_cutscene（既存の戦闘演出取り込みと音声） | 24 | 0 |

120秒、48kHz、ステレオ16ビットPCMのWAVを開き、解析の開始直後から再生位置を前後に240回動かした。1920×1080の描画で、移動を指示してから描画が終わるまでの中央値3.77ms、95パーセンタイル4.66ms、最大20.26ms。約0.99秒の計測中に、素材先頭14.30秒分の波形を表示した。Godot 4.7.2 Compatibility、AMD Radeon、VSyncなし。素材全体の読み込み時間とは別の測定。

1. 戦略イベントの「演出」で「音」のトラックを足す。
2. 「素材と時間」でWAVを選び、帯の開始と終了を変える。
3. 波形の山、無音の中央線、素材が終わった後ろの薄い帯を確認する。
4. 再生位置を前後にドラッグし、再生する。

## 4. 範囲検査

```text
OK  docs/codex/reports/2026-12-03_cutscene-waveform.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/cutscene-waveform.png（いつでも可：docs/codex/reports/**）
OK  docs/editor-guide.md（許可：docs/editor-guide.md）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_waveform.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_waveform.gd（許可：prototypes/09_strategy/tests/editor_cutscene_waveform.gd）
結果：OK 6 件、NG 0 件
```
