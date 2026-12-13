# Road Tunnel Approach (Transport Fever 3)

[日本語は下にあります](#日本語)

Builds a street ramp that descends from the surface into an underground road
tunnel, between concrete retaining walls with a portal cover, so a street
can go underground from flat ground in one placement.

A second construction, **Median Tunnel Approach**, takes only a two-lane
centre underground and keeps a one-way side street each side on the surface,
so the town still builds houses along the road (see
[Median Tunnel Approach](#median-tunnel-approach)).

Start a new game with this mod.

## Features

- One construction lays the whole approach: a flat street, the descent in an
  open trench between retaining walls with coping on top, the portal with a
  cover slab, and a tunnel stub at the bottom (10–100 m, 30 m initially). The terrain is cut and
  levelled around it.
- The streets and the tunnel are the base game's own types (the tunnel is the
  vanilla car tunnel), so vehicles use them like any other street. The
  exceptions are this mod's own: the descent's street (next point), the
  streets with a tram track (copies of the others) and the street without
  sidewalks below.
- Only the flat approach keeps the chosen street's sidewalks. From the start
  of the descent into the tunnel the street has the same lanes with a 0.5 m
  shoulder each side and no sidewalks (a highway's wide shoulders become
  0.5 m too), drawn with the same lines as the street in front (a town
  street's lines without its curbs and sidewalk paving); nobody walks into
  a road tunnel. The width taken off goes to
  the retaining walls, which stand that much further in, so the ramp is no
  wider, and the step of the terrain from the trench floor up to the ground
  lies under the wall and its top (with the 1.5 m wall a narrow groove used
  to show along the top). The tunnel stub at the bottom is the chosen
  street again, so the tunnel you lay on from it can be the same type
  (with a tram track the stub is a tram copy of the descent's street, so your tunnel is
  another type there). The two lanes for motor vehicles only have no
  sidewalk to take off: with the 1.5 m wall a narrow groove may still show
  along their wall top.
- Seven street types, from the one-lane highway (9 m) to the large street
  (32 m). Wider streets widen the trench, walls and portal cover with them.
- An eighth, last in the list: two lanes for motor vehicles only (one
  3.5 m lane each way, 8 m), with a 0.5 m shoulder each side and no
  sidewalks. Pedestrians cannot use it. The same street is in the street
  menu as **Motor vehicle street (two lanes, no sidewalk, 8m)** (with the
  small streets, after the side street), to go on with it from the ramp or
  from the centre of the median approach.
- Up to three streets side by side. With the one-way highways this builds a
  divided road (Double) or a 2+1 layout (Triple), each direction on the
  correct side for the traffic side you pick.
- Pick how steep the descent may be (Max grade, five steps from Very gentle
  10% to Very steep) and the depth, both in the bottom bar; the ramp length
  then follows by itself (Auto). The steepest grade and the length are shown
  under the build cursor ("Max grade: 19.9% (Auto: 136m)"), so a short, deep
  ramp's slope is visible before you build it.
- The cursor also shows where the tunnel ends below: its floor's elevation
  and the depth ("Tunnel floor: elevation 34.0 m (depth 18 m)"), to line up
  your own tunnel with it.
- Builds on sloped ground: set the slope of the ground along and across the
  ramp, and the walls, coping, portal cover and the banks beside them follow
  it instead of floating on the downhill side. The slope of the ground under
  the cursor is measured and shown under the build cursor in the same units
  ("Ground slope: along +6.0%, across -4.0%"). With Auto (the initial
  setting) the two settings take that slope themselves while you move the
  cursor, measured where the ramp is placed (also where it snaps to a
  street end); the line then shows what the ramp is built with
  ("(Auto: along +6.0%, across -4.0%)").

## Placing it

- Build menu: **Roads > Road Constructions > Road Tunnel Approach**.
- Snap it to the **end of an existing street**. The snap point is the start
  of the flat approach street; the ramp then runs away from that road end.
- At the bottom, the tunnel stub ends in a snap node, so your own
  tunnel can be connected to it.
- With parallel streets only one of them snaps to the road (with one-way
  highways, the one chosen by Traffic direction). The others keep open ends
  that you connect by hand.
- The flat approach street becomes an ordinary street of yours once the
  ramp is built: it stays when the ramp is bulldozed, and towns may build
  along a town street there (not between the walls on a stated slope).
  The descent, tunnel and stub stay part of the construction. Join your
  roads at the approach's start, and leave the approach's street type as
  it is: where another type meets the descent, cars may not get in.

## Settings (in the build menu)

In the order of the build menu. Max grade, Underground depth, Parallel streets and Traffic direction are in the bar at the bottom left of the screen, the rest in the settings window.

| Setting | Values | Default |
|---|---|---|
| Max grade | 10% (very gentle), 15% (gentle), 20% (normal), 28% (steep), Shortest (very steep), stepped with O / P. The target for the steepest grade of the descent; with Ramp length on Auto it sets the length | 20% |
| Underground depth | 13–25 m in 1 m steps (13 m keeps earth above the tunnel roof) | 16 m |
| Parallel streets | Single, Double, Triple (2 m between carriageways) | Single |
| Traffic direction | Into tunnel / Out of tunnel: one-way highways only; picks which way traffic flows on the street that snaps | Into tunnel |
| Street type | One-Lane Highway (one-way, 9 m), Small Country Road (14 m), Small Street (16 m), Two-Lane Highway (one-way, 18 m), Medium Country Road (22 m), Medium Street (24 m), Large Street (32 m), Two lanes, motor vehicles only (no sidewalk, 8 m) | Small Street |
| Tram track | None / Both / Right / Left: a tram track on the flat approach, the descent and the tunnel stub, on the same lane all the way. Both: the outer lane of each direction, as the base game's tram streets have it (on a one-way highway: its outer lane). Right / Left: only the lane on that side, facing the tunnel (on a one-way highway, facing the way its traffic runs); which lane that is follows Traffic side. On a street with sidewalks the game lays the flat approach's track in both directions' outer lanes, so right after the build the mod lays the approach again with the track on the chosen side only (it is an ordinary street once built). If the game refuses that, the approach keeps both, and the other side's track can be taken off with the street tool | None |
| Catenary | Yes / No: the overhead wire over the tram track; without it only trams that need no wire can run. No effect without a track | Yes |
| Ground slope along | −20% to +20% in 1% steps, or Auto (the last option): rise of the ground toward the tunnel (negative = it falls toward the tunnel). Auto takes the slope of the ground where the ramp is placed, in 0.1% steps (0% where it cannot be read) | Auto |
| Ground slope across | −20% to +20% in 1% steps, or Auto (the last option): rise of the ground to the right when facing the tunnel (negative = the left side is higher). Auto as above | Auto |
| Ramp length | 40–100 m in 2 m steps, or Auto (the last option). A chosen length is used as is (the grade line then shows how steep it is); Auto picks the shortest length whose steepest grade stays at or under the Max grade for the depth (the grade line under the build cursor shows it, for example "(Auto: 136m)"), never shorter than the game accepts for the street type and depth, and at most 400 m | Auto |
| Approach length | 6–50 m in 2 m steps: flat street before the descent, from the snap point | 20 m |
| Tunnel stub length | 10–100 m in 10 m steps: the underground tunnel past the foot of the descent, where your own tunnel connects. In the construction menu only; ramps placed with 1.3 or earlier keep 30 m | 30 m |
| Portal cover length | 12–24 m in 1 m steps: the whole length of the portal cover, which always starts 6 m in front of the portal; 18 m reaches 12 m past the portal; even the shortest covers the top of the game's tunnel portal | 18 m (see the mod setting below) |
| Retaining wall | 1.5m / 3.4m, each side from the street edge to the outer edge of the wall top. 1.5m: right against the street edge, a 1.0 m wall and a 0.5 m top band, with a parapet 1.1 m over the ground (the street's own sidewalk or shoulder is the margin beside its lanes). 3.4m: a wider wall, 0.4 m clear, a 1.2 m wall and a coping reaching 1.8 m past it. Along the descent the wall is thicker by the sidewalk taken off (for example 3.5 m instead of 1.0 m beside a Small Street), its outer edge where it was. The portal cover is as wide as the walls | 1.5m |
| Traffic side | Right-hand / Left-hand: set it to your game's driving side; only matters for parallel one-way highways | Right-hand |

Street type, Tram track, Catenary and the tunnel type can be changed
after placement, in the **Approach settings** panel of the placed ramp's
window (click the ramp, or the tunnel stub under it). Picking a value
changes nothing yet; **Confirm** rebuilds the ramp with the picked values
and shows its price on the button: a rebuild fee of 10% of the ramp's
price (what the game charges to bulldoze it; these settings do not change
the ramp's price). If the game refuses the rebuild,
the panel shows why, charges nothing and keeps the ramp and the picked
values. The tunnel type is Rock tunnel (initial setting) or Concrete
tunnel, offered from 1970 (the base game's year for it); it is not in the
build menu, which cannot hide a choice before its year. Only the ramp itself is rebuilt; the flat approach is an
ordinary street once built and keeps its street type. Change its street
with the street tool, and its tram track with the Tram Track Tool. Right
after placement the mod rebuilds the ramp once by itself to mark it as
placed, so that later rebuilds leave the approach out. With parallel
streets a new width moves the carriageways, so the approaches built
before no longer meet them.

- A Tram track change does not lay the approach's track. From None to
  Both, Right or Left, lay the track on the approach with the Tram Track
  Tool. From a track to None, the approach keeps its track; remove it
  there if it is not wanted. Only when Right or Left is chosen and the
  approach still has the track on both sides does the mod take the other
  side's track off, as it does after placement. The Tram Track Tool lays
  the track on both sides; for Right or Left, lay it first, then confirm
  Right or Left in the settings panel (if it is already chosen, confirm
  another value and then Right or Left again: the panel rebuilds only on
  a change).

The steepest grade is about 1.5 × depth / length (16 m over 100 m = 24%).
Auto lengths for a Small Street:

| Depth | Very gentle 10% | Gentle 15% | Normal 20% | Steep 28% | Very steep |
|---|---|---|---|---|---|
| 13 m | 196 m | 130 m | 98 m | 70 m | 56 m |
| 18 m | 270 m | 180 m | 136 m | 98 m | 68 m |
| 25 m | 376 m | 250 m | 188 m | 134 m | 94 m |

The game refuses a street steeper than 40% (exactly 40% at some headings);
Very steep takes the shortest length it accepts, 2 m longer than the
shortest where that reached 40% (measured on flat ground for one street; for
2 or 3 side by side and on sloped ground it is the same table, not measured
there): 50 m to 94 m, longer on the Two-Lane Highway at shallow depths
(72 m at 13 m). The other steps never go shorter than that. Auto is fixed when the ramp is placed: a placed ramp
keeps its length. Ramps placed with 1.4 or earlier keep their length and
the slope shape they were built with.

On sloped ground, leave the two ground slope settings on Auto: while you
move the build cursor they take the slope of the ground where the ramp is
placed (where it snaps to a street end, the ground there), and the "Ground slope" line ends with the values the ramp is
built with ("(Auto: along +6.0%, across -4.0%)"). A placed ramp keeps the
slope it was built with. The walls, coping and portal
cover then lie on that slope, the ground beside and past the portal cover is
banked to it, and the portal moves to where the earth above the tunnel is
deep enough measured from the slope (at the lower edge of the portal cover).
The street itself stays level with the road it snaps to, so on a stated slope
the approach street gets walls and coping too, from the snap point on, and
the ground between them is cut or filled to the street. On downhill
ground steeper than the ramp can get under, the whole descent stays open and
the portal cover and the ground over the tunnel's first 30 m past the portal
are held above the tunnel stub (past a shorter cover, as an embankment
without a slab); the walls, coping and banks then rise from the trench
start to the cover as an embankment (with steep
slopes a big one, so a longer or deeper ramp fits such ground better).

The portal cover starts 6 m in front of the portal and runs on for the
Portal cover length, over the tunnel's first metres where the ground above
the tunnel roof is thinnest. The banks beside it and the ground held under
it end with it. The tunnel stub at the bottom (Tunnel stub length) does not
change with the cover length. (1.0.0 always laid a 36 m cover, 30 m past the portal.)

Mod setting (in the game's mod settings when you start a new game):
**Initial portal cover length**, 12–24 m, initially 18 m. It is the value
the Portal cover length slider of both constructions starts on; ramps
already placed keep the length they were built with.

The build menu remembers its settings per save: every setting of the
ramp and, on their own, of the Median Tunnel Approach (Auto included) are
kept in the save and come back when you load it and choose the
construction again. A new game starts from the initial values above. Once
a save has remembered the Portal cover length, the remembered length is
used instead of the mod setting.

## Median Tunnel Approach

Build menu: **Roads > Road Constructions > Median Tunnel Approach**, right
after Road Tunnel Approach. Snap it to the end of a street, like the
full-width ramp, or place it on open ground; either way you join the side
streets yourself.

A tunnel approach laid across a whole town street leaves no street beside it
for houses to front. This construction takes only the centre underground:
a two-lane centre street goes down into a road tunnel with the full-width
ramp's own descent, retaining walls, coping, portal cover, banks and
tunnel stub, and a one-way side street each side stays on the surface.

Plan with the initial settings but a 100 m length (entry 4, cars-only
centre, 1.5 m wall, approach 30 m, side street extension 0 m), looking down,
the tunnel to the right (the initial 3 m extension starts the side streets
at x = -3). It is
24 m across, as wide as the Medium Street it is placed on:

```
x (m):    -30       0             59  65   77        100      130
          snap      |             lid portal lid end          tunnel end
y +12.0             |====== side street <- =|
y  +8.75            |  (centre line; 1.5 m strip, 3.5 m lane, 1.5 m sidewalk)
y  +5.5             |== side street's inner edge = coping's outer edge
y  +5.5        coping (0-59) / portal cover (59-77), outer edge
y  +4.0..5.0   wall (0-65)
y   0     p == approach ==|== descent ===|== tunnel ========|== stub ==|
y  -4.0..5.0   wall (0-65)
y  -5.5        coping / portal cover, outer edge
y  -5.5             |== side street's inner edge = coping's outer edge
y  -8.75            |  (centre line)
y -12.0             |====== side street -> =|
```

The centre street is 8 m (cars-only, ±4 m). Nothing joins the side streets
to the road: lay the fork in front of them and the merge past them
yourself, with ordinary streets (see below).

- Centre: one of the full-width ramp's two-lane streets: the Small Street,
  the Country Road (small), the One-Lane Highway (one-way, see Traffic
  direction), or two lanes for motor vehicles only (initial setting, 8 m,
  no sidewalks). Its flat approach becomes an ordinary street of yours, as on
  the full-width ramp, free at both ends; the descent, tunnel and stub stay
  in the construction, and nothing is built beside the walls. As on the
  full-width ramp, the descent of the Small Street, Country Road and
  highway centres has no sidewalks and the walls take that width; the side
  streets stay where they are (the whole stays 24 m on a four-lane street).
- Retaining wall: 1.5 m (initial setting) or 3.4 m, as on the full-width
  ramp. The side streets move out with the wall's top.
- Side streets: one each side, one-way, sidewalk on the outer side only,
  against the coping and the portal cover, the ground under them held
  level with them. They run straight beside the walls and the portal cover,
  as long as the two together: from the descent's start (x = 0) to the
  cover's far end (the portal − 6 m + the Portal cover length; 77 m with
  a 100 m ramp, 38 m with a 40 m ramp), so the ramp length, the
  depth, the slopes and the cover length set their length. **Side street
  extension** (0–50 m, 3 m initially) runs them on in front of x = 0,
  beside the approach street, never past the approach's own start (the
  snap point). Once built they are ordinary streets of yours,
  free at both ends, and the town builds houses on their outer side; the
  wall side carries an invisible decoration that keeps house plots off it.
  Street lights (post-top lamps, by the curb), fireplugs and bins stand on
  the sidewalk's side only. Traffic side sets which way each one runs.
- Entry street: the town street the approach stands for, by its lanes.
  **2** (Small Street, 16 m) and **4** (Medium Street, 24 m, initial
  setting): one lane in each side street (6.5 m: 1.5 m empty strip by the
  wall, 3.5 m lane, 1.5 m sidewalk; with entry 4 the whole is the Medium
  Street's 24 m). **6** (Large Street, 32 m): two lanes in each side
  street (11.5 m: 1.75 m empty strip by the wall, 2 x 4 m, 1.75 m
  sidewalk). The centre carries one lane each way in all three (one way
  with the highway).
- Fork and merge: yours to lay. I wanted this to be one piece that joins a
  four-lane street cleanly at both ends. I tried every way I could find and
  the game would not have it. Sorry: this part is yours to draw. Snapped to
  a street's end, the approach starts there, and the side streets' near
  ends are 30–50 m on (the Approach length) less the side street extension:
  room for an S-curve from that end out to each side street. Placed on
  open ground, every end (the approach's start and the side streets' ends)
  is free to go on from. The
  approach is an ordinary street, so it can also be bulldozed and the fork
  laid another way.
  On sloped ground (either ground slope not 0%) the approach has retaining
  walls and coping either side from the snap point, right where an S-curve
  from the snap point would run: lay the fork in front of the snap point,
  or bulldoze the approach first. With entry 6
  the side streets have two lanes; the menu's side street has one, so join
  them with an ordinary street.
  The one-lane side street is in the street menu as **Side street (one-way,
  one sidewalk)** (with the small streets, after the base one-way ones): laid in
  the direction its traffic runs, its sidewalk is on the right, which is the
  outside on both sides of the trench with right-hand traffic. Like the
  side streets, it gets no houses on its left (the side without a
  sidewalk).
- Sloped ground: the two ground slope settings of the full-width ramp
  (Auto, initially, measures the ground there too). The
  walls, coping, portal cover and banks follow them as there, and so do the
  side streets: on the plane, and on downhill ground, where the banks beside
  the walls rise over it, at the banks' height in pieces of 5 m. The centre
  street stays level with the road it snaps to.
- The cursor shows the steepest grade, the measured ground slope and the
  tunnel floor, as on the full-width ramp.

Distance of the side streets' centre lines from the centre line (the
coping's outer edge + half the side street):

| Centre | Entry 2 / 4, wall 1.5 m | 3.4 m | Entry 6, wall 1.5 m | 3.4 m |
|---|---|---|---|---|
| Cars only (8 m) | 8.75 m | 10.65 m | 11.25 m | 13.15 m |
| Highway (one-way, 9 m) | 9.25 m | 11.15 m | 11.75 m | 13.65 m |
| Country Road (14 m) | 11.75 m | 13.65 m | 14.25 m | 16.15 m |
| Small Street (16 m) | 12.75 m | 14.65 m | 15.25 m | 17.15 m |

In the order of the build menu. Max grade, Underground depth and Traffic direction are in the bar at the bottom left of the screen, the rest in the settings window.

| Setting | Values | Initial setting |
|---|---|---|
| Max grade | 10% (very gentle) to Shortest (very steep), as on the full-width ramp | 20% |
| Underground depth | 13–25 m in 1 m steps | 16 m |
| Traffic direction | Into tunnel / Out of tunnel; the highway centre only | Into tunnel |
| Entry street | 2 (Small Street, 16 m) / 4 (Medium Street, 24 m) / 6 (Large Street, 32 m) | 4 |
| Centre street | One-lane highway (one-way, 9 m), Country Road (small, 14 m), Small Street (16 m), two lanes for motor vehicles only (8 m) | Motor vehicles only |
| Tram track | None / Both / Right / Left: on the centre's flat approach, descent and tunnel stub, as on the full-width ramp. The side streets get none from this setting; lay it on them after placement with the Tram Track Tool | None |
| Catenary | Yes / No, as on the full-width ramp | Yes |
| Ground slope along | −20% to +20% in 1% steps, or Auto | Auto |
| Ground slope across | −20% to +20% in 1% steps, or Auto | Auto |
| Ramp length | 40–100 m in 2 m steps, or Auto, as on the full-width ramp (for the centre street) | Auto |
| Approach length | 30–50 m in 2 m steps, from the snap point to the descent's start | 30 m |
| Side street extension | 0–50 m in 1 m steps: how far the side streets run on beside the approach, in front of the descent's start; never past the snap point | 3 m |
| Tunnel stub length | 10–100 m in 10 m steps, as on the full-width ramp | 30 m |
| Portal cover length | 12–24 m in 1 m steps, as on the full-width ramp (from 6 m in front of the portal); the side streets end with it | 18 m |
| Retaining wall | 1.5m / 3.4m, as on the full-width ramp | 1.5m |
| Traffic side | Right-hand / Left-hand: set it to your game's driving side; it sets which way each side street runs, so the sidewalk is on the outside | Right-hand |

Tram track, Catenary, Centre street and the tunnel type can be changed after placement in the settings panel,
as on the full-width ramp. The Centre street can be changed to any street
whose walls and copings stay off the side streets; with a narrower
centre, the ground it frees beside its walls is graded from the copings
to the side streets, and the walls, copings and parapets start 3 m in
from where the approach street meets the trench. If the chosen centre
would reach the side streets, the panel says so and cannot confirm it. The side streets and the
centre's flat approach are ordinary streets once built and are not part
of the change; on sloped ground the approach's walls stay beside it as
placed.
The approach's track works as on the full-width ramp (see above).

Checked in the game with the test tool: placing the approach (every entry,
centre and wall), cars on the centre and on the side streets; the side
streets built as long as the walls and the portal cover together; the fork
and the merge drawn with the menu's Side street type; side streets laid as
S-curves from a street's end out to 12–16 m over 15–40 m, and a merge of
two one-lane side streets into a Medium Street.

## Compatibility

- Start a new game with this mod.
- Removing it gives a warning (`severityRemove: Warning`): placed ramps are
  constructions of this mod (`ramp.con` and `median.con`, with their own
  wall, coping and cover models), so a save that has them depends on the mod.
  The median's side streets, the descents' streets, the streets with a tram
  track (copies of the others) and the full-width ramp's street without
  sidewalks are this mod's street types; the other
  streets and the tunnel are vanilla types.
- Not `cosmetic`: it adds a construction, so the game treats it as a gameplay
  mod.
- The build-cursor grade, ground slope and tunnel floor lines wrap the game's construction
  action and keep the lines other mods add there (for example Construction
  Altitude Tooltip).
- No dependencies.

## Install

- mod.io: https://mod.io/g/transportfever3/m/road-tunnel-approach-full-width-median (or subscribe in the game's mod
  hub).
- Manually: the game loads a local mod only from a folder named exactly
  `road_tunnel_ramp_1` inside
  `<Steam>/userdata/<your id>/3493540/local/mods/`.
  - From the release zip: create that folder and extract the zip **into** it
    (the zip has no top folder of its own).
  - From GitHub: `git clone https://github.com/hummer98/tpf3-road-tunnel-approach road_tunnel_ramp_1`
    inside `local/mods/` (a different folder name will not load).
  - Then enable the mod in the game.

## Development

| File | Role |
|---|---|
| `content/road_tunnel_ramp/ramp.con.lua` | The construction: build-menu entry, parameters and the street templates with their widths |
| `content/road_tunnel_ramp/ramp.script.lua` | `updateFn`: the vertical profile, the portal position, edges (street / tunnel), walls, coping, portal cover, terrain alignment, cost and the snap point |
| `content/road_tunnel_ramp/ramp_geometry.lua` | The full-width ramp's body (profile, portal, edges, walls, coping, cover, terrain), shared with the median approach; no engine access |
| `content/road_tunnel_ramp/median.con.lua` | The Median Tunnel Approach construction: build-menu entry and parameters |
| `content/road_tunnel_ramp/median.script.lua` | Its `updateFn`: reads the menu and the tunnel resource, and builds with `median_geometry.lua` |
| `content/road_tunnel_ramp/median_geometry.lua` | The median's layout: the centre street choices, the entry table (side street types), where the side streets lie, and the result (the ramp body plus the side streets); no engine access |
| `content/road_tunnel_ramp/streets/` | The side streets (one and two lanes, sidewalk left / right; the one-lane right one also in the street menu) and their hidden tram copies (`median_*_tram`, `median_*_tram_electrified`, for the Tram Track Tool), the invisible wall-side decoration that keeps house plots off the trench side, and the full-width ramp's cars-only street |
| `content/road_tunnel_ramp/placed_mark.lua` | The mark a placed ramp gets (`rtr_placed`): which builds need it, the marked parameters and the one replacement the game script sends; no engine access of its own (the script hands in `api`) |
| `tools/e2e/placed_read.lua` | A read-only `tf3ctl eval` script that reads a placed ramp's mark and how its descent meets the approach (see [docs/e2e.md](docs/e2e.md)) |
| `tools/e2e/placed_scan.lua` | A read-only `tf3ctl eval` script that lists every ramp and median in the world with its mark and whether the mod would still send one (see [docs/e2e.md](docs/e2e.md)) |
| `content/road_tunnel_ramp/grade.lua` | Pure helpers for the cursor lines (steepest grade of the settings, the Max grade target's Auto length, the tunnel floor, ground slope fit, formatting), no engine access |
| `content/road_tunnel_ramp/ground_auto.lua` | The ground slopes' Auto: the encoding (1000 + slope, e.g. 1003.7 for +3.7%; 1000 alone is level), the step `rtr_grade.script.lua` runs on a timer to measure the ground under the cursor and write it into the menu, and the read port for a read-only `tf3ctl eval` (see [docs/e2e.md](docs/e2e.md)); no engine access |
| `content/mod.script.lua`, `content/road_tunnel_ramp/cover_setting.lua` | The mod setting Initial portal cover length (`mod.json` params): `runFn` adds a `loadConstruction` modifier that sets the Portal cover length slider's starting value (`defaultIndex`) in both constructions; no engine access in `cover_setting.lua` |
| `content/gui/rtr_grade.script.lua`, `rtr_grade.res.lua` | Adds the grade, ground slope and tunnel floor lines under the build cursor by wrapping `construction_react_util.getActionParams`: on build 40444 it wraps the action's `getProposalStringsFn`, on 40456 it puts `rtr_proposal.script` in `getProposalStringsScript` |
| `content/road_tunnel_ramp/settings_panel.lua`, `content/road_tunnel_ramp/tunnel_type.lua`, `content/gui/rtr_settings.res.lua`, `content/gui/rtr_settings.script.lua` | The settings panel in a placed ramp's window (a plugin of the base game's construction window): the draft, the price, the refusals and the read port in `settings_panel.lua` (no engine access), the rebuild and the booking in the script; the tunnel types in `tunnel_type.lua` (see [docs/e2e.md](docs/e2e.md)) |
| `content/road_tunnel_ramp/menu_memory.lua`, `content/rtr_menu_memory.gs.lua`, `content/rtr_menu_memory.script.lua` | The build menu's memory per save: `rtr_grade.script.lua` calls it each time the menu makes the ramp's or the median's action, puts the saved values back once per save and records changes in the GUI save data; the guiUpdate script only copies that data for a read-only `tf3ctl eval` (see [docs/e2e.md](docs/e2e.md)). Do not rename the `.gs.lua` file |
| `content/gui/rtr_proposal.script.lua` | The grade, ground slope and tunnel floor lines, and the script build 40456 calls for them (it calls the script that was there before, then adds ours); its only global is the `data()` the engine reads it by. The ground is read with `api.engine.terrain.getBaseHeightAt` |
| `content/road_tunnel_ramp/walls/aom_wall_box.msh`, `aom_slab_box.msh`, `aom_strip_box.msh` (each with its `.msh.blob`) | The meshes, made for this mod: each one box (x 0..1, y −0.225..0.225, z 0..1) stretched by the transforms, with texture coordinates set for its part's size: the wall box for a 4 m long, 6 m high wall piece (walls are stacked in boxes of about 6 m), the slab box for a 4 x 4 m cover piece 0.8 m thick (the cover is laid in pieces of about 4 m along and across, and the pattern runs on across the joints), the strip box for a 4 m coping 2.3 m wide |
| `content/road_tunnel_ramp/walls/wall.mdl`, `slab.mdl`, `strip.mdl` | The part models: the wall, the portal cover (slab), the coping and parapet (strip), each with its own mesh path and the base game's light concrete; written by `tools/wall_models.py`, which sets the mesh paths in one place. `concrete.mdl` is the wall model again under the file name an earlier development build used; the constructions do not place it |
| `tools/wall_models.py` | Writes the wall models (`--check` compares them with the files) |
| `tools/cover_range.py` | Writes the Portal cover length range (`LID_MIN`, `LID_MAX`, `LID_DEFAULT` in `content/road_tunnel_ramp/ramp_geometry.lua`) into `mod.json`'s mod setting and the ranges in this README, the mod.io texts and the changelog's Unreleased section; the sliders read it themselves. To change the lower end, change `LID_MIN` and run it (`--check` compares) |
| `strings.json` | Build-menu texts in the game's 13 languages; street names follow the base game's own |
| `tools/make_tram_templates.py` | Writes the tram copies of the streets (`content/road_tunnel_ramp/streets/tram_*`, 82 files: each street and descent with the track on both outer car lanes (two-way streets only), the last or the first, with or without catenary) from the base game's `street.zip` and the mod's own templates, and the side streets' tram copies (`median_*_tram*`, 8 files: the track on the car lane by the sidewalk, with or without catenary) (`--check` compares) |
| `_metadata/modinfo.json` | Name, summary and description for the game's mod list and the in-game mod.io upload (one text for all languages, so "English / 日本語") |
| `_metadata/0.png` | Cover image (required by the in-game uploader) |
| `docs/modio_description.md` | Description for the mod.io web page |
| `CHANGELOG.md` | Changes by version |
| `VERSION` | The version (`MAJOR.MINOR.PATCH`); `mod.json`'s `revision` is MAJOR * 10000 + MINOR * 100 + PATCH |
| `tools/package.py`, `tools/stage.py`, `tools/release.py` | The release zip, the in-game upload's staging copy, and a release (see below and [docs/release.md](docs/release.md)) |

Tests run offline with LuaJIT (no game needed; a few checks compare against
the installed game's `street.zip` and `base.mo` and are skipped without it):

```sh
luajit tests/run.lua
TMPDIR=<scratch dir> python3 -m unittest discover -s tests
```

Set `TMPDIR` to a scratch directory for the Python tests and the tools
below (they create temporary folders), not `/tmp` or `local/mods`.

`python3 tools/package.py` runs both test suites and builds
`dist/road_tunnel_ramp_1.zip` with only `mod.json`, `strings.json`,
`content/` and `_metadata/`. LICENSE stays out: the game's mod validation
rejects files without an allowed extension (README, CHANGELOG, docs, tests
and tools stay out too). It refuses to build without `_metadata/0.png`, with
a name over 50 characters or with a summary over 250 bytes (UTF-8; Japanese
is 3 bytes a character) in `_metadata/modinfo.json` (mod.io's limits).

`python3 tools/stage.py` copies the mod into the game's staging area
(`local/staging_area/road_tunnel_ramp_1`) for the in-game upload. Run it
(from the copy in `local/mods/` or a development clone; it finds the staging
area itself, or takes `--staging-area DIR`) while the game is stopped. It
refuses uncommitted changes, a missing cover and, after the first upload, an
unraised `revision`, and keeps the `_metadata/mod.io_fileid.txt` the game
writes at the first upload, which is what makes later uploads update the same
mod.io page. Use `--first-upload` for the first one.

`python3 tools/release.py patch|minor|major|X.Y.Z` (`--dry-run` first). It
writes `VERSION`, the revision and the changelog section, runs the tests,
commits `Release vX.Y.Z`, tags `vX.Y.Z`, builds
`dist/road_tunnel_ramp-vX.Y.Z.zip` and, with the `github` remote, pushes
the branch and that tag and creates the GitHub release with the section as
its notes. Then, with the game stopped, pull into the copy in
`local/mods/`, run `tools/stage.py` there and upload in game; the raised
revision is what lets `stage.py` accept the update. The tests fail when
`VERSION`, the revision and the changelog disagree.

## Credits

- The ramp's shape (eased vertical profile, portal position, walls, coping,
  portal cover and terrain cut) follows **Railway Tunnel Approach by Enivia**
  (mod.io 6497196), rescaled for roads. The code of this mod is written
  anew.
- The retaining-wall meshes (`content/road_tunnel_ramp/walls/aom_wall_box.msh`,
  `aom_slab_box.msh`, `aom_strip_box.msh`)
  are this mod's own, made for it; the walls use the base game's light
  concrete material. (Earlier development versions used the wall mesh and
  concrete material of Enivia's mod; they are no longer included.)

## License

[MIT](LICENSE) © 2026 hummer. The whole mod, the wall mesh included.

---

## 日本語

**道路地下進入路（Transport Fever 3）**

地上から地下の道路トンネルへ降りる道路のランプを、コンクリートの擁壁とポータル天蓋付きで建設します。平らな地面から道路を地下へ下ろす進入路が、1回の配置でできます。

2つ目の建設物 **道路中央の地下進入路** は、2車線の中央の道だけを地下へ下ろし、両側の一方通行の側道を地上に残します。道路の脇に町の建物が建つままです（[道路中央の地下進入路](#道路中央の地下進入路) を見てください）。

新しいゲームで始めてください。

### 機能

- 1つの建設物で、進入路をまとめて敷きます。平らな手前の道路、笠石付きの擁壁にはさまれた切り通しの下り坂、天蓋の付いたポータル、底のトンネル（10〜100 m、初期設定 30 m）です。まわりの地形も掘り下げてならします。
- 道路とトンネルはバニラのもの（トンネルはバニラの自動車用トンネル）なので、車両はふつうの道路と同じように通ります。下り坂の道路（次の項）、トラムの線路付きの道路（ほかの道路の写し）、下の車専用の道路だけは、この MOD のものです。
- 選んだ道路の歩道が残るのは、手前の平らな道路だけです。下り坂の始まりからトンネルまでは、同じ車線に両側 0.5 m の路肩が付いた、歩道のない道路になります（高速道路の広い路肩も 0.5 m になります）。道路トンネルに歩いて入る人はいないためです。線は手前の道路と同じです（街道は、縁石と歩道の舗装を描かない街道の線）。外した幅は擁壁にあてて、擁壁がその分だけ内側まで来るので、ランプの幅は広がりません。掘割の底から地面までの地形の段差は、擁壁とその上の帯の下に隠れます（擁壁 1.5 m では、上の帯に沿って細い溝が見えていました）。底のトンネルは選んだ道路に戻るので、そこから延ばすトンネルを同じ種類にできます（トラムの線路を付けたときは、底のトンネルは下り坂の道路のトラムの写しになるので、延ばすトンネルは別の種類になります）。2車線の車専用の道路には外す歩道がないので、擁壁 1.5 m では、上の帯に沿う細い溝が残ることがあります。
- 道路の種類は7つ。1車線高速道路（9 m）から街道（大）（32 m）まで。幅の広い道路を選ぶと、溝・擁壁・ポータル天蓋も広がります。
- 一覧の最後に8つ目として、2車線の車専用の道路（各方向 3.5 m の1車線、8 m）があります。両側に 0.5 m の路肩があり、歩道はなく、歩行者は通れません。同じ道路が、道路のメニューにも **車専用道路（2車線 歩道なし 幅8m）** としてあります（「街道（小）」の並び、側道の後）。ランプや道路中央の地下進入路の中央の道から、同じ道路で延長できます。
- 3本まで並べて敷けます。一方通行の高速道路では、上下線のそろった道路（2本）や 2+1（3本）になり、選んだ通行区分に合わせて各方向を正しい側に設置します。
- 下り坂の急さ（最大勾配。非常にゆるい 10% から非常に急まで5段階）と深さを、下のバーで選びます。ランプの長さはそれに合わせて自動で決まります。最大勾配と長さを配置カーソルの下に出します（「最大勾配: 19.9%（自動: 136m）」）。短く深いランプの急さが、建てる前にわかります。
- 配置カーソルの下に、地下のトンネルの終わりの底の高さと深さも出します（「トンネル底: 標高 34.0 m（深さ 18 m）」）。自分で延ばすトンネルの高さを合わせるのに使えます。
- 傾斜地にも設置できます。ランプ方向と横方向の地面の勾配を設定すると、擁壁・笠石・ポータル天蓋と脇の土手がその勾配に沿い、下り側で浮き上がりません。カーソルの下の地面の勾配を測って、同じ単位で配置カーソルの下に出します（「地面の勾配: 縦断 +6.0%、横断 -4.0%」）。2つの設定が自動（初期設定）のときは、カーソルを動かすあいだ、ランプを設置する位置（道路の端に吸い付いたときはその位置）の勾配が設定に入ります。行の終わりに、建てる勾配が出ます（「（自動: 縦断 +6.0%、横断 -4.0%）」）。

### 設置のしかた

- 建設メニュー：**道路 > 道路建設 > 道路地下進入路**。
- **既存の道路の端に接続（スナップ）** して設置します。接続点は手前の平らな道路の始まりで、ランプはその道路の端から先へ延びます。
- 底のトンネルの先は接続点になっていて、自分で敷いたトンネルをつなげられます。
- 並べて敷いたときに既存の道路へ接続するのは1本だけです（一方通行の高速道路では「進行方向」で選んだ向きの車道）。残りは端が開いたままなので、手で接続します。

### 設定（建設メニュー）

建設メニューの順に並べています。最大勾配・地下深度・並列車道数・進行方向は画面の左下のバーに、ほかは設定ウィンドウにあります。

| 設定 | 値 | 初期設定 |
|---|---|---|
| 最大勾配 | 10%（非常にゆるい）・15%（ゆるい）・20%（ふつう）・28%（急）・最短（非常に急）。O／P で切り替えます。下り坂のいちばん急な所の勾配の目標で、ランプの長さが自動のとき、長さがこれで決まります | 20% |
| 地下深度 | 13〜25 m、1 m 刻み（13 m あればトンネルの天井の上に土が残ります） | 16 m |
| 並列車道数 | 1本・2本・3本（車道の間は 2 m） | 1本 |
| 進行方向 | トンネルへ下る／トンネルから上る。一方通行の高速道路だけ。接続する車道の交通の向きを選びます | トンネルへ下る |
| 道路種類 | 1車線高速道路（一方通行・9 m）、田舎道（小）（14 m）、街道（小）（16 m）、2車線高速道路（一方通行・18 m）、田舎道（中）（22 m）、街道（中）（24 m）、街道（大）（32 m）、2車線 車専用（歩道なし・8 m） | 街道（小） |
| トラム線路 | なし／両方／右／左。手前の平らな道路・下り坂・底のトンネルに、同じ車線でトラムの線路を通します。両方：各方向の外側の車線（バニラのトラム線路付きの道路と同じ。一方通行の高速道路では外側の車線）。右・左：トンネルを向いて、その側の車線だけ（一方通行の高速道路では、車の進む向きに見て）。どの車線になるかは「通行区分」で決まります。歩道のある道路では、ゲームが手前の平らな道路の両方向の外側の車線に線路を付けるので、建設の直後に MOD が手前の道路を敷き直し、選んだ側の車線だけに線路を残します（手前の道路は建設後ふつうの道路です）。ゲームが敷き直しを断ったときは両方向に付いたままになり、要らない側の線路は道路のツールで外せます | なし |
| 架線 | あり／なし。トラムの線路の上の架線。なしでは、架線の要らないトラムだけが走れます。線路がないときは効きません | あり |
| 地面の縦断勾配 | −20〜+20%、1% 刻み、自動（いちばん最後の選択肢）。トンネルへ向かって上る地面が＋（下る地面は−）。自動では、ランプを設置する位置の地面の勾配を 0.1% 刻みで使います（読めない所では 0%） | 自動 |
| 地面の横断勾配 | −20〜+20%、1% 刻み、自動（いちばん最後の選択肢）。トンネルを向いて右側が高いと＋（左側が高いと−）。自動は縦断と同じ | 自動 |
| ランプの長さ | 40〜100 m、2 m 刻み、自動（いちばん最後の選択肢）。長さを選ぶとそのまま使われます（勾配の行に、その長さでの急さが出ます）。自動では、深さに対して、いちばん急な所が最大勾配以下になる最短の長さになります（配置カーソルの下の勾配の行に「（自動: 136m）」のように出ます）。道路種類と深さに対してゲームが受け付ける長さより短くはならず、最長 400 m です | 自動 |
| 手前の道路の長さ | 6〜50 m、2 m 刻み。下り始めるまでの平らな道路（接続点から） | 20 m |
| 地下トンネル長 | 10〜100 m、10 m 刻み。降下の終わりから先の地下トンネル。ここに自分のトンネルを接続します。建設メニューだけで設定します。1.3 以前に設置したランプは 30 m のまま | 30 m |
| ポータル天蓋の長さ | 12〜24 m、1 m 刻み。ポータル天蓋の全体の長さで、天蓋はいつも坑口の 6 m 手前から始まります。18 m で坑口から 12 m 先まで。いちばん短くしても、ゲームのトンネルの坑口の上の面は天蓋で隠れます | 18 m（下の MOD の設定で変えられます） |
| 擁壁の幅 | 1.5m／3.4m。片側の、道路の縁から擁壁の上の外の縁まで。1.5m：道路の縁にじかに接して厚さ 1.0 m の壁と幅 0.5 m の上の帯、壁の上に地面から 1.1 m の壁高欄（車線の脇の余白は、道路の型の歩道か路肩）。3.4m：幅の広い擁壁で、0.4 m あけて厚さ 1.2 m の壁と、その外へ 1.8 m 張り出す笠石。下り坂の区間では、外した歩道の分だけ壁が厚くなり（たとえば「街道（小）」の脇では 1.0 m でなく 3.5 m）、外の縁は変わりません。ポータル天蓋の幅も擁壁に合わせます | 1.5m |
| 通行区分 | 右側通行／左側通行。ゲームの通行区分に合わせます。一方通行の高速道路を並べたときだけ効きます | 右側通行 |

道路種類・トラム線路・架線・トンネルの種類は、設置した後でも変えられます。設置したランプ（またはその下の地下トンネル）をクリックし、ウィンドウの **進入路の設定** で選びます。選んだだけでは何も変わらず、**確定** でランプを建て直します。ボタンに出る費用は、建て直しの手数料（ランプの値段の 10%。ゲームが撤去にかける費用と同じ）です。これらの設定でランプの値段は変わりません。ゲームが建て直しを断ったときは、理由を出し、費用はかからず、ランプと選んだ値はそのまま残ります。トンネルの種類は岩のトンネル（初期設定）とコンクリートのトンネルで、コンクリートは 1970 年から選べます（バニラと同じ年）。年で選択肢を隠せないため、建設メニューにはありません。建て直すのはランプだけです。手前の平らな道路は建設後ふつうの道路で、道路の種類はそのまま残ります。設置した直後に、MOD が一度だけランプを自動で建て直して「設置済み」の印を付けます。この印で、後の建て直しから手前の道路を外します。道路の種類は道路のツールで、トラムの線路はトラム線路ツールで変えてください。並べて敷いたランプでは、幅が変わると車道の位置が動くので、前に敷いた手前の道路とつながらなくなります。

- トラム線路の設定を変えても、手前の道路の線路は変わりません。「なし」から線路ありにしたときは、手前の道路にトラム線路ツールで線路を敷いてください。線路ありから「なし」にしたときは、手前の道路の線路が残るので、要らなければ外してください。右か左を選び、手前の道路に両側の線路が残っているときだけ、設置の直後と同じく、MOD が反対側の線路を外します。トラム線路ツールは両側に線路を敷くので、右か左にするときは、線路を敷いてから、設定のパネルで右か左を確定してください（すでに選んであるときは、別の値を確定してから、もう一度右か左を確定します。パネルは変更があるときだけ建て直します）。

最大勾配は、およそ 1.5 × 深さ ÷ 長さ です（深さ 16 m・長さ 100 m で 24%）。「街道（小）」での自動の長さ：

| 深さ | 非常にゆるい 10% | ゆるい 15% | ふつう 20% | 急 28% | 非常に急 |
|---|---|---|---|---|---|
| 13 m | 196 m | 130 m | 98 m | 70 m | 56 m |
| 18 m | 270 m | 180 m | 136 m | 98 m | 68 m |
| 25 m | 376 m | 250 m | 188 m | 134 m | 94 m |

ゲームは 40% より急な道路を受け付けません（向きによっては 40% ちょうども受け付けません）。非常に急は、ゲームが受け付けるいちばん短い長さで、最短の長さで 40% ちょうどになる所は 2 m 長くしています（平らな地面で 1本のときに測った値です。2本・3本並べたときと傾斜地でも同じ表を使いますが、そこでは測っていません）。50 m から 94 m で、2車線高速道路の浅い所はもっと長くなります（13 m で 72 m）。ほかの段も、これより短くはなりません。自動の長さは設置したときに決まり、設置したランプの長さは後から変わりません。1.4 以前に設置したランプは、建てたときの長さと坂の形のままです。

傾斜地では、2つの地面の勾配の設定を自動のままにします。配置カーソルを動かすあいだ、ランプを設置する位置（道路の端に吸い付いたときはその位置）の地面の勾配が設定に入り、「地面の勾配」の行の終わりに、建てる勾配が出ます（「（自動: 縦断 +6.0%、横断 -4.0%）」）。設置したランプは、建てたときの勾配のままです。擁壁・笠石・ポータル天蓋がその勾配に沿い、天蓋の脇と先の地面もその勾配に合わせて土手を作ります。ポータルの位置は、その勾配から（ポータル天蓋の低い側の端で）測ったトンネルの上の土の厚さで決まります。道路そのものは接続先の道路と同じ高さで水平のままなので、勾配を入れたときは手前の道路にも接続点から擁壁と笠石が付き、その間の地面を道路の高さまで削るか盛ります。ランプの深さで潜りきれないほど急な下り坂では、下り坂全体が切り通しのままになり、ポータル天蓋と、坑口から 30 m 先までのトンネルの上の地面は、底のトンネルより上に保たれます（天蓋が短いときは、その先を板のない盛土にします）。擁壁・笠石・土手は掘割の始まりから天蓋まで盛土として上がっていきます（急な坂ほど大きな盛土になるので、そういう地面には長いか深いランプが向いています）。

ポータル天蓋は坑口の 6 m 手前から始まり、「ポータル天蓋の長さ」だけ延びて、トンネルの天井の上の土がいちばん薄い入口近くを覆います。天蓋の脇の土手と、天蓋の下に保つ地面も、天蓋の端で終わります。底のトンネルの長さ（地下トンネル長）は、天蓋の長さによらず変わりません（1.0.0 の天蓋は、いつも全体 36 m、坑口から 30 m 先まででした）。

MOD の設定（新しいゲームを始めるときの MOD の設定）：**ポータル天蓋の長さの初期値**。12〜24 m、初期設定は 18 m。2つの建設物の「ポータル天蓋の長さ」のスライダーが、新しく設置するときにこの値から始まります。設置したものの長さは変わりません。

建設メニューの設定は、セーブごとに記憶されます。ランプと道路中央の地下進入路のそれぞれについて、全部の設定（自動も含む）がセーブに保存され、セーブを読み込んでその建設物を選ぶと元に戻ります。新しいゲームでは上の初期設定から始まります。ポータル天蓋の長さを一度記憶したセーブでは、MOD の設定より記憶した長さが使われます。

### 道路中央の地下進入路

建設メニュー：**道路 > 道路建設 > 道路中央の地下進入路**（道路地下進入路のすぐ後）。全幅のランプと同じく道路の端に接続して設置するか、空き地に設置します。どちらでも、側道は自分でつなぎます。

町の道路の幅いっぱいに地下進入路を作ると、その脇は道路にならず、建物が建ちません。この建設物は、道路の中央だけを地下へ下ろします。2車線の中央の道が、全幅のランプと同じ下り坂・擁壁・笠石・ポータル天蓋・土手・底のトンネルで地下の道路トンネルへ下り、両側には一方通行の側道が地上に残ります。

初期設定で長さだけ 100 m、側道の延長を 0 m にしたとき（入口 4、車専用の中央、擁壁 1.5 m、手前 30 m。初期設定の延長 3 m では側道は x = -3 から）の平面図は、英語の節の図を見てください（全体の幅はつなぐ「街道（中）」と同じ 24 m。側道の中心は中心線から ±8.75 m、外の縁は ±12 m、笠石と天蓋の外の縁と側道の内の縁は ±5.5 m、側道は下り坂の始まり（x = 0）から天蓋の終わり（x = 77）まで）。側道は道路につながっていません。手前の分かれ目と、遠い端の先の合流は、ふつうの道路で自分で引きます（下を見てください）。

- 中央の道：全幅のランプの2車線の道から選びます。「街道（小）」、「田舎道（小）」、1車線高速道路（一方通行。「進行方向」を見てください）、「2車線 車専用 歩道なし」（初期設定、8 m）。手前の平らな道路は、全幅のランプと同じく、ふつうの道路として手放します（両端とも、つなげる端です）。下り坂・トンネル・底のトンネルは建設物に残り、擁壁の脇には何も建ちません。全幅のランプと同じく、「街道（小）」「田舎道（小）」と高速道路の中央の下り坂は歩道のない道路になり、その幅は擁壁にあてます。側道の位置は変わりません（4車線の道に設置したときの全体の幅は 24 m のままです）。
- 擁壁：1.5 m（初期設定）か 3.4 m。全幅のランプと同じです。側道は擁壁の上の外の縁に合わせて外へずれます。
- 側道：両側に1本ずつ。一方通行で、歩道は外側だけです。笠石とポータル天蓋にぴったり付けて（その下の地面は側道と同じ高さに保ちます）、擁壁とポータル天蓋の脇を、その長さだけまっすぐに延びます。下り坂の始まり（x = 0）から天蓋の終わり（坑口の 6 m 手前 ＋ ポータル天蓋の長さ。長さ 100 m で 77 m、長さ 40 m で 38 m）までで、ランプの長さ・深さ・地面の勾配・天蓋の長さに合わせて長さが変わります。**側道の延長**（0〜50 m、初期設定 3 m）の分だけ、x = 0 より手前にも手前の道路の脇を延びます（接続点は越えません）。建設が終わると、ふつうの道路として手放され（両端とも、つなげる端です）、町は側道の外側に建物を建てます。擁壁の側には、区画ができないようにする見えない飾りが付いています。街灯（柱の上に灯りの付いた型。縁石の近く）・消火栓・ごみ箱は歩道の側だけに立ちます。各側道の向きは「通行区分」で決まります。
- 入口の道：進入路が受け持つ町の道を、車線の数で選びます。**2**（「街道（小）」16 m）と **4**（「街道（中）」24 m、初期設定）は、側道が各1車線（6.5 m：壁側の空き 1.5 m、車線 3.5 m、歩道 1.5 m。入口 4 では全体が「街道（中）」と同じ 24 m）。**6**（「街道（大）」32 m）は、側道が各2車線（11.5 m：壁側の空き 1.75 m、4 m × 2、歩道 1.75 m）。中央はどれも各方向1車線です（高速道路では一方通行）。
- 分かれ目と合流：自分で引きます。本当は、4車線の道の前後にそのままきれいにつながる、ひとまとまりの形にしたかったのですが、どうやってもできませんでした。すみませんが、ここは自分で引いてください。道路の端に接続して設置したときは、手前の道路がそこから始まり、側道の手前の端はそこから「手前の道路の長さ」（30〜50 m）から「側道の延長」を引いた長さだけ先にあるので、その端から各側道へ S 字の道路を引く余地があります。空き地に設置したときは、手前の道路の始まりと側道の両端が、どれもつなげる端です。手前の道路はふつうの道路なので、撤去して別の形の分かれ目を引くこともできます。
  - 1車線の側道は、道路のメニューにも **側道（片側歩道の一方通行）** としてあります（「街道（小）」の並び、バニラの一方通行の後）。交通の向きに引くと歩道は右になり、右側通行では掘割のどちら側でも外側になります。側道と同じく、左側（歩道の無い側）には建物が建ちません。
  - 傾斜地（地面の勾配のどちらかが 0% でない）では、手前の道路の両脇にも接続点から擁壁と笠石が立ち、接続点からの S 字の通り道をふさぎます。分かれ目は接続点より手前で引くか、手前の道路を撤去してから引いてください。
  - 入口 6 の側道は 2 車線です。メニューの側道は 1 車線なので、ふつうの道路でつないでください。
- 傾斜地：全幅のランプと同じ2つの地面の勾配の設定を使います（初期設定の自動も同じく、設置する位置の地面を測ります）。擁壁・笠石・ポータル天蓋・土手が全幅のランプと同じく沿い、側道も沿います。下り坂の地面では、擁壁の脇の土手が勾配の面より高くなるので、側道はそこでは土手の高さに合わせて 5 m ごとに折れます。中央の道は接続先の道路と同じ高さのままです。
- 配置カーソルの下に、全幅のランプと同じく最大勾配・測った地面の勾配・トンネル底を出します。

側道の中心線の、中心線からの距離（笠石の外の縁＋側道の幅の半分）：

| 中央の道 | 入口 2・4、擁壁 1.5 m | 3.4 m | 入口 6、擁壁 1.5 m | 3.4 m |
|---|---|---|---|---|
| 車専用（8 m） | 8.75 m | 10.65 m | 11.25 m | 13.15 m |
| 高速道路（一方通行、9 m） | 9.25 m | 11.15 m | 11.75 m | 13.65 m |
| 田舎道（小）（14 m） | 11.75 m | 13.65 m | 14.25 m | 16.15 m |
| 街道（小）（16 m） | 12.75 m | 14.65 m | 15.25 m | 17.15 m |

建設メニューの順に並べています。最大勾配・地下深度・進行方向は画面の左下のバーに、ほかは設定ウィンドウにあります。

| 設定 | 値 | 初期設定 |
|---|---|---|
| 最大勾配 | 10%（非常にゆるい）〜最短（非常に急）（全幅のランプと同じ） | 20% |
| 地下深度 | 13〜25 m、1 m 刻み | 16 m |
| 進行方向 | トンネルへ下る／トンネルから上る。中央が高速道路のときだけ | トンネルへ下る |
| 入口の道 | 2（「街道（小）」16 m）／4（「街道（中）」24 m）／6（「街道（大）」32 m） | 4 |
| 中央の道 | 1車線高速道路（一方通行・9 m）、田舎道（小）（14 m）、街道（小）（16 m）、2車線 車専用（歩道なし・8 m） | 車専用 |
| トラム線路 | なし／両方／右／左。中央の道の手前の平らな道路・下り坂・底のトンネルに、全幅のランプと同じく通します。側道にはこの設定では付きません。設置した後で、トラム線路ツールで敷きます | なし |
| 架線 | あり／なし（全幅のランプと同じ） | あり |
| 地面の縦断勾配 | −20〜+20%、1% 刻み、自動 | 自動 |
| 地面の横断勾配 | −20〜+20%、1% 刻み、自動 | 自動 |
| ランプの長さ | 40〜100 m、2 m 刻み、自動（全幅のランプと同じ。中央の道路に対して） | 自動 |
| 手前の道路の長さ | 30〜50 m、2 m 刻み。接続点から下り坂の始まりまで | 30 m |
| 側道の延長 | 0〜50 m、1 m 刻み。側道を下り坂の始まりより手前に、手前の道路の脇へ延ばす長さ。接続点は越えません | 3 m |
| 地下トンネル長 | 10〜100 m、10 m 刻み。全幅のランプと同じ | 30 m |
| ポータル天蓋の長さ | 12〜24 m、1 m 刻み（全幅のランプと同じ。坑口の 6 m 手前から）。側道も天蓋の端で終わります | 18 m |
| 擁壁の幅 | 1.5m／3.4m（全幅のランプと同じ） | 1.5m |
| 通行区分 | 右側通行／左側通行。ゲームの通行区分に合わせます。各側道の向きが決まり、歩道が外側になります | 右側通行 |

トラム線路・架線・中央の道・トンネルの種類は、全幅のランプと同じく、設置した後に設定のパネルで変えられます。中央の道は、擁壁と笠石が側道にぶつからない道なら、どれにでも変えられます。狭めたときは、擁壁の脇に空いた地面を笠石の脇から側道の高さまでならし、擁壁・笠石・壁高欄は、手前の道路との継ぎ目から 3 m 奥で始まります。側道にぶつかる道を選んだときは、パネルが理由を出し、確定できません。側道と中央の手前の平らな道路は建設後ふつうの道路なので、変わりません。傾斜地では、手前の道路の脇の擁壁も設置したときの位置のままです。手前の道路の線路の扱いは、全幅のランプと同じです（上を見てください）。

ゲームで（試験用のツールで）確認したもの：進入路を設置できること（入口・中央の道・擁壁の全部の組み合わせ）、中央と側道を車が通ること、道路の端から S 字の側道を 15〜40 m で 12〜16 m まで開けること、1車線の側道 2 本を「街道（中）」に合流できること、擁壁と天蓋を合わせた長さで側道が建つこと、メニューの側道の型で分かれ目と合流を引けること。

### 互換性

- 新しいゲームで始めてください。
- 外すときは警告が出ます（`severityRemove: Warning`）。設置したランプはこの MOD の建設物（`ramp.con` と `median.con`、その擁壁・笠石・天蓋のモデル）なので、それがあるセーブはこの MOD に依存します。道路中央の地下進入路の側道と、下り坂の道路と、トラムの線路付きの道路（ほかの道路の写し）と、全幅のランプの車専用の道路は、この MOD の道路です。ほかの道路とトンネルはバニラのものです。
- `cosmetic` ではありません。建設物を加えるので、ゲームはゲームプレイに関わる MOD として扱います。
- 配置カーソルの最大勾配・地面の勾配・トンネル底の行は、バニラの建設アクションを包んで追加しています。他の MOD（Construction Altitude Tooltip など）が同じ場所に追加する行はそのまま残ります。
- 依存する MOD はありません。

### 導入

- mod.io：https://mod.io/g/transportfever3/m/road-tunnel-approach-full-width-median（ゲーム内の MODハブからも購読できます）。
- 手動：ゲームは `<Steam>/userdata/<ID>/3493540/local/mods/` の中の、名前がちょうど `road_tunnel_ramp_1` のフォルダからだけ読み込みます。
  - リリースの zip から：そのフォルダを作り、その**中に** zip を展開します（zip には外側のフォルダがありません）。
  - GitHub から：`local/mods/` の中で `git clone https://github.com/hummer98/tpf3-road-tunnel-approach road_tunnel_ramp_1` とします（別のフォルダ名では読み込まれません）。
  - そのあとゲーム内で有効にします。

### 開発

ファイルの役割とテスト・パッケージの手順は、英語の「Development」の節を見てください。テストは `luajit tests/run.lua` と `TMPDIR=<スクラッチ> python3 -m unittest discover -s tests`、zip は `python3 tools/package.py`、ステージングは `local/mods/` のコピーで、ゲームを止めて `python3 tools/stage.py`（最初は `--first-upload`）です。天蓋の長さの下限を変えるときは、`content/road_tunnel_ramp/ramp_geometry.lua` の `LID_MIN` を直して `python3 tools/cover_range.py` を走らせます（`mod.json` の MOD の設定と、文の中の範囲を書き直します）。版は `VERSION`、変更は `CHANGELOG.md` の `## [Unreleased]` に書き、release は開発用の clone で `python3 tools/release.py patch|minor|major|X.Y.Z` です（手順は [docs/release.md](docs/release.md)）。

### クレジット

- ランプの形（なめらかな縦断の形、ポータルの位置、擁壁、笠石、ポータル天蓋、地形の掘り下げ）は、**Enivia さんの Railway Tunnel Approach**（mod.io 6497196）にならい、道路向けに作り直しました。コードはこの MOD のために書いたものです。
- 擁壁のメッシュ（`content/road_tunnel_ramp/walls/aom_wall_box.msh`、`aom_slab_box.msh`、`aom_strip_box.msh`）は、この MOD のために作ったものです。素材はバニラのコンクリートを使います。（開発中の版では Enivia さんの MOD の擁壁のメッシュとコンクリートの素材を使っていましたが、今は入っていません。）

### ライセンス

[MIT](LICENSE) © 2026 hummer。擁壁のメッシュを含め、MOD の全体が対象です。
