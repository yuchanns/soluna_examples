# soluna_examples

A set of demos to show how to use [soluna](https://github.com/cloudwu/soluna).

## Online Demo

<https://yuchanns.github.io/soluna_examples/>

### [Voxel Courtyard](https://yuchanns.github.io/soluna_examples/games/voxel/)

Explore a complete 80 × 21 first floor exported from a fresh NetHack run.
The scene uses the courtyard art from nh.soluna and runs independently of the
game engine. All rooms are visible from the start.

- Drag horizontally to orbit. Release to hold any angle. Q and E also turn the camera.
- Walk with WASD or the arrow keys. Hold Shift to run. Tap a destination to run to the closest reachable tile.
- Open **Map** to choose a destination across the level. **Tour** runs to the fountain, then to the staircase on the next trip.
  Enter the down stair from the west (left on the map). Walk back up the same way to leave. Only the first floor is playable.
- Switch between daylight, dusk, night and dawn with 1 through 4. Space toggles auto-orbit. R resets the view and player.
- Open **Layers** to inspect the model sheets. Use Prev and Next to change models, drag the slider to expose slices, and toggle Join or Split to see the spacing.

Click or tap the scene to enable sound in the browser. *Pine Reflections*
(松间照水) has two synchronized 48-second arrangements. The music follows
the light through dusk and dawn. Footsteps follow the walk and run animations
on creaking floorboards, gravel paths, packed earth and stone steps.
Door sounds play as the doors open. The fountain grows louder as you approach
and pans with the camera.

The [score and synthesizer](tools/voxel_audio.py) generate the music,
door and fountain without samples. To render them again from the repository root, run

```bash
uv run --no-project --with numpy --with scipy --with soundfile python tools/voxel_audio.py
```

The [footstep renderer](tools/voxel_steps.py) mixes three different takes per
surface and gait. The finished Ogg files ship with the demo. To remix them,
place these CC0 recordings in one directory.

- [Steps in wood floor](https://opengameart.org/content/steps-in-wood-floor) by mikeask, saved as `floor.wav`.
- [Wood Creaks and Squeeks](https://freesound.org/people/Rudmer_Rotteveel/packs/28378/) by Rudmer_Rotteveel. Use the high-quality Ogg previews of V6, V7 and V9 as `506661.ogg`, `506662.ogg` and `506664.ogg`.
- [Footsteps on Gravels #2](https://bigsoundbank.com/footsteps-on-gravels-2-s1117.html) by Joseph Sardin, saved as `stones.ogg`.
- [Different steps](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) by TinyWorlds. Extract the wood, mud and gravel Ogg files.
- [Fantozzi's Footsteps](https://opengameart.org/content/fantozzis-footsteps-grasssand-stone) by Fantozzi. Extract the sand and stone FLAC files.

```bash
uv run --no-project --with numpy --with scipy --with soundfile python tools/voxel_steps.py /path/to/recordings
```

The GPU stacks horizontal slices from a single sprite per model. Each sheet
has eight slices per row, with pairs of texels for color/material and normal/value.
At the current yaw the renderer caches visible voxel coordinates, then reuses
them across placements and depth, color, normal and emission passes. The wind
updates a separate foliage atlas. Floor tiles are projected onto horizontal
planes with vertical edges. The moving character uses eight-direction animation.
The four channels in `sun.png` store ground shadows at 32 samples per tile,
one channel per lighting preset. The renderer adds dynamic shadows and local lights.

## Run Locally

### 1. Initialize submodules

```bash
git submodule update --init --recursive
```

### 2. Run native examples

Build the native Soluna runtime first:

```bash
cd soluna
luamake -mode release soluna
cd ..
```

Then run any `.game` file:

```bash
SOLUNA_BIN=$(find soluna/bin -name soluna -type f | head -n 1)
"$SOLUNA_BIN" src/bouncing_ball.game
```

Other examples:

```bash
"$SOLUNA_BIN" src/breakout.game
"$SOLUNA_BIN" src/snake.game
"$SOLUNA_BIN" src/space_shooter.game
"$SOLUNA_BIN" src/geometry_wars.game
```

On Linux, the built binary is usually at `soluna/bin/linux/release/soluna`.

Voxel Courtyard also needs its native material module. On Linux, from the repository root, run

```bash
luamake -mode release extlua_voxel
"$SOLUNA_BIN" src/voxel.game "cpath=$PWD/src/bin/?.so"
```

### 3. Run the website locally

The website uses the Soluna WebAssembly runtime. Build the web runtime first:

```bash
cd soluna
luamake -mode release -compiler emcc
cd ..
```

Build the web extlua side modules:

```bash
luamake -mode release -compiler emcc
```

Then start the Astro dev server:

```bash
cd website
pnpm install
pnpm run dev
```

Default local URL:

<http://127.0.0.1:4321/>

## Credits

The `Geometry Wars` example is adapted from the original implementation in
[skywind3000/GameSample](https://github.com/skywind3000/GameSample).
