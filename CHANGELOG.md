# Changelog

All notable changes to Road Tunnel Approach are recorded here. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the
mod uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html). The
mod's `revision` in `mod.json` is MAJOR * 10000 + MINOR * 100 + PATCH.

The first public release is 1.0.0 (`revision` 10000).

## [Unreleased]

## [1.5.0] - 2026-12-17

### Added
- **Side street extension** (Median Tunnel Approach, settings window):
  how far the two side streets run on in front of the trench start, beside
  the approach street, 0–50 m in 1 m steps, 3 m initially (0 m ends them at
  the trench start, as before). Never past the approach street's far end
  (the snap point): a longer value is cut there. The extension is laid as
  the side streets are (same street, direction and height, straight, its
  ground held level with it, its ends free); the walls, coping and portal
  cover do not move. A median placed before this setting reads it as 3 m.
- **Max grade**, in the bottom bar (O / P step it, as they stepped the
  length): a target for the steepest grade of the descent in five steps,
  Very gentle 10%, Gentle 15%, Normal 20% (initial setting), Steep 28% and
  Very steep (the shortest length the game accepts, the 1.4 Auto). With
  Ramp length on Auto the ramp gets the shortest length, in 2 m steps,
  that keeps the target for the depth: for a Small Street 98 / 136 / 188 m
  at Normal and 13 / 18 / 25 m deep, up to 376 m at Very gentle and 25 m.
  Never shorter than the game accepts for the street and depth, and at
  most 400 m. The grade line under the build cursor shows the grade and
  the length ("Max grade: 19.9% (Auto: 136m)"). Both constructions have it.
  The slider shows only the grade (10%, 15%, 20%, 28%, Shortest); the
  words are in its tooltip.
- **Tunnel floor line** under the build cursor (both constructions): the
  elevation of the tunnel floor where the tunnel stub ends and the depth
  ("Tunnel floor: elevation 34.0 m (depth 18 m)"), to line up your own
  tunnel with it.
- The cars-only street (two lanes, no sidewalk, 8 m; the full-width
  ramp's eighth street type and the median approach's centre) is in the
  street menu as **Motor vehicle street (two lanes, no sidewalk, 8m)**,
  with the country roads after the small country road, with the country
  road's icon, to go on with the same street from the ramp. Its name and
  description in every language now name the street rather than the
  tunnel approach.
- **Country-look side streets**: a Median Tunnel Approach whose centre is
  a highway, a country road or the cars-only street lays side streets in
  the country road's look (white edge lines, no curb, a flat sidewalk),
  the same width and lanes as the town ones; a town street centre keeps
  the town side streets. The right-hand one is in the street menu with
  the country roads as **Side street (country, one-way, one sidewalk)**,
  to join them by hand. The type is the one laid at the first build: a
  placed ramp whose centre is changed keeps its side streets.

- **Approach settings panel** in a placed ramp's window (both
  constructions; click the ramp or the tunnel stub under it): Street type
  (Centre street), Tram track, Catenary and the tunnel type. Picking a
  value changes nothing; **Confirm** rebuilds the ramp, with its price on
  the button: what the game itself charges for the rebuild, worked out
  before it is sent, and charged once (a tram, catenary or tunnel change
  can cost nothing; if the price has changed by the click, the new one is
  shown first and the next click confirms it). A refused rebuild shows the game's reason,
  charges nothing and keeps the ramp and the picked values; a centre
  street that would reach the side streets cannot be confirmed. A street
  change the game would refuse (one that does not fit the width of the
  connected street, or a combination the game does not accept) is not
  sent: the street goes back to the built one and the panel says to remove
  the approach and build it again.
- **Tunnel type**: Rock tunnel (initial setting, as before) or Concrete
  tunnel, from 1970 as in the base game, in the settings panel only (the
  build menu cannot hide a choice before its year). Only the tunnel's look
  changes; the trench, cover and depth stay.

### Changed
- **The ramp's shape no longer follows the ground's slope**: on any ground
  it is laid from the height of the point it is placed at (the street end
  it snaps to), exactly as 1.4 laid it with both ground slopes at 0%, and
  the ground is cut or filled to it as for an ordinary street: a trench
  where the ground is higher, an embankment where it is lower. Past the
  portal cover the ground over the tunnel stub is filled up where it is
  lower, so on downhill ground the stub stays under ground (both
  constructions).
- **No walls beside the approach street**: on sloped ground 1.4 also stood
  retaining walls and coping beside the flat approach street from the snap
  point; the approach is now an ordinary street with nothing beside it.
