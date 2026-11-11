# Weekend Warrior custom art

Make each PNG, name it exactly as below, and drop it in **`MyEZ/Games/`** next to
`minigame.html`. That folder is synchronized in Xcode, so new files are bundled
automatically. Don't use a subfolder. A file you haven't made yet keeps the drawn
version, so you can replace one piece at a time.

This `GameArt/` folder only holds templates. It isn't part of the app.

## Files

| File in `MyEZ/Games/` | PNG size (px) | In game (pt) | Template |
|---|---|---|---|
| `ww-slide.png` | 1020 × 1334 | 340 × 445 | `ww-slide-template.png` |
| `ww-avatar.png` | 132 × 252 | 44 × 84 | `ww-avatar-template.png` |
| `ww-gun-pistol.png` | 90 × 90 | 30 × 30 | `ww-gun-pistol-template.png` |
| `ww-gun-rifle.png` | 114 × 90 | 38 × 30 | `ww-gun-rifle-template.png` |
| `ww-gun-machinegun.png` | 114 × 90 | 38 × 30 | `ww-gun-machinegun-template.png` |
| `ww-gun-shotgun.png` | 138 × 90 | 46 × 30 | `ww-gun-shotgun-template.png` |

All files are PNG with a **transparent background**, at 3× size (sharp on every iPhone).
Keep these exact pixel sizes. Larger is fine only at the same proportions
(for example 1040 × 1360 for the slide).

Each `-template.png` is the current art with guide lines. Each `-current.png` is the same
art without guides. Draw your art on a layer above the template, line it up with the
guides, then hide the template and export.

## Slide (`ww-slide.png`)

The image is stretched to fill the slide area. That area is 260 × 340 pt on most
iPhones, a little larger on Pro Max, and it can be slightly squashed or stretched on
some screens. Draw it close to these proportions.

- **Red dashed curve:** the slide's front surface. Birds "hit the slide" when they touch
  this line. Put your slide's front edge on it, or the hits will look like they happen in
  mid-air.
- **Blue lines:**
  - Top line (40 pt / 120 px from the top): the top platform.
  - Left vertical line (48 pt / 144 px): where the slide surface starts.
  - Right vertical line (210 pt / 630 px): where the slide ends at the ground.
- **Right of the slide exit (210–260 pt):** the splash pool.
- **Bottom edge of the image:** the ground. Nothing should hang below it.
- **The top 40 pt (120 px):** room for a canopy or arch above the platform.

The flash when a bird hits still uses the original slide's outline. If your shape is
very different, the flash won't match it.

## Avatar (`ww-avatar.png`)

- Face **right**. The game mirrors the avatar when you aim left.
- Center the feet on the bottom middle of the image (blue dashed line). That point is
  where the player stands.
- **Green dot (22, 32 pt = 66, 96 px):** the shoulder. The game draws the arm and gun
  from here, on top of the avatar, so leave out the gun arm. A free arm is fine.

## Guns (`ww-gun-*.png`)

- Point the barrel **right**, with the grip at the left and hanging down.
- **Blue dashed line, 12 pt (36 px) from the top:** the barrel line. The gun rotates
  around it as you aim.
- **Left red dot, 8 pt (24 px) from the left:** where the hand holds the gun.
- **Right red dot, the right edge:** the muzzle. Bullets and the muzzle flash start
  here, so the barrel tip must reach the right edge.
- The same PNG is shown at half size on the falling gun crate.

## Optional: one background for all levels

Set `ART.background` in `minigame.html` to a file name, for example
`'ww-background.png'`. It's stretched to fill the whole screen (1290 × 2796 px fits an
iPhone Pro Max) and replaces all 10 level themes. Clouds still drift over it.

## After re-exporting the slide

The game crops the slide out of its PNG by hard-coded pixel bounds, so a
re-export that moves or resizes the drawing will render cut or stretched until
those bounds are updated. Measure the new file and paste the three lines it
prints over their twins in `MyEZ/Games/minigame.html`:

```bash
python3 GameArt/measure_slide.py MyEZ/Games/ww-slide.png
```

It also reports the upscale factor. The slide is drawn up to 340pt wide, which
is 1020px on a 3x screen, so the **drawing itself** wants to be about 1020px
across. Canvas size alone doesn't help: empty margin around the art is wasted
resolution and shows up as a soft slide.
