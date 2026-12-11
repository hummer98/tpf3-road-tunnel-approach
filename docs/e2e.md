# e2e で読める口

ゲームを変えずに、置いたランプの内部の状態を外から読むための口です。どれも
ユーザーのテストプレイ中に使えます（ゲームを変える命令を先に送る必要はありません）。

## 置いた印（`rtr_placed`）

置いた直後に、ゲームスクリプト（`content/rtr_approach_tram.script.lua`）が
ランプを一度だけ建て直し、パラメータに `rtr_placed = 1` を付けます
（`content/road_tunnel_ramp/placed_mark.lua`）。印の付いたランプは、
設定ウィンドウでの建て直しのときに、手前の平らな道路（全幅のランプ）と側道
（中央のランプ）を出しません。印を付けるのは、手前の道路を引き渡すランプ
（`rtr_approach_hand_over` が 1）と中央のランプだけです。

### 読み方 1: `tools/e2e/placed_read.lua`

読むだけの `tf3ctl eval`（GUI の状態）で動く、MOD のコードに頼らない
スクリプトです。`__CONSTRUCTION__` に建設物の id を入れて送ります。

```sh
sed -e 's/__CONSTRUCTION__/12345/' tools/e2e/placed_read.lua > "$SCRATCH/placed.lua"
python3 <Steam>/userdata/<your id>/3493540/local/mods/remote_probe_1/tools/tf3ctl.py \
  --owner <担当> eval --file "$SCRATCH/placed.lua"
```

返る値:

| 項目 | 意味 |
|---|---|
| `fileName` | 建設物のファイル（`road_tunnel_ramp/ramp.con` か `median.con`） |
| `rtr_placed` / `marked` | 印の値と、印が付いているか |
| `rtr_approach_hand_over`, `rtr_street`, `rtr_tram` | 印の要否と建て直しに効くパラメータ |
| `rtr_placed_street` | 中央のランプの印に書いた、設置したときの中央の道（`median.con` だけ。1.3.0 の印と全幅のランプには無い）。設定ウィンドウで中央の道を変えた後も、この値は変わらない |
| `paramsFrom` | 上の値を読んだ所。MOD と同じく `params_native` を先に読み、空なら `params`（`"params_native"` か `"params"`。どちらも空なら無し） |
| `params_rtr_placed` など（`params_` + 上の 5 つ） | 建設物の `params` の同じ値。印の建て直しは `params` から作る（`placed_mark.lua` の `rawParams`）。上の値と食い違ったら、その行を報告に書く |
| `frameRead`, `frozenEdges` | 建設物の位置を読めたか、建設物自身の辺の数 |
| `starts[]` | 建設物の手元の座標で x ≈ 0, z ≈ 0 にある節（下り坂の始まり）ごとに、`node`・`y`・そこにつながる辺の一覧 `edges{edge, frozen, farX}`・`joined` |
| `starts[].joined` | 建設物の辺でない辺のうち、向こうの端が手前（x < −1）にあるもの = 引き渡した手前の道路。建て直しのあとも、ここに辺があれば下り坂と手前の道路はつながっている |

`rtr_placed`・`marked` などは、MOD のスクリプトが印の要否を決めるのと同じ読み方（`approach_tram.lua` の `constructionInfo`: `params_native` を先に、空なら `params`）で読みます。`params` と食い違う場面は見つかっていません【推測】。

### 読み方 2: ログ

印を付けられなかったときだけ、`stdout.txt`（TF3）に 1 行出ます。

```sh
grep -F '[road_tunnel_ramp] placed mark:' <Steam>/userdata/<your id>/3493540/local/crash_dump/stdout.txt
```

### 結果の読み分け

| 読んだもの | 意味 |
|---|---|
| `marked = true`、ログなし | 印の建て直しが通った |
| `marked = false`、ログあり | 印の建て直しが断られた・送れなかった（理由はログの行）。ランプは印なしで、これまでどおり動く（設定ウィンドウの建て直しは通らないことがある） |
| `marked = false`、ログなし | 印を送っていない（印の要らないランプか、建設の知らせが届いていない） |