- **Median Tunnel Approach: one straight side street per side** on any
  ground, level with the snap point, so a side street is one piece to
  bulldoze (on downhill ground 1.4 laid it in 5 m pieces).
- **The side streets have no curb**, so none stands along the coping on
  the wall side; the sidewalk side has none either (the four
  one-sided-sidewalk side streets, with or without tram track). Their
  outer border is the highway's (`new_highway_border.mtl`).
- **The country, highway and cars-only ramp streets are marked as country
  roads** (`country = true`, as the base country roads and highways), as
  are their country-look side streets, so the ramp, its side streets and
  the roads they meet carry the same mark.
- **The side streets have no street lights**: where a side street meets
  the town street, the light on the inside of the curve stood in the
  crossing, on the town street's tram track. Fireplugs and bins stay.
- **Street type, Tram track and Catenary left the game's own settings list
  of a placed ramp**: that list rebuilt the ramp on every click, with no
  confirm and no price; the settings panel replaces it.
- **Ramp length moved to the settings window** (40–100 m or Auto, Auto
  initially; a chosen length is built as it is). The depth stays in the
  bottom bar. The length's tooltip explains Auto by the Max grade (all
  languages).
- **The bottom bar now holds the settings tried while placing**, the same
  on both ramps: Max grade, Underground depth, Parallel streets (full-width
  ramp only) and Traffic direction. The settings window starts with the
  street and its tram track, as in the placed ramp's settings panel, then
  the fine adjustments (the Median's Side street extension right after the
  Approach length).
- **Traffic direction values renamed from Into tunnel / Out of tunnel to
  In / Out** (ja 入口 / 出口, short words in every language): the bottom
  bar gives each value a fixed 50 px, so the long names were cut to the
  same "Tunn…". The tooltip says which is which in most languages.
- **Parallel streets values renamed from Single / Double / Triple to
  1 / 2 / 3** (ja / ko / zh keep 1本, 1개, 1 条 and so on): the bottom bar
  cut them to "Singl" / "Doubl"; the title Parallel streets gives the unit.
  The Traffic direction tooltip names the 2 and 3 layouts by the new labels.
- **O / P now step the Max grade, not the length**: P makes the ramp
  steeper (so shorter with Auto), where in 1.4 it made it longer.
- **Slope curvature removed**: new ramps always have the Normal shape;
  the Max grade replaces it. Ramps placed with 1.4 or earlier keep their
  length and shape, and are rebuilt with them.
- The build menu's memory from 1.4 keeps a remembered length (moved to the
  settings window's slider; a remembered Auto stays Auto); the Max grade
  starts on Normal.

### Removed
- **The two ground slope settings** (Ground slope along and across, since
  1.0.0) and the **ground slope line** under the build
  cursor, in both constructions. A ramp placed with a ground slope set gets
  the level shape when it is rebuilt (by the settings panel, for example),
  and a median approach's old side streets may then not meet it: **re-place
  ramps that were placed on a slope.** The build menu's remembered ground
  slopes are ignored.

