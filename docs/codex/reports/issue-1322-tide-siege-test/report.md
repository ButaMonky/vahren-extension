# #1322 灯台の終章の通し試験を、今の戦果の数え方に合わせる

- 原因：PR #959（#957）で「元の隊長が倒れたら本人は倒れた扱い」に正しく直ったため、野戦で元の隊長が倒れた部隊（西のサヤ、東の e_line）が野戦の地点でなく街へ下がる。試験の `_prepare_siege` は野戦の地点に残った主力だけを桟橋へ動かしていたため、その部隊が攻城隊から外れて3部隊で負けていた。戦闘の計算（C++）が原因ではなく、環境差でもない。
- 方針（作者の決定）：試験の前提だけを今の決まりに更新する。戦闘計算・データ・合格条件は変えない。
- 修正（tests/check_returning_tide_campaign.gd のみ）：`_prepare_siege` を、桟橋にいない主力を毎ターン core.move で道に沿って1歩ずつ進め（街→野戦の地点→桟橋）、桟橋で core.hire_troops により満員（max_troops）まで補充する形に変更。補助関数 `_next_step` を追加。試験専用に兵数や位置を書き換えない。「主力が桟橋へ集まる」「全員が満員になる」の確認を足した。
- 試験：check_returning_tide_campaign 成功96・失敗0（直す前は60/2）。check_returning_tide_siege_endings 171/0、check_returning_tide_defeat_withdraw 52/0、check_portable_campaign_endings 101/0、check_campaign_result_resume 20/0。
- 残し：最終攻城は兵が1人違うだけで勝敗が変わる釣り合い。余裕を持たせるか（データ調整）は作者の判断として別に扱う。