### 読み込んだときの印の付け直し（1.3.2）

1.3.0 より前に始めたセーブは、このスクリプトの購読（`onPostBuildProposal` と `rtr_approach_tram` の 2 つ）をセーブに持っていて、1.3.1 までのスクリプトは購読があると何もしなかった。そのため印のイベント `rtr_placed_mark` が購読されず、どのランプにも印が付かなかった。1.3.2 からは次のとおり。

- ゲームスクリプトの Lua の状態ごとに 1 回（`update` はワーカーのスレッドごとの別の Lua の状態で動くので、1 回の読み込みで数回）、最初の `update` で購読を `subscribeToNoEvents` で消してから、3 つを 1 回ずつ購読し直す。消すのと購読し直しは同じ `update` の呼び出しの中なので、何回しても終わりは同じ 3 つ（同じ名前の 2 回目の `subscribeToEvent` の振る舞いは測っていないので、それに頼らない）。消すのが失敗し、購読が残っているときは、購読し直さずに 1 行出し、下の付け直しもしない。
- 購読し直したあと、セーブに 1 回だけ（ゲームスクリプトの state の `placed_scan` が 1 なら済み）、世界の建設物を `api.engine.forEachEntityWithComponent(fn, CONSTRUCTION)` で並べ、この MOD のファイル名のものだけ params を読み、印の要るもの（`placed_mark.needs`）の id を state の `placed_backlog` に入れる。前に印を送ったもの（`placed_mark_tried`。印が残らなかった・断られた）は入れない。
- `placed_backlog` から `update` 1 回に 1 基ずつ、印のリスト `placed_mark_queue` に空きがあるだけ移す。途中で保存して読み込んでも、残りは state にあるので続く。
- 並べられなかったときは 1 行出し、済みの印を付けない（次の読み込みでまた試す）。
- 印の後は、置いたときと同じく、トラム線路の片側処理が続く。

`placed_scan`・`placed_backlog`・`placed_mark_tried` はゲームスクリプトの state にあり、GUI の状態の `tf3ctl eval` からも、`eval --gs`（probe 自身のスクリプトの state で動く）からも読めない。読む口は、下の `placed_scan.lua`（世界の建設物の印を直接読む）とログ（`on load` の行の N と K）。

`placed_scan` が 1 になるのは並べ終えたときで、印が付いたかは見ない。保存すると、そのセーブでは並べ直さない。印のイベントが届かなかったランプは `placed_scan.lua` の `needing` に残るので、e2e はログの N と、数秒後の `needing` が 0 かを合わせて見る。保存せずに読み込み直すと、並べ直す。

ログ（印の要るものが 1 基も無いときは出ない）:

```sh
grep -F -e '[road_tunnel_ramp] placed mark: on load' -e '[road_tunnel_ramp] tram approach: subscri' \
  <Steam>/userdata/<your id>/3493540/local/crash_dump/stdout.txt
```

| 行 | 意味 |
|---|---|
| `placed mark: on load, N without the mark, sent for it one at a time (K not again: ...)` | 印の要るもの N 基を送る。K 基は前に送って印が残らなかったので送らない。セーブに 1 回だけ出る |
| `placed mark: on load, M constructions looked at in S s` | 並べて調べるのに 2 秒以上かかった（建設物の多い世界）。それより速ければ出ない |
| `placed mark: on load, constructions do not list (...)` | ゲームスクリプトの状態では建設物を並べられなかった（`forEachEntityWithComponent` は GUI の状態でしか測っていない）。印の付け直しはしない。ほかは 1.3.1 と同じ。Lua の状態ごとに 1 行 |
| `tram approach: subscriptions not renewed: ...` | 購読を消せず、購読し直さなかった。印の付け直しもしない |
| `tram approach: subscribe failed: ...` | 購読し直しが途中で失敗した。消して、次の `update` でやり直す |

### 読み方 3: `tools/e2e/placed_scan.lua`