### Fixed
- **Approach length starts at 6 m**: a 4 m approach (the slider's first
  option since 1.2.3) could not be built with any grade or curve, and
  neither could 5 m; 6 m and longer can. The slider now goes from 6 m to
  50 m in 2 m steps, 20 m initially as before, and a shorter value (the
  menu's remembered setting) builds a 6 m approach.
- **The trench walls no longer stick into the tunnel's stone portal
  frame**: where they meet the frame they end at its face, 2.15 m before
  the portal; the part above the frame, and the part of a wide wall
  beside it, still run on to the portal (both constructions).
- **No more bare earth between the portal cover and the tunnel frame**: a
  concrete panel of the cover's material now stands on the frame's top,
  just behind its front, from wall to wall, up into the cover (Rock and
  Concrete tunnels, both constructions).
- **No ridge of earth across the approach street at the trench start**: on
  ground rising toward the ramp a ridge stood across the street just in
  front of the trench (about 1 m on a 5% slope, 4 m on 20%). The whole
  approach street is now cut down to the street, across its width only, so
  the preview shows it level too, as the placed ramp is; level and falling
  ground stay as they were (both constructions).

## [1.4.1] - 2026-12-11

### Fixed
- **Ramps on Auto length can now be built at every heading**.
  Some combinations of street type, slope curvature and depth could not be
  placed when the ramp was turned at a slant, even on flat ground: the game
  said the grade was too steep. Their Auto length built a grade of exactly
  40%, the game's limit, which the game took at some headings and not at others. These
  7 combinations are now 2 m longer (Normal curvature at 16 m depth on all
  street types but the Two-Lane Highway and the Large Street, and Shallow at
  16 m on "Two lanes, motor vehicles only"); every other Auto length is
  unchanged. The Median Tunnel Approach uses the same lengths.

## [1.4.0] - 2026-12-10

### Added
- **Ramp length and underground depth can be changed with keys while
  placing**: the length with O / P and the depth with the two keys after them
  (the game's construction option keys). Both sliders moved to the bottom
  bar, where those keys reach them; a key press moves one option and stops
  at the ends. Ramps placed before keep their length and depth.
- **Ramp length "Auto"**, the last option of the length slider and the
  initial one: the shortest length the game accepts for the street type,
  slope curvature and depth, from a table measured in the game on flat
  ground. The grade line under the build cursor shows the length it builds
  ("(Auto: 76m)"). Where the game refused even 100 m (Steep from 24 m, Very
  steep from 22 m, the Two-Lane Highway with Shallow from 20 m) the length
  is extrapolated past 100 m, up to 118 m. A placed ramp keeps the length
  Auto built, so changing its street type later does not move the portal.
- **Tunnel stub length**, 10–100 m in 10 m steps (30 m initially), in the
  construction menu of both constructions: the underground tunnel past the
  foot of the descent, where your own tunnel connects. Ramps placed before
  keep 30 m.
- **The build menu remembers its settings per save**, for the ramp and the
  median approach each on its own (all settings, Auto included): they come
  back after loading the save and choosing the construction. Once
  remembered, the Portal cover length no longer starts from the mod
  setting.

### Changed
- **Underground depth in 1 m steps** (13–25 m, was 0.5 m steps), so each key
  press or slider notch changes it by a whole metre. Ramps placed before at a
  half metre (for example 16.5 m) keep that depth, also when rebuilt.

## [1.3.2] - 2026-12-09

### Fixed
- **Ramps in a save started with version 1.2 or earlier now get the placed
  mark when the save is loaded**, so they no longer need to be removed and
  placed again before changing them in the settings window. Such saves kept
  the mod's old event list, so the 1.3 mark was never added there. The mod now
  renews its events at every load and, in the first seconds of play after
  loading, marks such ramps one at a time. A ramp whose tram track is set to
  one side but still has it on both sides then has it trimmed, as a new ramp
  does.

## [1.3.1] - 2026-12-08

### Changed
- **Median Tunnel Approach: Centre street can be changed after placement**, to
  any street whose walls and copings stay off the side streets. The rebuild
  compares where the new centre's coping ends with where the side streets were
  laid beside; a centre that stays off them is built with its walls, and the
  ground a narrower centre frees beside its walls is graded from the copings
  to the side streets. If the chosen centre would reach the side streets, the
  centre stays as placed. On sloped ground the flat approach's walls stay
  beside the approach street as placed. With a narrower centre, the trench's
  walls, copings and parapets start 3 m in from where the approach street
  meets the trench.

## [1.3.0] - 2026-12-08

### Added
- **Street and tram can be changed after placement** (Road Tunnel
  Approach and Median Tunnel Approach): Street type (full-width ramp
  only), Tram track and Catenary now show in the settings window of a
  placed ramp, which rebuilds the ramp with the new setting. The street
  tool cannot change or upgrade the ramp's own streets. Right after
  placement the mod rebuilds the ramp once by itself to mark it as
  placed; from then on a rebuild leaves out the flat approach and the
  median's side streets, which are ordinary streets once built (change
  them with the street and tram track tools). The full-width ramp's flat
  approach keeps its street type when the ramp's changes. The median's
  Centre street cannot be changed after placement, since a new width
  would move the walls off the side streets. If the mark cannot be
  made, a line starting `[road_tunnel_ramp] placed mark:` goes to the
  game's log and the ramp works as before without the settings change.
  Ramps placed with an earlier version carry no mark: remove one and
  place it again to change its settings. A Tram track change does not
  lay or take up the flat approach's track (lay it there with the tram
  track tool); only when Right or Left is chosen and the approach still
  has the track on both sides does the mod take the other side off, as
  after placement. Not yet checked in the game.
