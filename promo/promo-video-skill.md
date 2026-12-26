# Rescue Flight promo video

Make a promo video for Rescue Flight from real gameplay recorded in Studio. Never use
AI-generated video: it would show a game that does not exist.

The repo's `CLAUDE.md` explains the sync script, the autopilot and the test hooks used
below. `promo/README.md` describes the promo folder.

## 1. Agree the brief first

Ask, unless already said: shape (wide 1920x1080, or tall for Shorts), length, and
whether it has narration, music, or on-screen captions only. Default: wide, 30 to 40
seconds, captions, silent until audio is asked for.

## 2. Set up

1. Serve the repo and run `tools/sync.luau` in Edit with `{ autopilot = true }`.
2. Start a play test.
3. The first flight of a new pilot shows the tutorial card in every shot. Fly it once
   without recording (`A.run({ pick = 1, pause = 2 })`, then
   `A.waitFor("end:", 200)`), then film later flights in the same play test.

## 3. Record

Use `video_capture` (Client): start, run the action, stop. Facts that matter:

- **Each recording stops at 30 seconds**, and still reports "completed". Film short
  takes and plan each one to fit.
- The picture is the Studio viewport, about 1632x832 at 30 frames a second. A bigger
  viewport gives a bigger picture.
- The result gives the mp4's path under Roblox's temporary capture folder. Copy it
  into `promo/raw/` straight away with a short name.
- While recording, run one `execute_luau` call on the Client that waits and logs
  `AutoStage` and `Mode` with times, and return the log. Those times are the cut
  points.

Takes that worked:

| Shot | How |
| --- | --- |
| Title screen | Record about 6 s before anything is pressed |
| Board, accept, take-off | Start recording, `A.act()` to leave the debrief, `A.run({ pick = n, pause = 6, boardPause = 5 })`, wait 30 s |
| Cruise and cockpit | Record 14 s in flight; set `DebugView` true halfway, false at the end |
| Landing and pickup | Poll until `Mode` is no longer `"flying"`, then record 30 s |
| Landing and hand-over | The same at the drop-off; it also catches the coin count-up |
| Night | Set `DebugTime` to `"night"` before `A.run`; `"dusk"` for sunset |

`A.run` picks a card by position, so read the `Requests`, `Pickup` and `Dropoff`
attributes to learn which route was flown. A storm on the route gives the weather
shot.

When done: stop the play test, run the sync with `{ autopilot = false }`, and stop the
web server. Do not save the place unless asked.

## 4. Review before cutting

Make a contact sheet of each clip (one frame every 2 seconds, with the time printed)
and look at it. Choose cut points from the sheet and the stage log, not from memory.

```bash
ffmpeg -i clip.mp4 -vf "fps=1/2,scale=408:-1,drawtext=text='%{pts\:flt}':x=6:y=6:fontsize=22:fontcolor=yellow:box=1:boxcolor=black@0.6:fontfile='C\:/Windows/Fonts/arial.ttf',tile=4x4" -frames:v 1 sheet.png
```

ffmpeg is not on the PATH on the development computer. Use the copy that comes with
the Python package: `python -c "import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())"`.

## 5. Cut

Copy `promo/cut_sample.py` to a new script for the new video and edit its shot list:
clip, start second, end second, caption. It scales each shot to 1920 wide, puts the
caption in a strip under the picture so no game text is covered, joins the shots, and
fades in and out. Captions go through text files, so punctuation is safe.

- One idea per shot, 3 to 5 seconds each.
- Captions say only what the game really does.
- Each video gets its own mp4 and cut script in `promo/`. Raw clips stay in
  `promo/raw/`, which git ignores.

## 6. Check and report

Make a contact sheet of the finished video (one frame a second) and check every shot
and caption. Say plainly what was checked as stills and what was not watched in
motion, the real length, and anything still on screen that should not be (tutorial
card, test text).

Audio (voice, music) is added only when asked. Generated speech and music spend the
owner's credits.