読むだけの `tf3ctl eval`（GUI の状態）で、世界のこの MOD の建設物を全部、id の順に並べます。MOD のコードに頼りません。置き換えるものはありません。

```sh
python3 <Steam>/userdata/<your id>/3493540/local/mods/remote_probe_1/tools/tf3ctl.py \
  --owner <担当> eval --file tools/e2e/placed_scan.lua
```

| 項目 | 意味 |
|---|---|
| `listed` / `why` | 建設物を並べられたか。false なら理由 |
| `count`, `marked`, `needing` | この MOD の建設物の数、印の付いた数、印の要る数（`placed_mark.needs` と同じ判定） |
| `items[]` | 1 基ずつ `construction`・`kind`（`ramp` か `median`）・`marked`・`needs`・`why`（要らない理由）・`paramsFrom`・`rtr_approach_hand_over` |

読み込んだ直後（一時停止のまま）と、速度 1 で数秒（印の要る数 + 数回の `update`）動かした後に読む。`needing` が 0 になれば、全部に印が付いた。0 にならないものは、ログの `not again` の数か、印の行（`refused` など）と照らし合わせる。

## 建設メニューの記憶（1.4.0）

建設メニューの設定をセーブごとに覚えます（`content/road_tunnel_ramp/menu_memory.lua`）。
建設メニューがランプか中央のランプの action を作るたびに、GUI のフック
（`content/gui/rtr_grade.script.lua`）が、2 つのウィンドウ（横のウィンドウと下のバー）
の値を GUI のセーブデータ（`api.gui.game.setGuiSaveData`、鍵 `road_tunnel_ramp.menu`）
に書きます。書くのは値が変わったときだけです。セーブを読み込んだ後、またはゲームを
始めた後の最初の action で、そのセーブの値を一度だけウィンドウに戻します
（スライダーの値にいちばん近い数に丸める）。

ランプと中央のランプは多くの鍵（長さ・深さ・`rtr_runout`・`rtr_street`）が同じなので、
選び替えた直後のウィンドウが前の建設物の値のままのことがあります。そのため、
その建設物だけが持つ鍵（ランプ `rtr_count`、中央のランプ `rtr_median_entry`）が
どれかのウィンドウに出るまでは、戻しも書き込みもしません。

### 読み方: 読むだけの `eval`

guiUpdate のスクリプト（`content/rtr_menu_memory.script.lua`、登録は
`content/rtr_menu_memory.gs.lua`）が、30 フレームごとにセーブデータを読み、
モジュールの `mirror` に写します。読むだけの `eval` は guiUpdate の状態で動き、
`require` がそのモジュールの読むだけの写しを返すので、次で読めます。

```
tf3ctl.py --owner <担当> eval 'return require("road_tunnel_ramp::/road_tunnel_ramp/menu_memory.lua").mirror'
```

| 欄 | 中身 |
|---|---|
| `token` | 最後に書いた GUI の状態の印。読み込み・新しいゲームのあとの最初の action で変わる |
| `v` | 形の版（1） |
| `ramp` / `median` | 覚えている値。`constructOpt56`（長さ。0 は自動 = auto_length.lua の `M.AUTO`、-1 は自動（最大 25%）= ramp_geometry.lua の `M.AUTO_GENTLE`）・`constructOpt78`（深さ）・`rtr_*` |
| `diag.ramp` / `diag.median` | 戻したときの結果。`restored <ウィンドウにあった数> of <覚えていた数>, changed <変えた数>`、または `gave up: no saved key in the windows`（30 回の action のあいだ、どのウィンドウにも鍵が無かった） |
| `error` | セーブデータが読めなかったとき、その文 |

`mirrorReads`（読んだ回数）が増えていなければ、guiUpdate のスクリプトが動いていない
（ログに `menu memory: read port could not start` の行）。

### ログ（`[road_tunnel_ramp] menu memory: …`、それぞれ 1 回だけ）

