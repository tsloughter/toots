# Toots: Monster of the Rockies

A 2.5D side-scroller made with Godot 4 and Blender. Toots is a shaggy black
monster with magnificent teeth who lives in the Rocky Mountains. He runs, he
jumps, and when a jump isn't enough he farts his way a little higher.

![Toots fart-flying over a meadow, with a beaver ahead and the snowy Rockies behind](docs/screenshot.png)

## Play

    flatpak run org.godotengine.Godot --path .

(or open the folder in the Godot editor and press F5)

The game opens on the trail map and comes back to it after every level. Toots
stands on a circle; Enter (or Space, or A on a gamepad) plays that level, and
the arrow keys walk the trail to the next one once it is open: clearing a level
opens the one after it. The trail ends high on the biggest mountain, where the
Slide-Rock Bolter is waiting with its tail hooked over the summit.

**Saving your trail** — Toots saves automatically at every summit. Once
“Progress saved” appears, you can quit right there. Next time, the map opens
at the furthest unlocked level. Walk back to replay earlier levels or see
your best runs. The run with the most berries wins. A faster time breaks a tie.
Signposts only apply during the current run.

| Action            | Keyboard                              | Gamepad        |
|-------------------|---------------------------------------|----------------|
| Run               | A / D or arrow keys                   | stick / d-pad  |
| Jump              | Space, W, Up or Z                     | A              |
| Fart-fly          | press and hold jump again in mid-air, or hold Shift / X / F | X or RB |
| Restart           | R                                     | Back           |
| Music on/off      | M                                     |                |

The gas gauge (top left) drains while you fly and refills when you land.
Stomping a critter gives a little gas back too.

Reach the flag on the summit. Huckleberries are optional but delicious. Toots
has three hearts; run out and he starts again from the last signpost he passed.

**Things worth picking up:** a can of beans is a full tank at once, even in
mid-air. A huckleberry pie mends a heart. A chili pepper makes Toots red-hot
for eight seconds: nothing can hurt him and whatever he touches goes flying,
porcupines included.

**The locals:** beavers (stomp them), bighorn rams (they charge; stomp them),
bald eagles (stomp them, if you can get above one), porcupines (do NOT stomp),
trout (they leap out of the creek; watch for the ripple), pine squirrels (they
sit on a perch and throw pine cones until someone bops them), golden eagles
(they dive on whatever passes underneath) and, on its own mountain, the
Slide-Rock Bolter (the ground shakes, then it comes down the slope with its
mouth open; be on a ledge, or in the air above it).

## The trail

Six levels, each built round one new idea that is met first where a mistake
is cheap, then made harder, then mixed with what came before.

| # | Level | What is new | Length | Ground under it | Critters | Longest run between signposts | Tightest hop |
|---|-------|-------------|--------|-----------------|----------|-------------------------------|--------------|
| 1 | Huckleberry Meadow | running, stomping, fart-flying | 328 | 79% | 16, mostly beavers | 94 | 40% of a tank |
| 2 | Beaver Creek | water, drifting logs, leaping trout, pie | 388 | 63% | 24, ten of them trout | 112 | 20% |
| 3 | Bighorn Ledges | a climb: crumbling slabs, falling boulders | 192 (and 44 up) | 82%; nothing under the gulf in the middle | 10, six of them rams | 54 | 50% |
| 4 | Porcupine Flats | squirrels, the chili pepper | 426 | 84%, most of it porcupine | 38: 26 porcupines, 7 squirrels | 148 | 50% |
| 5 | Eagle Pass | thermals, head- and tailwinds, diving eagles | 412 | 48% | 13, six of them divers | 126 | 70% |
| 6 | The Bolter's Slide | ice, the Bolter; a room from each level before | 532 | 84% | 18, a few of everything | 168 | 30% |

The numbers come from `tools/check_levels.gd` (below), which also draws these:

![Map of level 1](docs/maps/1_huckleberry_meadow.svg)
![Map of level 2](docs/maps/2_beaver_creek.svg)
![Map of level 3](docs/maps/3_bighorn_ledges.svg)
![Map of level 4](docs/maps/4_porcupine_flats.svg)
![Map of level 5](docs/maps/5_eagle_pass.svg)
![Map of level 6](docs/maps/6_bolters_slide.svg)

