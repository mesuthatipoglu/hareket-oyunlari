# Writing a game for "Hareket Oyunları"

Motion games for children aged **4 and 8**, played standing ~2–3 m in front of a TV with a
Kinect v2 and/or webcams. Godot **4.8**, GDScript, 1920×1080, Forward+ renderer.
All on-screen text is **Turkish**, short, big and friendly. No reading required to play
(icons, arrows, demo animations, sounds).

## Folder layout

```
game/games/<id>/
    info.tres          GameInfo resource -> the menu finds the game automatically
    <id>.tscn          root node: a script that `extends MotionGame`
    *.gd, assets...    everything the game needs (only touch your own folder!)
    tests/             headless tests for this game (see Testing)
```

`info.tres` (see `games/ornek/info.tres`): `id`, `title`, `description`, `how_to_play`,
`scene`, `color`, `icon` (a 512×512 PNG in your folder, render it yourself – see below),
`order`, `max_level` (10).

## MotionGame (core/motion_game.gd) – read the file, it is short

Override:
- `_game_ready()` – build the world once.
- `_start_level(level)` – reset and configure level `level` (1..max_level). Called at start, on
  "Sonraki" (next) and "Tekrar" (retry). A 3-2-1 countdown runs after it; `_game_process`
  starts after the countdown.
- `_game_process(dt)` – per-frame logic. Not called while paused, during countdown, while
  the player is missing, or after the level ended.

Input (already filtered, scaled to the child's size, identical for Kinect and webcams):
- signals `lane_changed(lane)` (-1/0/1), `jumped`, `crouch_started`, `crouch_ended`
- state `lane`, `crouching`, `body: BodyState` (joints in metres, `body.joint(KJ.HAND_R)`,
  `body.height`, `body.velocity[i]`, `body.center_x`, `body.hip_rise()`, `body.head_drop()` …)
- `hand_screen(side)` / `body_screen(world_pos)` – mirror mapping of the body to screen pixels
  (whole child fits the screen, centred on their home position). Use for touch/catch games.
- `difficulty(easy, hard)` – lerps by level and by `age` (4 → easier, 8 → harder).
- World axes: y up from the floor, x to the player's right **as seen on the TV (mirror)**,
  z away from the sensor. `KJ.*` are the 25 Kinect joint indices (core/kinect/kj.gd).

Flow: `add_score(n)`, `set_hud_text(t)`, `show_banner(t)`, `level_complete(stars 1..3)`,
`game_over()`. The base class shows the result screen (Next / Retry / Menu, operated by the
hand cursor), saves unlocked levels and high scores, pauses when the child leaves the view.

Shared helpers you may use: `UIStyle` (palette, `UIStyle.label()`), `HoverButton`,
`StarIcon`, `SkeletonAvatar`, `Audio.play_sfx(name_or_path)`, `Audio.play_music(path)`,
`OneEuroVec3` (smoothing).

### Rules
- Never require **both hands together above the head** – that is the exit gesture.
- Gestures must be **forgiving**: a 4-year-old moves slowly and imprecisely. Use generous
  hit areas, slow early levels, no instant fail on level 1–2 (e.g. 3 hearts or no fail).
- **Levels 1→10 get harder** smoothly (speed, count, precision, new elements every 2–3
  levels). Level 1 must be winnable by a 4-year-old in ~60–90 s. A level lasts 60–120 s.
- Positive feedback everywhere: particles, sounds, "Süper!", "Harika!". No scary content,
  no violence; a miss is a soft "bump" sound + wobble, never a harsh buzzer.
- Do not copy existing games' names, characters, levels or art. Original designs only.
- **Performance**: target a mid-range Windows laptop with integrated GPU at 60 fps.
  Keep draw calls modest (MultiMesh / pooling for many objects), no realtime GI, one
  directional light with shadows at most, ≤ ~150k visible triangles, pool spawned objects.
- Only edit files inside `game/games/<id>/`. Core changes: write them as a short proposal in
  `game/games/<id>/CORE_REQUESTS.md` instead (the lead developer applies them).

## Assets you can use (all CC0, already in the project)

- 3D (GLB): `res://assets/kenney/<pack>/…` – packs: blocky-characters, car-kit,
  city-kit-commercial, city-kit-roads, city-kit-suburban, coaster-kit, food-kit,
  holiday-kit, mini-arena, mini-characters, pirate-kit, platformer-kit, train-kit,
  nature-kit (GLTF), space-kit (GLTF). Look at the `Previews` folders in
  `/opt/dl/kenney/<pack>/` for thumbnails.
  `mini-characters/character-*.glb` are animated: idle, walk, sprint, jump, fall,
  crouch, die, pick-up, emote-yes, emote-no, … (AnimationPlayer inside the scene).
- 2D: `res://assets/kenney/particles/` (particle sprites), `res://assets/kenney/ui/PNG/`.
- Sounds: `res://assets/audio/sfx/{hover,click,star,win,lose,tick,go,coin,jump,bump}.ogg`
  and many more in `res://assets/kenney/audio/{interface-sounds,impact-sounds,digital-audio,music-jingles}/`.
- Music (looping, normalised): `res://assets/audio/music/*.ogg` – see
  `assets/audio/CREDITS.md` for the list (e.g. happy_adventure, sideways_city,
  christmas_synths, snow_globe, carnival_rides, let_the_games_begin, winning_the_race,
  flowerbed_fields, funky_house, bouncy_hamster, party_sector, feel_good_island,
  blue_meadow, summer_park, jump_tune, toot_toot, catsong).
- More CC0 Kenney packs can be downloaded with `tools/kenney_get.sh <slug>` (into
  /opt/dl/kenney/<slug>, then copy what you need into your game folder). OpenGameArt CC0
  audio: `tools/oga_get.py`. Record source + license in `game/games/<id>/CREDITS.md`.
- Procedural shaders/materials and Godot particles are encouraged for polish.

## Testing (no camera needed)

- Lint: `tools/lint.sh` (parse-checks every script; run after `godot --headless --import`).
- Headless input-driven test: write `games/<id>/tests/test_<id>.gd` + `.tscn` that
  instantiates your game scene, drives input with
  `Kinect.use_script_child(VirtualChild.new(1.05))` and actions like
  `child.step_to(0.3).jump().crouch()…`, steps frames, and asserts game state
  (score changed, lane changed, level completes, no errors). Run:
  `godot --headless --path game res://games/<id>/tests/test_<id>.tscn`
  and `get_tree().quit(exit_code)` at the end. See `tests/test_runner.gd` for the pattern.
- Screenshots (real rendering under Xvfb, lavapipe):
  `tools/shot.sh /tmp/x.png 8 --show-hidden --goto=game:<id> --sim-actions=right,jump,crouch,left --hand=0.7,0.4`
  then look at the PNG. `--sim-actions` items: jump, crouch, left, right, center, tpose, wait.
  Check: readable at TV distance, colourful, no z-fighting, nothing off-screen.
- Simulator keys when running with a window: ←/→ lane, Space jump, ↓ crouch, mouse = right
  hand, G lowers the hand, F flaps arms, F3 debug.

Godot 4.8 GDScript is strictly typed in this project: `var x := …` needs an inferable type;
iterate typed (`for side: float in [-1.0, 1.0]`). Godot docs: https://docs.godotengine.org/en/4.5/