| 行 | 意味 |
|---|---|
| `cannot load` | モジュールが読めない。記憶は効かず、勾配の行は出る |
| `reading the save data failed` / `writing the save data failed` | GUI のセーブデータが読めない・書けない（action を作る所で API が制限されている、など） |
| `<kind>: no saved key in the menu windows` | 戻すのをあきらめた（`diag` の `gave up`） |
| `<kind>: the menu windows lack rtr_count`（中央は `rtr_median_entry`） | 30 回の action のあいだ、その建設物の鍵がウィンドウに出なかった。記憶は効いていない |
| それ以外の `menu memory:` | フックの中の失敗。action はそのまま返る |

### e2e の手順

1. 新しいゲームで、ランプを選び、長さ・深さ・地下トンネル長などを初期設定から変える。中央のランプでは別の値にする。`mirror` に `ramp` と `median` が別々に出ること。
2. セーブして、別のセーブ（または新しいゲーム）を読み込み、その後で 1 のセーブを読み込む。ランプを選ぶとウィンドウの値が 1 の値に戻り、`diag.ramp` が `restored …` になること。中央のランプも同じ（`diag.median`）。
3. 戻した直後に値を変えると、その値が残る（戻し直さない）こと。
4. ランプと中央のランプを続けて何度か選び替える。値が混ざらない（ランプの値が中央のランプに入らない、その逆も）こと、`mirror` の `ramp` と `median` がそれぞれの値のままであること。
5. 同じゲームの中で、別のセーブを読み込んでから 1 のセーブに戻る（ゲームを再起動しない）。2 と同じく値が戻ること。セーブの読み込みで GUI の Lua の状態が作り直されないと、`token` で読み込みに気づけず戻らないことがある【推測: 未計測】。戻らなかったら、`mirror` の `token` と `diag` を記録する。
6. 落ちない・ログに `menu memory:` の行が無いこと。action の作り直しの中で `changeParam` を呼ぶので、2 の戻す瞬間に固まらないことを確認する【推測: 未計測】。

## 長さの自動（最大 25%）（1.5.0）

長さのスライダーの最後の段。値は `constructOpt56 = -1`（`ramp_geometry.lua` の
`M.AUTO_GENTLE`、`grade.lua` の `M.AUTO_GENTLE` と同じ数）。長さは
`max(自動の長さ, 2 × ceil(peakSlope[曲率] × max(深さ, 12.55) ÷ 0.25 ÷ 2))`
（`grade.lua` の `M.gentleLength`。25% は `M.GENTLE_GRADE` の 1 か所）。
設置した直後の印の建て直しで、params の `constructOpt56` が組んだ長さ（m）に
置き換わる（自動と同じ。`placed_mark.lua`）。

読み方（どれも読むだけ）:

| 読むもの | 方法 | 合格 |
|---|---|---|
| 設置の前の長さ | 配置カーソルの下の勾配の行 | 「(Auto, max 25%: 96m)」のように出て、勾配が 25.0% 以下（自動の長さの方が長い所では、その長さと 25% 未満の勾配） |
| 計算だけ | `eval 'local g = require("road_tunnel_ramp::/road_tunnel_ramp/ramp_geometry.lua"); return g.lengthOf({ constructOpt56 = -1, constructOpt78 = 16, rtr_curvature = 3 }, 3)'` | 96 |
| 設置した後の長さ | `tools/e2e/placed_read.lua` の `params_*` には長さが無いので、建設物の `params.constructOpt56` を `eval` で読む | -1 でなく、行に出た長さの数 |
| スライダーの札 | ランプと中央のランプの建設メニューの長さの段（英語と日本語で 1 回ずつ） | 「Auto (max 25%)」「自動（最大 25%）」と訳されて出る（キーのまま・`{grade}` のままでない）。ツールチップに 2 つの自動の説明が出る |
| 段送り | 100m で P → 自動 → P → 自動（最大 25%）→ P で動かない → O で自動 → O で 100m | そのとおりに動く |
| 読み込み（`updateFn` の中の require） | 自動（最大 25%）で設置する。`ramp_geometry.lua` は、この段のときだけ関数の中で `grade.lua` を require する | 落ちない・ログに require のエラーが無い。中央のランプも同じ |
| いちばん長い坂 | ランプを曲率 Very steep・深さ 25 m・自動（最大 25%）で設置する（188 m。これまでの最長は 118 m） | 設置できる。壁・路面・地形の切り欠きが途中で切れたり浮いたりしない（`frame` の絵で判定） |