The way they get harder is borrowed from how the side-scrollers of the 1990s
did it, going by their level maps (the stitched ones on vgmaps.com) and
level-by-level write-ups. In those games the gaps and the number of enemies
stop growing early on. What changes after that is what is underneath (solid
ground at first, then water, then nothing), how big the landings are, what the
enemies are (walkers you can stomp give way to things that throw, dive, leap
out of pits or can't be stomped at all), how far apart the checkpoints are,
how many power-ups there are to the screen, and how many ideas are in play at
once. The last levels are set pieces: a climb, a stretch with no ground, a
chase, and a finale that tests everything before it.

## Layout

    scenes/map.tscn      the trail map, and the scene the game starts in
    scenes/main.tscn     a level. Both are one node; everything else is built in code
    scripts/map.gd       the map: where the levels and mountains are, Toots, the bolter
    scripts/map_terrain.gd   the map's ground, and the trail laid over it
    scripts/game.gd      key bindings and saved progress (user://trail-v1.json)
    scripts/level.gd     what a level is made of, and the order the levels come in
    scripts/levels/*.gd  one file a level: ground, ledges, enemies, pickups, hints
    scripts/player.gd    movement, fart flight, gas, cloud particles, animation
    scripts/enemy.gd     critter behaviour
    scripts/pinecone.gd, rockfall.gd, bolter.gd    things that are thrown, fall, or slide
    scripts/world.gd     sky, haze, mountain backdrop, level geometry, water, wind,
                         the ledges that move or crumble
    scripts/main.gd      the level's flow, camera, pickups, checkpoints, UI
    scripts/hud.gd       hearts / berries / gas gauge
    models/*.glb         exported from Blender
    audio/*.wav          synthesized by tools/make_sounds.py
    blender/             the scripts that build every model

To change a level, edit the tables at the top of its file in `scripts/levels/`;
`scripts/level.gd` says what each table means. Then check it can still be
finished:

    flatpak run org.godotengine.Godot --headless --path . -s tools/check_levels.gd -- --maps

This flies Toots through the same sums the game does and reports, for every
level, whether the summit can be reached, how much gas the tightest hop on the
easiest route needs, and the numbers in the table above. `--maps` redraws
`docs/maps/`. Give it a level's number to check only that one.

To add a level, add its file to `FILES` in `scripts/level.gd` and a circle for
it to `LEVELS` in `scripts/map.gd`. To move the circles, the trail or the
mountains on the map, edit the tables at the top of `scripts/map.gd`; a level's
circle opens once it has a `scene` and the level before it has been cleared.
To tune how Toots moves (jump height, fart duration...), edit the constants at
the top of `scripts/player.gd`.

## Rebuilding the art and sound

Every model is generated by a Blender Python script, so they can be tweaked
and rebuilt:

    flatpak run org.blender.Blender -b --python-exit-code 1 --python "$PWD/blender/build.py" -- hero
    flatpak run org.godotengine.Godot --headless --path . --import

Leave off the name to rebuild everything. Each build also writes a preview
render to `blender/preview/` and an editable `.blend` to `blender/blend/`, if
you'd rather sculpt by hand and export a `.glb` over the top.

    python3 tools/make_sounds.py     # regenerates all the sound effects and music

## Packaging and releases

Two ways to hand the game to someone on Linux who doesn't have Godot:

    tools/export.sh          # build/toots.x86_64, a standalone executable (about 76 MB)
    tools/build_flatpak.sh   # build/toots.flatpak, a single-file flatpak (about 22 MB)

`tools/export.sh` needs the Linux export template for your Godot version. If
Godot complains it is missing, fetch just that one template (about 70 MB
instead of the full 1.3 GB set):

    tools/fetch_export_template.py 4.7.2 ~/.var/app/org.godotengine.Godot/data/godot/export_templates

(use `~/.local/share/godot/export_templates` for a non-flatpak Godot).

`tools/build_flatpak.sh` needs `flatpak-builder`, or the `org.flatpak.Builder`
flatpak, and packages the executable made by `tools/export.sh`. The flatpak
files live in `flatpak/`: the manifest, desktop entry, AppStream metadata and
icons. The app ID is `io.github.tsloughter.Toots`.

To install and run a bundle:

    flatpak install --user toots.flatpak
    flatpak run io.github.tsloughter.Toots

**Releases:** pushing a tag that starts with `v` runs
`.github/workflows/release.yml`, which builds both and attaches them to a new
GitHub release:

    git tag v1.0.0 && git push origin v1.0.0

The icon is a Blender render of Toots; `tools/make_icon.sh` rebuilds it.

## Scripted test run

Scripted runs leave your trail alone. To check saving and reloading with
a separate temporary save, run

    flatpak run org.godotengine.Godot --headless --path . -s tools/check_saves.gd

For a screenshot run, use

    flatpak run org.godotengine.Godot --path . -- --shots="$PWD/.shots" --start-x=56 --secs=6

This skips the map, plays the level with canned input, saves a screenshot every half
second and prints Toots's state, then quits. `--level=3` picks the level and
`--moves=run,jump,fart` the inputs. `--moves=map` stays on the map instead; add `right` to try walking on
along the trail, `enter` to play the level from there and `win` to be dropped on
its summit and sent back to the map.
`--every=0.1` takes the screenshots more often, which helps when checking an
animation (add Godot's own `--time-scale 0.3` before `--path` for slow motion).

To have a level played all the way through, write out the route the checker
found and hand it to the bot:

    flatpak run org.godotengine.Godot --headless --path . -s tools/check_levels.gd -- 3 --plan
    flatpak run org.godotengine.Godot --headless --path . -- --level=3 --moves=bot

It plays every hop of that route in the real game and says whether it reached
the summit (leave off `--headless` to watch). It sends the critters home first
and can't be hurt, so it proves the ground can be crossed, not that the level
is easy.
