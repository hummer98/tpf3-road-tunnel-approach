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
python3 ~/.local/share/Steam/userdata/51305447/3493540/local/mods/remote_probe_1/tools/tf3ctl.py \
  --owner <担当> eval --file "$SCRATCH/placed.lua"
```

返る値:

| 項目 | 意味 |
|---|---|
| `fileName` | 建設物のファイル（`road_tunnel_ramp/ramp.con` か `median.con`） |
| `rtr_placed` / `marked` | 印の値と、印が付いているか |
| `rtr_approach_hand_over`, `rtr_street`, `rtr_tram` | 印の要否と建て直しに効くパラメータ |
| `frameRead`, `frozenEdges` | 建設物の位置を読めたか、建設物自身の辺の数 |
| `starts[]` | 建設物の手元の座標で x ≈ 0, z ≈ 0 にある節（下り坂の始まり）ごとに、`node`・`y`・そこにつながる辺の一覧 `edges{edge, frozen, farX}`・`joined` |
| `starts[].joined` | 建設物の辺でない辺のうち、向こうの端が手前（x < −1）にあるもの = 引き渡した手前の道路。建て直しのあとも、ここに辺があれば下り坂と手前の道路はつながっている |

### 読み方 2: ログ

印を付けられなかったときだけ、`stdout.txt`（TF3）に 1 行出ます。

```sh
grep -F '[road_tunnel_ramp] placed mark:' ~/.local/share/Steam/userdata/51305447/3493540/local/crash_dump/stdout.txt
```

### 結果の読み分け

| 読んだもの | 意味 |
|---|---|
| `marked = true`、ログなし | 印の建て直しが通った |
| `marked = false`、ログあり | 印の建て直しが断られた・送れなかった（理由はログの行）。ランプは印なしで、これまでどおり動く（設定ウィンドウの建て直しは通らないことがある） |
| `marked = false`、ログなし | 印を送っていない（印の要らないランプか、建設の知らせが届いていない） |

## ゲームでは未確認のこと（【推測】）

| こと | 読むもの |
|---|---|
| 印の建て直しが通る | `marked`、ログの行が無いこと |
| 宣言していない `rtr_placed` のパラメータが建て直しの後も残る | `marked`（印の後に、設定ウィンドウで別の値に変えてから、もう一度読む） |
| 建て直しで、引き渡した手前の道路と側道が消えずに残る | `starts[].joined` に辺があること、側道が残っていること（`frame`） |
| 下り坂の端の節が、残った手前の道路の節につながる | `starts[].joined` |
| スクリプトの建て直しでも建設の知らせが来て、印の後にトラムの線路が敷かれる | `rtr_tram` が 1 のランプで、手前の道路にトラムの線路があること |
| 印の建て直し（`playerInitiated = false`）が費用と土ぼこりを出さない | 印の前後の所持金、`frame` |
| 命令の callback の中からの state の書き込みが効く | 断られたときに、トラムの線路が敷かれること |