- **Tram track on the side streets** (Median Tunnel Approach): the game's
  Tram Track Tool can now be used on the side streets after the approach
  is built. Each side street has a tram version with the track on the
  lane next to its sidewalk, with or without catenary, and otherwise the
  same lanes, sidewalk and look. The Tram track setting itself still lays
  no track on the side streets. Using the tool there is not yet checked
  in the game.

### Changed
- After a build, the game script (the mark and the tram lay-again)
  falls back to finding the ramp by its place whenever none of the
  built entities reads as this mod's construction (before: only when
  the build event listed no entities).
- An approach whose chosen side has no track (only the other side has,
  as after a Right to Left change) is left as it is without a line in
  the game's log; the line said the track stays on both sides, which it
  did not.

## [1.2.3] - 2026-12-05

### Fixed
- **Approach length starts at 4 m** (Road Tunnel Approach): with a 2 m
  approach, placing a ramp on the side of a short street could crash the
  game (seen with a 60 m ramp joined to a short street as a T, near one
  end). The slider now goes from 4 m to 50 m in 2 m steps, 20 m
  initially as before. A 2 m value left from 1.2.2 (the menu's
  remembered setting, or a placed ramp when it is built again) builds a
  4 m approach.

## [1.2.2] - 2026-12-04

### Fixed
- **Build 40456**: the max grade and ground slope lines did not appear in
  the construction tool's tooltip, because that build changed how mods add
  tooltip lines. They show again on 40456, and the mod works on 40444 as
  before. The base game's lines (such as Reputation) and the lines of other
  mods that use the same tooltip, such as Construction Altitude Tooltip,
  are kept.
- **Simplified Chinese**: the Street choices for the small and medium
  country roads and the two-lane highway follow the base game's names as
  renamed in build 40456 (乡村道路, 双车道), so they match the build menu
  again.

## [1.2.1] - 2026-12-01

### Fixed

- The menu's Side street (one-way, one sidewalk) shows the base small
  highway icon (one lane, an arrow) and preview instead of the one-way small town
  street's, which drew two lanes and two sidewalks.

## [1.2.0] - 2026-11-26

