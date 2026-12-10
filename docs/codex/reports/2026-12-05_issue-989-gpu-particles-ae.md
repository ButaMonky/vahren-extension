# #989 GPU の粒を AE（Trapcode Particular）の項目にそろえる

担当：Claude　ブランチ：claude/gpu-particles-ae（#987 の上に積む）
調査：Projects の `claude/ae-particles-research.md`（Particular・CC Particle World・Particle Playground の項目の一覧と、再現の計画）。

## 足したもの（Particular の呼び名 → 保存の名前）
- **発生**：Emitter Behavior → `behavior`（continuous／explode）、Particles/sec → `rate` と `rate_keys`（キーで変わる）、Emitter Type → `emitter.kind`（point・box・ellipse・line・grid・image）、Direction → `direction`（uniform・directional・bidirectional・disc・outwards・inwards）、Direction Spread → `spread`、Velocity・Velocity Random・Velocity Distribution、Velocity from Emitter Motion → `velocity_from_motion`（発生源の道筋 `position_keys` の速さを引き継ぐ）、Velocity over Life → `velocity_over_life`、Periodicity Random、Random Seed。
- **粒**：Life・Life Random、Particle Type → `shape`（square・circle・sphere（ぼけた丸）・glow（光る丸）・star・sprite（絵））、Feather、Glow（大きさ・濃さ）、Size・Size Random・Size over Life、Aspect Ratio、Opacity・Opacity Random・Opacity over Life、Rotation・Random Rotation・Spin（ばらつき・寿命の曲線）、Set Color → `color_mode`（start・over_life・random_gradient・source_over_life）、Color Random、Blend Mode → `blend`（0＝ふつう〜100＝加算）と `blend_over_life`（寿命で切り替え）、動きのぶれ `stretch`。
- **環境の力**：Gravity、Air Resistance → `air_resistance`、Wind（向きと強さ）、Drift → `drift_x/y`、Air Turbulence → `turbulence`（position・spin・scale・complexity・octave_multiplier・octave_scale・evolution_speed・evolution_offset・offset・move_with_wind）。
- **ずらし**：Turbulence Field → `field`（amount・scale・evolution_speed・affect_size・affect_opacity）、Spherical Field → `spheres`（2 つまで、押す・吸う）と `sphere_feather`。
- **物理**：床 `floor`（bounce・slide・stick・kill、跳ねる強さ・ばらつき・摩擦）。重力だけなら式で解けるので、時刻を戻しても同じ。

## しくみの変更
- 寿命の曲線とグラデーションは、横 64 × 縦 8 の小さな表（画像）にして GPU へ渡す。
- 生まれた場所は別の表（粒の番号で読む）に入れる。複数描画の位置に入れると、シェーダーの後で足されるため、床や球の場と比べられなかった。
- 重ね方は「掛け合わせ済みの濃さ」で描く。これで、ふつうと加算を粒ごと・寿命ごとに混ぜられる。
- 描く範囲を広く取る（自動だと全部が原点にあるとみなされ、発生源が画面の外にあると消えていた）。

## 確かめたこと
- `tests/cutscene_gpu_particles.gd`：成功 33、失敗 0（寿命の曲線・加算・外向き・床で跳ねる／消える・球の場・空気の乱れ（同じ時刻なら同じ形）・発生数のキー・発生源の動き・形）。
- 見本（`tests/cutscene_gpu_particles_demo.gd`）：![火花・雪・魔法の輪・爆発](images/2026-12-05_gpu-particles-ae.gif)

## まだのもの（計画の続き）
- 地図で性質を変える（発生の時刻・大きさ・色・乱流の強さを絵で）、子の粒（尾・跳ねた時・消える時）、壁、Meander、動きのぶれ（重ね描き）、型（プリセット）、演出エディターの帯。
- Screen・Lighten の重ね方（今はふつうと加算と、その間）。