自動の長さがすでに 25% 以下の所（道 4・曲率 Shallow・深さ 13〜20 m など、単体テストの
計算で 520 通り中 17 件）は、2 つの自動が同じ長さになる。仕様どおり（自動より短くしない）。

## 地面の勾配の自動（見送り、1.5.0）

`rtr_ground_along` / `rtr_ground_across` を、設置する場所の地面から自動で決める
機能は、測った値を建設物の形（`updateFn`）に届かせる方法が確定していないので、
入れていない。分かっていること:

- 地面は、40456 では提案のスクリプト（`rtr_proposal.script.lua` の `groundLine`。
  自分の Lua の状態）で、吸い付いた後の `transf` と `api.engine.terrain` から読めて、
  勾配の行に出している【ソース】。ただしこの状態から GUI やゲームスクリプトへ値を
  渡す道は見つかっていない（GUI が入れた値はこの状態から見えなかった。pier spike
  e2e 2026-12-04【計測】）。
- `updateFn` は位置を受け取らず、地形の高さも読めない（TF3ナレッジ
  construction.md の updateFn の行【他者の計測】）。
- GUI の状態では `api.gui.mouse.getTerrainPosition()` でマウスの下の点は読めるが、
  坂の原点と向きは道の端に吸い付いた後に C++ の中で決まり、GUI の Lua からは
  見えない（construction_react_util.tl の ConstructionBuilder【ソース】）。

e2e で見れば決まること（どれか 1 つが通れば作れる）:

| 見ること | 通ったときの作り |
|---|---|
| ゲームスクリプトの `handleEvent`（印の建て直しを送る状態）で `api.engine.terrain.getHeightAt` が値を返すか | 印の建て直しのときに地面を測り、`rtr_ground_*` を書いて建て直す（設置の見本は 0% のまま、建て直しで形が変わる） |
| GUI の `changeParam(index, 1003.5)` のような、表に無い値が `updateFn` にそのまま届くか・スライダーの表示がどうなるか | GUI が地面を測って params に入れる（吸い付いた後の原点が GUI から読めることも要る） |
| 40456 の提案のスクリプトの状態から、GUI かゲームスクリプトへ値を渡す道（共有の表・イベント）があるか | 提案のスクリプトの測った値を GUI に渡し、GUI が params に入れる |

## ゲームで分かったこと（2026-12-08 E-20261208-rtr130b、build 40456）

- 印の建て直しは、事前に `makeProposalData` に聞けない。`createProposalReplaceConstruction` が返すのは Proposal で、`makeProposalData` は SimpleProposal しか受けず `bad argument #2 to '?' (SimpleProposal expected, got Proposal)` を出す（この回の MOD はこれを「断られた」と読み、印が 1 基も付かなかった。いまは聞かずに送り、成否は命令の callback で見る）【計測】。
- 同じ置き換え（`rtr_placed = 1` を足した params）を `makeWorldBuildProposalCmd(p, nil, false, false)` で送ると、4 基とも通った（success、critical なし）。`playerInitiated = false` の置き換えで、所持金は変わらない（9,549,497 のまま）。いずれも手で送った【再現】。
- 宣言していない `rtr_placed` のパラメータは、建て直しの後も残り、その後の設定ウィンドウと同じ置き換えも全部通った【再現】。
- 証拠: ~/tf3_research/mod_keeper/rtr130b_20261208/REPORT.md（所持金は項目 4）と data/（`mark_tpl.lua` が手で送った型）

## ゲームでは未確認のこと（【推測】）

