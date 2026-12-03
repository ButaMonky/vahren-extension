# 技と演出の機能対応表の初版

調査元は手元にあった『新約迫真戦記―ほのぼの神話』ver0.67の調査用コピーと、ヴァーレントゥーガの同梱資料。配布ZIPは読み取り専用で扱った。独自の機能と見本の設計に利用する。

`script` 以下のDAT 590ファイルを走査し、コメントを除いた行で `func` に現れた値を数えた。この集計は継承、同じ設定の再定義、未使用の設定を解決しておらず、技の種類数や実際の発動回数を表さない。各設定の詳細な挙動にはプレイでの裏付けが必要。

| 観察した設定 | 本作で作る独自の見本と確認方法 | 状態 |
| --- | --- | --- |
| `sword` | 発動時の終点を固定する槍。動く相手に外れ、溜めでは当たらない | 本作のエディターと実戦を確認 |
| `missile`、`speed`、`range`、`homing` | 射程と速度がある追尾弾。対象が動く場合や消失する場合を試す | 本作のエディターと戦闘試験を [#178](https://github.com/ButaMonky/vahren-extension/pull/178) と後続の試験で確認。元作品の細かな障害物の扱いは未確認 |
| `rush`、`rush_interval`、`next`、`next2` | 三連射と着弾後に別の効果を作る技。間隔と発生順を試す | 本作の固定範囲で複数回作用する技と、4弾種の連射を通常戦闘で確認。着弾から別の技を発生させる設定が残る。[PR #184](https://github.com/ButaMonky/vahren-extension/pull/184) [PR #208](https://github.com/ButaMonky/vahren-extension/pull/208) |
| `ray`、`bom` | 通過した敵に順に当たる弾と、固定の円で複数の敵に当たる技 | 本作の貫通弾と範囲技は制作・通常戦闘を確認。飛ぶ時間のない光線も制作と通常戦闘を確認。弾から別の技を発生させる設定は引き続き未確認。[PR #273](https://github.com/ButaMonky/vahren-extension/pull/273)[PR #180](https://github.com/ButaMonky/vahren-extension/pull/180) [PR #188](https://github.com/ButaMonky/vahren-extension/pull/188) |
| `summon` | 味方を呼ぶ技。出現セル、足場、上限、戦闘終了時の扱いを試す | [#181](https://github.com/ButaMonky/vahren-extension/pull/181) で本作のエディター・通常戦闘・戦闘後の集計を確認 |
| `heal` | 射程内で体力を最も失った味方を選んで回復する。最大体力で止める | 本作で設定、対象の優先順、実戦の数値表示を確認。[PR #192](https://github.com/ButaMonky/vahren-extension/pull/192) |
| `status` | 命中で状態を付け、重複と解除を試す | 設定を確認。元作品の詳細な動作は未確認。本作は対応する攻撃技に毒・冷えや作品で作った効果を割り当て、通常戦闘で耐性50%による半減を確認。[既存の効果](https://github.com/ButaMonky/vahren-extension/pull/198) [作品内の効果](2026-12-03_scenario-effects.md) |
| 本作の追加見本 | 外周で跳ね返る弾、近くの敵へ飛び移る連鎖弾、足元に設置して繰り返し当たる技 | 保存と通常戦闘を確認。[PR #200](https://github.com/ButaMonky/vahren-extension/pull/200) [PR #204](https://github.com/ButaMonky/vahren-extension/pull/204) [PR #206](https://github.com/ButaMonky/vahren-extension/pull/206) |
| `charge`、`gun_delay`、`delay` | 溜めの発動・中断、移動しながらの技。再生目盛りと実戦の時刻を照らす | 本作では溜め・硬直と標的消失時の中断を確認。元作品の設定の詳しい意味と、移動しながらの技は未確認。[PR #208](https://github.com/ButaMonky/vahren-extension/pull/208) |

本作の人材に武器・防具・装飾品を割り当て、同じ兵種の別の隊長や配下と比べて、装備した本人だけが補正を受けることを確認した。[初期装備](2026-12-03_scenario-equipment.md)

調査用の `Vahren.exe` に Windows 7 互換モードを設定し、起動と読み込み画面まで確認した。

## 映像制作ツールから取り入れる操作

| 分野 | 参考にした資料 | 本作で確かめる操作 |
| --- | --- | --- |
| Mohoの骨・メッシュ | [公式講座](https://moho.lostmarble.com/blogs/news/learning-moho-from-beginner-to-expert-a-free-course-created-by-the-moho-team-and-chad-troftgruben)、[四隅](https://www.youtube.com/watch?v=TqvUq85FHMg)、[骨に連動する補正](https://www.youtube.com/watch?v=eQGLqROjatU) | 布の一部を固定し、3×3のピンで形を曲げて2本の骨の影響度を調整する。戦略と戦闘の演出、部隊の通常描画で確認。[格子](2026-12-03_motion-mesh-pins.md) [通常戦闘](2026-12-03_battle-mesh-pins.md) [影響度](2026-12-03_motion-mesh-weights.md) |
| ポーズと口の形 | [手先・足先の編集](2026-12-03_motion-ik.md)、[口の形を演出で使う](2026-12-03_cutscene-mouths.md) | 手先から2本の回転キーを作り通常戦闘で確認。目などの表情を保って口を動かし、作品の移動後も戦略と戦闘中の演出で確認 |
| After Effectsの合成 | [合成・描画順](https://helpx.adobe.com/after-effects/desktop/work-with-compositions/precomposing-and-nesting/precomposing-nesting-pre-rendering.html)、[トラックマット](https://helpx.adobe.com/after-effects/using/track-mattes-and-traveling-mattes.html) | 本作では立ち絵が枠の上に重なる表示と、背景・立ち絵を描いてから指定範囲だけ白黒に変える操作を確認。立ち絵の影絵は [#201](https://github.com/ButaMonky/vahren-extension/pull/201) で確認。演出を別の場面へ1本の帯として重ね、元の変更、音、巻き戻し、戦闘での持ち運びを確認。[演出の参照](2026-12-03_cutscene-compositions.md) 立ち絵・演出を四角・楕円・PNGの透明度で切り抜き、位置をキーで変更できる。[演出のマスク](2026-12-03_cutscene-masks.md) 一部を波で揺らし、タイムラインの時刻に合わせて再生する水面の例を確認。[水面のゆがみ](2026-12-03_cutscene-distortion.md) 明るい色を周囲ににじませる発光を足し、水門の灯火を時刻で変えられることを確認。[発光](2026-12-03_cutscene-glow.md) [PR #186](https://github.com/ButaMonky/vahren-extension/pull/186) [PR #191](https://github.com/ButaMonky/vahren-extension/pull/191) |
| 時間操作と描画の負荷 | [After Effectsの時間操作](https://helpx.adobe.com/after-effects/using/time-stretching-time-remapping.html)、[Godotの画面読み取り](https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html)、[粒子](https://docs.godotengine.org/en/stable/classes/class_gpuparticles2d.html) | 既存の帯・キー・コマ表を共用。映像とゲームの判定を同じ時刻で下見し、巻き戻した状態も一致することを別々に確認。1920×1080で連続ドラッグ中の遅いフレームを測る |

「粒子」トラックを、見本「灯のともる街」のランタンに使用。放出中の粒は秒を戻しても同じ位置に戻る。戦略・戦闘で同じ演出を使える。[試験と計測](2026-12-03_cutscene-particles.md)

対応表の設定名は機能を調べる手掛かりで、本作のデータ形式は個別に決める。

## 制作から試遊までの確認記録

| 対象 | 作った後に確認した経路 | 残る確認 |
| --- | --- | --- |
| 技の粒子 | 光線・追尾・貫通・跳弾・連鎖の発射と命中、地面に残る技の設置と命中、召喚の詠唱と出現を設定して実戦で表示。プリセット未登録の別環境、外れや中断、複数の相手や術者も確認。[光線 #347](https://github.com/ButaMonky/vahren-extension/pull/347) [飛び道具 #357](https://github.com/ButaMonky/vahren-extension/pull/357) [地面 #363](https://github.com/ButaMonky/vahren-extension/pull/363) [召喚 #365](https://github.com/ButaMonky/vahren-extension/pull/365) | 槍の構えと命中、範囲技の発動と命中、持ち運んだ画像粒子も通常戦闘で確認。[槍 #372](https://github.com/ButaMonky/vahren-extension/pull/372) [範囲 #381](https://github.com/ButaMonky/vahren-extension/pull/381) [画像粒子 #393](2026-12-04_issue-259-particle-images.md) |
| 空の戦場から作る木橋 | 水路、区域、攻守の配置、崩落の2段階の判定を画面から作り、真上・斜めで巻き戻して通常戦闘で条件発動を確認。試戦では足場上19人で発動0回、20人で1回。[#340](https://github.com/ButaMonky/vahren-extension/pull/340) [#342](https://github.com/ButaMonky/vahren-extension/pull/342) | 空から作った試作戦場の戦闘は時間切れ。勝利と章の確認は既存の街を使った別試験。[#335](https://github.com/ButaMonky/vahren-extension/pull/335) |
| ギミックの自作画像を渡す | 送り手のライブラリがないプロジェクトへゲーム用地図と戦略作品を別々に移し、真上・斜め、コマの順を変えた後の通常戦闘、再出力と戦闘中の地図切替でコマ・色・足元を確認。[#349](https://github.com/ButaMonky/vahren-extension/pull/349) | 自作の別素材でも同じ経路を通せるよう、専用試験を維持する。 |
| ボーンの接地と姿勢 | 接地のキーと前後コマ、左右の骨を組にして姿勢を写す操作、名前を付けた姿勢を別の動きへ貼る操作を確認。Undoと再読込を含む。[接地 #332](https://github.com/ButaMonky/vahren-extension/pull/332) [前後コマ #346](https://github.com/ButaMonky/vahren-extension/pull/346) [左右 #354](https://github.com/ButaMonky/vahren-extension/pull/354) [姿勢 #355](https://github.com/ButaMonky/vahren-extension/pull/355) | 名前を付けた姿勢を別の骨組みに移す機能。[Issue #246](https://github.com/ButaMonky/vahren-extension/issues/246) |
| 絵に合わせたメッシュ | 頂点と面を編集して持ち運び、戦略・戦闘の演出と通常戦闘を確認。Windows版の実画面で4方向、半透明の共有辺、地形の遮蔽を比較。[#362](https://github.com/ButaMonky/vahren-extension/pull/362) | 骨の重みを筆で配る編集。[Issue #243](https://github.com/ButaMonky/vahren-extension/issues/243) |
| 演出のキーと音 | 効果音・立ち絵・文字のキーと帯の編集、下見の消音と単独試聴、台詞中に音楽を下げる設定を確認。演出の音量は通常戦略・通常戦闘で確認。[キー #367](https://github.com/ButaMonky/vahren-extension/pull/367) [下見 #356](https://github.com/ButaMonky/vahren-extension/pull/356) [音量 #360](https://github.com/ButaMonky/vahren-extension/pull/360) | 音の左右の位置を時刻で変え、移した作品の通常戦略と通常戦闘で確認。[音の位置](2026-12-04_issue-287-cutscene-audio-pan.md) |
| 戦略作品の移動と二勢力 | 別フォルダーに出力した作品で二勢力それぞれの勝敗を通し、出撃前・戦闘結果からの保存再開と四つの結末を確認。[移した作品の試験](2026-12-03_portable-campaign-endings.md) | 戦闘途中からの通常ロードは [Issue #442](https://github.com/ButaMonky/vahren-extension/issues/442) で追跡する。 |
| 槍の踏み込み | 固定した狙いへの地上移動、段差・閉門・対象消失による中断。画面の下見、実戦と照合値7本を確認。[#392](2026-12-04_issue-388-lunge-strike.md) | 飛行する使い手はその場から突く。 |
| 演出の小窓とマスク | 回転・移動・拡大縮小する入れ子を別環境に渡し、戦略と戦闘で再生。窓と一緒に動くマスクを確認。[#385](2026-12-04_TASK-283.md) | 複数の動画に相当する完成見本は引き続き制作中。 |
| 拠点と道の編集履歴 | 実画面で拠点のドラッグ、削除時に消える道の復元、開始拠点を参照する人材の保護を確認。[#390](2026-12-04_issue-389-strategy-map-history.md) | 地図構造を対象とする履歴。 |
| 勝敗別の演出と次章 | 同じ自作作品で戦闘の勝利・敗北からそれぞれの自作演出を再生し、別環境で保存から再開して次の章を確認。[#383](https://github.com/ButaMonky/vahren-extension/pull/383) | 作品の全勢力・全章を通す完成確認が残る。 |

### 12月4日の制作と通常プレイの確認

製品の基準は `b4ec0ad`。各試験は下の経路に対応する。一本の完成作品として全機能・全勢力・全章を通す受入は引き続き行う。

| 経路 | 確認できたこと | 残る確認 |
| --- | --- | --- |
| 葦殻の動き | 自作の手前・奥、10本の骨、4秒の待機を作者画面でシーク。元素材を外した別環境の通常戦略演出と通常戦闘で2周期以上を確認。専用29件。[報告書](2026-12-04_issue-408-marsh-guardian-loop.md) | 動きに連動する複数の場面を一作品に通す。 |
| カメラと音 | 固定した下見で注目点と画角を編集し、別環境の通常戦略・戦闘で人物と門への寄り、逆シーク、字幕・揺れ・音を確認。音は通常の再生で左右の周波数成分も測った。[カメラ](2026-12-04_issue-251-cutscene-camera-path.md) [音](2026-12-04_issue-287-cutscene-audio-pan.md) | 動くカメラと発光を重ねたときの負荷。[Issue #232](https://github.com/ButaMonky/vahren-extension/issues/232) |
| 粒子を選ぶ | 火の粉・水しぶき・命中・強化を用途で探し、一回とループを下見。個人設定として保存し、別環境の通常戦闘で新旧の粒子の画素を確認。作者30件、通常戦闘6件。[報告書](2026-12-04_issue-425-particle-preset-browser.md) | 粒子を画面・カメラ・戦場に固定する指定と、戦場の壁や高低差で隠す処理。[固定 #262](https://github.com/ButaMonky/vahren-extension/issues/262) [遮蔽 #292](https://github.com/ButaMonky/vahren-extension/issues/292) |
| 灯が呼ぶ水門 | 移設した一つの作品から灯守隊と見張り隊を選べる。見張り隊は通常野戦の勝敗から別々の結末へ進み、出撃待ち・結果・結末後にタイトルのロードを確認。作者が編集して再書き出しした作品でも、旧F5から背景・立ち絵・戦場・領有・経験値・章を復元した。[港の別勢力](2026-12-04_issue-417-harbor-east-campaign.md) [移設セーブ](2026-12-04_issue-431-portable-play-save-assets.md) [取り込み後の再確認](https://github.com/ButaMonky/vahren-extension/issues/417#issuecomment-7391145748) | 識別子のない旧形式を移すときは、保存時と同じ書き出し版が必要。 |
| 戦闘の途中の復元 | 通常戦闘のF5から、別プロフィールのタイトルで崩れた橋・洪水・移動中の部隊・追尾弾・予約を復元。決着後に領地と経験値が一度だけ反映された。[洪水](2026-12-04_issue-432-checkpoint-flood.md) [タイトルから再開](2026-12-04_issue-442-active-battle-save.md) | 大きい地図は初期照合を短縮し、初回保存の時間が増えた。512×512は背景・深度の表示確認が残る。[計測](2026-12-04_issue-453-checkpoint-startup.md) [描画の調査 #458](https://github.com/ButaMonky/vahren-extension/issues/458) |
| 戦闘中の地図切替 | 拠点で切替先と経過秒を指定し、初期地図・切替先・演出を同梱して移設。通常出撃、切替後のF5、同じ時刻・戦場・カメラでの再開、決着を実画面38件で確認。[切替の内部復元](2026-12-04_issue-432-checkpoint-after-switch.md) [拠点での設定](2026-12-04_issue-456-author-battle-map-switch.md) | 耐久建物を持ち越す切替の途中保存は拒否する。切替後に保存してから作品を再移設する経路は、この試験では未確認。[Issue #462](https://github.com/ButaMonky/vahren-extension/issues/462) |
| 字幕と立ち絵の合成 | 話者・行幅・文字送りの編集と逆シークを実画面41件で確認。通常・加算・乗算・スクリーンとマスクを組み合わせ、編集下見と移設先の通常戦闘・戦略の画素を比較。合成の実画面試験は別に41件。[字幕 PR #454](https://github.com/ButaMonky/vahren-extension/pull/454) [合成](2026-12-04_issue-254-cutscene-layer-blend.md) | 粒子の合成と、多数の特殊合成の同時使用時の描画時間。[Issue #294](https://github.com/ButaMonky/vahren-extension/issues/294) |
| 素材の編集履歴 | 同名の素材、検索、別の世界を含む画面で、連番FPS・物・地形タイルの設定をCtrl+Z/Y。地図の履歴を別に使い、保存と再読込を確認。専用27件、既存209件。[報告書](2026-12-04_issue-451-asset-shelf-history.md) | 素材そのものの追加・削除の取り消しと、人材・技を適用する画面の履歴。 |
| 二画面の検査と描画 | 地図検査から真上と斜めで同じ場所を表示し、警告に対応する物を選ぶ。1920×1080、配置物3,000個の比較で、ドラッグから次の描画通知までの95%点は真上139.85→24.93 ms、斜め59.57→25.28 ms。[検査](2026-12-04_issue-419-map-check-split-focus.md) [描画](2026-12-04_issue-430-editor-split-object-pan.md) | 拡大して一部だけ表示する、より大きな地図での負荷。 |

戦闘中の再開・字幕・合成・素材の履歴は e81a647 までの取り込みを反映した。地図切替と初期照合の変更を合わせ、別プロフィールの画面試験38件と、旧来の地図切替・戦略・動き方の照合値3本を確認した。公式照合値7本は初期照合の変更時に一致した。作品全体を通す確認は、表の各経路とは別に続ける。

### 12月4日の追加確認

取り込み後の製品の基準は 1acb5f7。以前の確認結果を残し、下の表で後続の経路と未確認部分を示す。

| 経路 | 確認した内容 | 残る確認 |
| --- | --- | --- |
| 地形別の移動 | 地上部隊は標準の水を半速で渡り、飛行は減速しない。水上歩行は個別の設定を使う。従来の試験では通行不可の水を明示し、照合値7本も維持した。[移動の報告](2026-12-04_issue-427-water-movement.md) | 参照作品の移動表にあった助走と地形の関係は設計の参考。どんな地形で発動を許すかは技の設定として検討する。 |
| 戦場と耐久建物 | 制作画面で指定した戦場に切り替わると、旧地図の門・耐久建物が退役し、新地図の門を配置する。通常戦闘の保存再開で閉鎖と耐久を復元。Windowsの制作から再開まで39件、照合値7本一致。[耐久建物の切替](2026-12-04_issue-462-durable-map-switch.md) | Linux同梱ライブラリの更新と、切替後の保存を別環境へ再移設する検証。[Linux #475](https://github.com/ButaMonky/vahren-extension/issues/475) |
| 画面で作る人材と技 | 人材は未適用の入力を選択変更・終了前に確認する。技は一覧・下見・設定で作り、発射点のドラッグ、複製、使用中の削除を確認。人材16件、技15件の専用実画面に加えてそれぞれ回帰試験を実施。[人材](2026-12-04_issue-507-person-pending-draft.md) [技](2026-12-04_issue-495-combat-skill-workspace.md) | 人材・技ごとの入力履歴、着弾から別の技を生む経路。 |
| 演出の時間と粒子 | 帯の移動と開始・終了の調整を履歴に保存。粒子を画面・演出カメラ・戦場の地点に固定し、子の粒を発生・消滅から出す。実画面でシーク、両視点の下見、保存後に別の場所から通常戦闘を起動した。[帯](2026-12-04_issue-492-cutscene-timeline-pointer.md) [座標](2026-12-04_issue-262-particle-spaces.md) [子粒子](2026-12-04_issue-261-particle-followups.md) | 子が戦場座標を継承する確認は計算試験。城壁の遮蔽は未確認。子粒子は映像の効果で、戦闘の別技を発生させる機能とは経路が異なる。[遮蔽 #292](https://github.com/ButaMonky/vahren-extension/issues/292) |
| 物の配置と大地図 | 自動の木の一部を手置きへ変え、地形の塗り直しと再読込で保持。512×512の通常戦闘は遠端で奥行きを確認し、大小3往復の初回描画が揃った。[物の選択](2026-12-04_issue-479-promote-auto-objects.md) [512の描画](2026-12-04_issue-458-large-battle-render-target.md) | 同じ機械で初回表示9.665秒。画面が次の描画範囲に移るパンの95%点は638.97ms。[高速化 #521](https://github.com/ButaMonky/vahren-extension/issues/521) |
| コマ送り素材 | 画像、コマの個別時間、名前付き区間を持つ素材は、地図上の物のループで使える。演出のコマ表は項目値を編集し、ギミックのコマ表は絵の順を編集する。[調査](2026-12-04_issue-488-animation-timeline-unification.md) | 同じコマ送り素材を画面から編集し、物と演出で利用する経路。保存・再読込と別環境の通常戦闘まで確かめる。[共通編集 #512](https://github.com/ButaMonky/vahren-extension/issues/512) |
| 独自の野戦・攻城 | タイトルから「潮を越えて、石の砦へ」を開き、両勢力を選べる。野戦から攻城、敗れて帰還する分岐と保存・再開を個別に確認した。[タイトル](2026-12-04_issue-474-harbor-title-entry.md) [野戦と攻城](2026-12-04_issue-465-harbor-field-and-siege.md) [敗北](2026-12-04_issue-471-harbor-defeat-routes.md) | 全登場人物の技・演出まで含め、一つの作品を別環境・全勢力で全章確かめる受入は継続。 |

同じ 1acb5f7 に含まれる Windows 用の戦闘ライブラリで、以下の受入を別の作業コピーからヘッドレスで再実行した。

| 試験 | 成功 | 失敗 |
| --- | --: | --: |
| 通常タイトルと二勢力の開始 | 8 | 0 |
| 野戦から攻城、保存して再開 | 9 | 0 |
| 潮原と石砦の敗北ルート | 12 | 0 |
| 空の作品から通常の合戦と結末 | 62 | 0 |

4本で91件成功。実画面は上の各報告書で確認しており、この再実行で新しい画面や操作時間は測っていない。
