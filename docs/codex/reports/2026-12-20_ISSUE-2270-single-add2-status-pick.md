# #2270 原作由来の単独 add2 候補抽選

対象 #2270 comment-7883411955／#228 comment-7883412307、別仕様 ISSUE-2270-single-add2-status-pick.md。開始 3108e489、GitHubの配備データや作者PCの現用品は更新しない。原作命令区間18/18の観測は研究 #176。

- 確率と既存0/1を変えず、厳密bool trueの互換部品・生の有効候補1件・直接addやadd_allなしの条件だけ、確率通過後に候補用の乱数を1回使う。ターゲットは唯一の候補。既存Native入力0/1と従来の丸めを維持し、別の印でのみ既存内部整数を2とする。保存版・書込項目・回復・召喚を変更しない。
- Windows Godot 4.7.2、素材なし固定seed。同じ初弾6点・初回HP99961で、追加抽選により初回の麻痺値35→−81、次HP99941→99938。現行は当該印を無視する。GDSだけ反映した既存DLLではGDSの照合が成功し、Native実動と直接ランタイム境界の2点が赤。
- Native 0/1/範囲外2、誤型、未知混入、複数や直接add、add_all、回復/召喚・能力、無印、1%不通過と次のHPを対照。
- 正式SConsは独立SDKを使い python -m SCons platform=windows target=template_release use_mingw=yes。MinGW-w64 16.2.0／SCons 4.11.1／godot-cpp 27d9dd23。DLLは追跡に含めない。

隔離実ビルド: 既存godot-cppアーカイブを読取参照し、全42ソースを同じMinGW・-O2・-fno-fast-math・-ffp-contract=offでコンパイル、Windows x64 DLLへリンク。出力末尾は terrain_native.cpp、sprite_batch.cpp コンパイル後 LINK 0。SHA256 99F7E2D0254F02E7E728D193240EDBD4B2FE7F34819A811CE165C0165C91CF5F。このDLLで専用52・既存回復7・状態29・命中後16・未知診断46＝150/150、全終了0。正式SConsの複製SDKビルドは実行中、CI・公開Draft・本線反映は未実施。

SCons別隔離再確認: 未変更のgodot-cpp構成から既定SConsがコンパイルした1022 SDKオブジェクトを、MinGW ar の応答ファイルで別TEMPに一括アーカイブ（1022メンバー確認）。Windows既定の1メンバーずつのアーカイブ再書込みを待たず、未変更のゲームSConstructを python -m SCons platform=windows target=template_release use_mingw=yes build_library=no で実行し、そのSDKを静的リンク。ログ末尾は各ゲームソースをコンパイル→g++ -Wl,--no-undefined ... Linking Shared Library → scons: done building targets。DLL SHA256 A2B786FA6EDB4E4DDFCA2F9889A5C10713118F48BBB92CECAE1D31B2DA00339B。同DLLの専用52・回復7・状態29・命中後16・未知診断46＝150/150、全終了0。通常同期した本線6d805d3aから見ても、当該Native・試験・実DLLの依存ファイルに差分なし。並行で実行した既定コマンドのSDKアーカイブ待ちの結果とは区別する。配備4stageは未変換なので、現用作品には未反映。

- Independent review found that the old name filter erased extra empty slots before validating the opt-in. A trailing comma, a leading comma, a whitespace-only extra slot and an array empty slot now retain the unmarked path. The proper array singleton still opts in. The marked malformed input matches its unmarked combat trace (shot, HP and status); the dedicated run passed 58/58 using the unchanged SCons-linked DLL. This is fail-safe input handling, not a new claim about the original DAT lexer.