| こと | 読むもの |
|---|---|
| MOD のスクリプトが送る印の建て直しが通る（手で送った同じ置き換えは通った） | `marked`、ログの行が無いこと |
| 建て直しで、引き渡した手前の道路と側道が消えずに残る | `starts[].joined` に辺があること、側道が残っていること（`frame`） |
| 下り坂の端の節が、残った手前の道路の節につながる | `starts[].joined` |
| 印の建て直しの callback が呼ばれ、そこから印の後のトラムの片側処理が予約される（印の建て直しの建設の知らせは playerInitiated が false で、スクリプトが読まない） | `rtr_tram` が 3（右）か 4（左）のランプで、手前の道路のトラム線路が選んだ側だけになること |
| 印の建て直し（`playerInitiated = false`）が土ぼこりを出さない | `frame` |
| 1.3.0 より前のセーブを読み込むと、印の付いていないランプに印が付く（購読し直しと、読み込んだときの付け直し） | 読み込んだ直後（一時停止のまま）と速度 1 で数秒後の `placed_scan.lua` の `needing`、ログの `on load` の行が 1 行 |
| ゲームスクリプトの状態で `forEachEntityWithComponent` が建設物を並べる（GUI の状態では並べた） | ログに `constructions do not list` が無いこと |
| `subscribeToNoEvents` のあと同じ `update` で購読し直すと、購読が 3 つになる | 印の付け直しが進むこと（`needing` が減る）。購読そのものは読む口が無い |
| 印の建て直しが断られたとき（事前に聞かずに送る）、ゲームの画面にエラーが出ない | 断られたランプで `frame`、ログの「the replacement refused」の行 |
| 命令の callback の中からの state の書き込みが効く | 印が付いたとき・断られたときのどちらも、`rtr_tram` が 3 か 4 のランプで線路が選んだ側だけになること |
| 設定ウィンドウでの建て直しが通る（印の付いたランプ。全幅のランプは道路の種類、中央のランプはトラム線路と架線を変える） | 建て直しの後に `placed_read.lua` で `marked` が true のままで、`starts[].joined` に辺があること。建て直しが断られたときはゲームの画面にエラーが出る（`frame`）。建て直しは、設定ウィンドウと同じ形の置き換え（params を写して上書き → createProposalReplaceConstruction → makeWorldBuildProposalCmd(p,nil,false,true)。gui/gui/construction/construction.tl 1281–1296、build 40456）を `eval` で送って起こす（rtr130 の e2e と同じ送り方。~/tf3_research/mod_keeper/rtr130_20261208/REPORT.md）。その前後をこの表の口で読む |
| トラム線路の設定を変えた後の、手前の道路の線路 | `approach_lanes.lua` に手前の道路の辺（`starts[].joined`）と建設物の id を入れ、レーンごとの `TRAM` / `ELECTRIC_TRAM` を読む。README のとおり、なし→線路では線路は増えず、線路→なしでは残り、右か左にして両側に線路が残っていれば反対側だけ外れる |
| 中央のランプで、中央の道を側道にぶつからない道に変えると、擁壁ごと建て直し、側道と擁壁の間の地面が側道の高さのまま。狭めたときは、擁壁・笠石・壁高欄が手前の道路との継ぎ目から 3 m 奥で始まる。側道にぶつかる道を選ぶと建て直しは設置したときの中央のままで、ログに 1 行出る。設定ウィンドウの中央の道の表示は、選んだ値のまま残る（updateFn は保存される params を直せない【ソース】） | `placed_read.lua` の `rtr_street` と `rtr_placed_street`、建設物の辺の種類（中央の道の種類）、`frame`（擁壁・地面・傾斜地の手前の擁壁が手前の道路の脇のまま。狭めたときは継ぎ目から 3 m の範囲に擁壁・笠石・壁高欄が無いこと）、`grep -F '[road_tunnel_ramp] median: centre street'` の行 |
| 設定ウィンドウでの建て直しの後も、中央のランプの側道の地面と、プレイヤーがトラム線路ツールで敷いた側道の線路が残る | 中央のランプの側道の辺を `approach_lanes.lua` で建て直しの前後に読み、`TRAM` / `ELECTRIC_TRAM` が同じこと。地面は `frame`（印の建て直しは設置の直後に自動で走るので、ツールで敷くのはその後になる） |
