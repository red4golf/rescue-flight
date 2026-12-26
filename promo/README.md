# Promo videos

Finished promo videos for Rescue Flight, and the scripts that cut them.

- `rescue-flight-promo-sample.mp4`: the first sample. 40 seconds, 1920x1080, silent, captions under the picture.
- `cut_sample.py`: cuts that sample from the raw clips. The shot list at the top says which clip, which seconds and which caption.
- `cut_narrated.py`: cuts the narrated version: the same footage timed to a voice take, with a music bed and the narration as captions. `python promo/cut_narrated.py 1` or `2` picks the voice take. The voice and music files live in `raw/audio/`.
- `rescue-flight-promo-narrated-take1.mp4`, `-take2.mp4`: the narrated version, 33 seconds, one file per voice take. Take 1 is the one published on YouTube: https://youtu.be/6ayMMbxQQGU
- `promo-video-skill.md`: the step-by-step method, also saved in Studio as the `rescue-flight-promo-video` skill. If you change one, change the other.
- `raw/`: the raw gameplay recordings. Not in git (they are large); they live on the computer that recorded them.

## How the footage is made

All footage is real gameplay recorded in Roblox Studio during a play test.

1. Run `tools/sync.luau` with `{ autopilot = true }` to install the test autopilot, and with `{ autopilot = false }` to remove it before saving the place.
2. Start a play test and let the autopilot fly requests. Set the player's `DebugTime` attribute to `day`, `dusk` or `night`, and `DebugView` to `true` for the cockpit.
3. Record with Studio's video capture. Each recording stops at 30 seconds, so film in short takes.
4. The first flight of a new pilot shows the tutorial card. Fly it once, then film later flights in the same play test for clean shots.
5. Copy the recordings into `raw/` and list the shots in a cut script.

A new video gets its own cut script and its own mp4 here.
