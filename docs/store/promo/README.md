# Social promo videos (0.3.0)

| File | Use | Length |
|---|---|---|
| `legend_arrow_instagram.mp4` | Instagram Reels | 18.8 s |
| `legend_arrow_tiktok.mp4` | TikTok | 14.2 s |

Both: vertical 1080x1920, 30 fps, H.264 High (yuv420p, about 2–3 Mb/s), AAC 48 kHz stereo, about -14 LUFS, `faststart`. English only.

## What is in them

Every shot is the real game (commit of this folder), recorded with Godot Movie Maker at a fixed 30 fps by the `promo` journey (`scripts/e2e/device_e2e.gd`, real taps). The recording uses the **no-ads provider** (the same one an Android build without the ads plugin gets), so no ad and no "Test Ad" can appear; there are no debug overlays.

- **Instagram:** World 1 board emptied (hook, 2x) → 3 stars "New record!" → World 5 board nearly emptied (2x) → World 10, the densest board (2x) → Starwing Dragon's awakening (normal speed) → bestiary with 97 of 100 dragons, scrolling (1.3x) → end card.
- **TikTok:** World 1 board emptied (first second, 2x) → 3 stars → World 10 board (2x) → Starwing Dragon's awakening (normal speed) → end card.
- **Edit-only changes:** gameplay is sped up 1.3–2x in the edit (the game itself is not faster); the awakening plays at normal speed. Only the end card is added: the app icon, "Legend Arrow" and "Get it on Google Play" on the game's off-white.
- **Sound:** the game's own sound effects only (taps, arrow exits, clear chime, awakening); the music bus is muted during recording. No music.
- **How later worlds were reached:** as in the store video (`docs/store/video/README.md`), levels beyond the played ones are marked completed with the game's own progression calls; the screens and boards shown are the real ones.

Checked before commit: frame sheets at 4 frames/s of both files (no clipped UI, no glitch at cuts, no ad), the awakening cut ends before the Continue button appears, loudness -13.7 / -13.9 LUFS, peaks -3.9 / -4.7 dBFS.

## Rebuild

```bash
LEGEND_PROMO_SFX_ONLY=1 LEGEND_PROMO_HARD_TAPS=28 GODOT=/path/to/godot scripts/record_promo.sh build/promo-work-social
python3 tools/make_promo_social.py build/promo-work-social docs/store/promo
```

`LEGEND_PROMO_HARD_TAPS=28` clears more arrows on the World 5/8/10 boards (the store video keeps the default 6). `marks.txt` is the scene index of the take these files were cut from. The workflow **Promo videos** (`.github/workflows/promo-videos.yml`) checks the format of the committed files and uploads them as the artifact **`promo-videos`**.
