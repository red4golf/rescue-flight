# Promo videos

Finished promo videos for Rescue Flight, and the scripts that cut them.

- `rescue-flight-promo-sample.mp4`: the first sample. 40 seconds, 1920x1080, silent, captions under the picture.
- `cut_sample.py`: cuts that sample from the raw clips. The shot list at the top says which clip, which seconds and which caption.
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