### Added
- **Tram track** and **Catenary** (both constructions): a tram track on
  the flat approach, the descent and the tunnel stub, on the same lane all
  the way: None (initial setting), Both (the outer lane of each direction,
  as the base game's tram streets), or only the Right or Left lane, facing
  the tunnel (on a one-way highway, facing the way its traffic runs; which
  lane follows Traffic side). Catenary Yes (initial setting) or No, for
  trams that need no wire. On a one-way highway Both is its outer lane. On
  the Median Tunnel Approach the centre gets the track, the side streets
  none. With a track the tunnel stub is a tram copy of the descent's street, so a
  tunnel laid on from it is another type.
- **Right / Left on the flat approach of a street with sidewalks**: the
  game lays the approach's track in both directions' outer lanes (it needs
  the edges' tram track type there), so a game script lays the handed-over
  approach again right after the build, with the track taken off the lanes
  of the other direction. If the game refuses it, or the approach is not
  found, the approach keeps both tracks (logged). The descent, the tunnel
  and the Median Tunnel Approach's side streets are as before. Not yet
  checked in a game.

### Changed
- **Underground depth** (both constructions) is set in 0.5 m steps: 13,
  13.5, ... 25 m, 16 m initially as before.
- **The descent has no sidewalks** (both constructions). Only the flat
  approach keeps the chosen street's sidewalks; from the start of the
  descent into the tunnel the street has the same lanes with a 0.5 m
  shoulder each side (a highway's wide shoulders become 0.5 m too), drawn
  with the same lines as the street in front (a town street's lines without
  its curbs and sidewalk paving).
  Pedestrians cannot walk down the ramp. The width taken off goes to the
  retaining walls, which stand that much further in: the ramp, the portal
  cover and the Median Tunnel Approach's side streets are as wide as before.
  The 30 m tunnel stub is the chosen street, as before. The two lanes for
  motor vehicles only and the cars-only centre are unchanged (they have no
  sidewalk to take off).

### Fixed
- **Portal cover length** is now 12–24 m in 1 m steps (1.1.0 went down to
  6 m). With the shorter covers, the top of the game's tunnel portal
  piece showed beyond the cover's end (at 6 m the cover ended on the
  portal). The mod setting **Initial portal cover length** has the same
  range. 18 m initially and 24 m at most, as before.
- **No groove along the retaining wall.** With the 1.5 m wall a narrow
  groove showed in the ground just outside the wall top, deeper toward the
  portal: the terrain's slope from the trench floor up to the ground
  reached past the top. It now lies under the wall and its top (see
  Changed).
  Not on the two lanes for motor vehicles only (the Median Tunnel
  Approach's initial centre too): they have no sidewalk to give the wall.

## [1.1.0] - 2026-11-26

### Added
- **Portal cover length** (both constructions): the whole length of the
  portal cover, 6–24 m in 1 m steps, 18 m initially. The cover starts 6 m
  in front of the portal as before; 18 m reaches 12 m past the portal, 6 m
  ends at the portal. The banks beside the cover, the ground held under it
  and the Median Tunnel Approach's side streets end with it. The 30 m
  tunnel stub is unchanged. On downhill ground too steep for the ramp, the
  ground over the tunnel's first 30 m past the portal is still held above
  it, past a shorter cover as an embankment without a slab.
- Mod setting **Initial portal cover length** (6–24 m, 18 m initially): the
  value the Portal cover length slider starts on when you place a new ramp.
  Ramps already placed keep their own length.

### Changed
- The portal cover is shorter by default: 18 m (12 m past the portal)
  instead of 1.0.0's fixed 36 m (30 m past the portal), which looked like a
  huge concrete slab for a road. New ramps look different from 1.0.0's; the
  1.0.0 length is no longer offered. The Median Tunnel Approach's side
  streets are shorter with it (77 m instead of 95 m with the initial
  settings).

## [1.0.0] - 2026-11-25

First public release.

### Added
- **Road Tunnel Approach** (Roads > Road Constructions): one construction
  lays a street ramp from the surface into an underground road tunnel: a
  flat approach street, the descent in an open trench between concrete
  retaining walls with coping, the portal with a cover slab, and a 30 m
  vanilla car tunnel stub that your own tunnel can snap to. The terrain is
  cut and levelled around it. Snap it to the end of a street.
- Eight street types: seven of the base game's, from the One-Lane Highway
  (9 m) to the Large Street (32 m), and this mod's two lanes for motor
  vehicles only (8 m, a 0.5 m shoulder each side, no sidewalks). Wider
  streets widen the trench, walls and portal cover.
- Up to three streets side by side; with the one-way highways this builds a
  divided road or a 2+1 layout, each direction on the side chosen by
  Traffic side.
- Settings for ramp length (40–100 m), approach length (2–50 m),
  underground depth (13–25 m), slope curvature (five shapes), retaining
  wall (1.5 m with a parapet, or 3.4 m with a wide coping), traffic side
  and traffic direction (one-way highways).
- Ground slope along and across (−20 to +20%): the walls, coping, portal
  cover and the banks beside them follow sloped ground; the street stays
  level with the road it snaps to.
- The flat approach street becomes an ordinary street once the ramp is
  built, so other streets join it like any street and it stays when the
  ramp is bulldozed; the descent, tunnel and stub stay in the construction.
- The build cursor shows the steepest grade of the current settings and the
  measured slope of the ground, next to the lines other mods add there.
- **Median Tunnel Approach** (same menu): the two-lane centre of a town
  street goes down into a road tunnel with the full-width ramp's descent,
  walls, coping, portal cover and tunnel stub, while a one-way side street
  each side, sidewalk outside, stays on the surface against the coping.
  Entry street 2, 4 or 6 lanes (one lane in each side street with 2 and 4,
  two with 6); placed on a four-lane street it is that street's 24 m
  across. Centre street: two lanes for motor vehicles only (initial
  setting), Small Street, Country Road (small) or One-Lane Highway. The
  retaining wall, ramp length, approach length (30–50 m), depth, slope
  curvature, traffic side, traffic direction (highway centre) and ground
  slope settings work as on the full-width ramp.
- The median's side streets run straight beside the walls and the portal
  cover, as long as both together, so their length follows the ramp length,
  depth, curvature and slopes. Once built they are ordinary streets: the
  town builds houses on their outer side and none on the wall side. Nothing
  joins them to the road: draw the fork in front of them and the merge
  past them yourself.
- **Side street (one-way, one sidewalk)** in the street menu, with the
  small streets: the median's one-lane side street, to draw the fork and
  the merge with. Laid the way its traffic runs, its sidewalk is on the
  right.
- The walls, coping and portal cover are on this mod's own box meshes, in
  the base game's light concrete.
- Strings in the game's 13 languages.
- Credits: the ramp's shape follows Railway Tunnel Approach by Enivia
  (mod.io 6497196), rescaled for roads.
