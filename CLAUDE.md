# Rescue Flight: working notes

A Roblox game. Volunteer pilots take requests from dispatch and fly named animals
through weather to someone waiting. Targets: computer, tablet and phone. The design is
in `docs/design.md`; read it before changing rules or adding features.

These notes are what the code does not tell you. Keep them short and current.

## Standing rules

- **Save the Studio place, commit and push only when asked.** Each go-ahead covers the
  change it was given for, not later ones.
- **The repo is the source of truth.** Edit files here, then push them into Studio.
  Do not edit scripts in Studio only.
- **Remove `ReplicatedStorage.DevAutopilot` before saving the place.** It is test-only.
- **No community-uploaded audio of unknown origin.** This is a children's game.
- **Roblox changes faster than model training.** Call the Studio connection's
  best-practices and skills tools before writing engine code.

## Layout

| Repo | In the place |
| --- | --- |
| `src/ReplicatedStorage/RescueFlight/*.luau` | `ReplicatedStorage.RescueFlight.*` (shared rules: Config, FlightModel, Requests, Logbook, Ratings, PlaneModels, ShelterStaff) |
| `src/ReplicatedStorage/RescueFlight/Client/*.luau` | `ReplicatedStorage.RescueFlight.Client.*` (Ui, Sounds, Sky, Coach, Views, Ambient, Others, Certificate) |
| `src/ServerScriptService/RescueFlightServer.server.luau` | `ServerScriptService.RescueFlightServer` |
| `src/ServerStorage/RescueFlight/*.luau` | `ServerStorage.RescueFlight.*` (Profiles, TeamJobs) |
| `src/StarterPlayerScripts/FlightClient.client.luau` | `StarterPlayer.StarterPlayerScripts.FlightClient` |
| `tests/*_Test.luau`, `tests/RunUnitTest.luau` | `ServerStorage.UnitTest.Cases.*`, `ServerStorage.UnitTest.RunUnitTest` |
| `tests/Autopilot.luau` | `ReplicatedStorage.DevAutopilot`, for a play test only |
| `studio/build_*.luau` | Run once in Edit to build the map, terrain, airports, hangar, lighting |
| `tools/sync.luau` | Pushes the repo's scripts into Studio |
| `promo/` | Promo videos and their cut scripts (see `promo/README.md`) |
| `assets/sounds/` | Generated bark and meow clips; uploaded, ids in `Config.Sounds` |

The place is published to Roblox as the private experience "Rescue Flight" (place id
128050134681822); open it from Studio's Experiences page. Saving sends a new version
to Roblox; players see it only after File, Publish. The older local copy is
`C:/DEV/Projects/Roblox/Flight.rbxl`. Neither is in the repo.

## Pushing changes into Studio

1. Serve the repo as a background task from the repo folder:
   `python -m http.server 80 --bind 127.0.0.1`
   The published place only lets Studio fetch from `localhost` with no port (the
   allowlist takes host names, not ports), so serve on port 80 and pass
   `base = "http://localhost/"`.
2. In Studio's Edit datamodel, with the play test stopped:
   ```lua
   local Http = game:GetService("HttpService")
   return loadstring(Http:GetAsync("http://localhost/tools/sync.luau?t=" .. os.clock(), true))({ base = "http://localhost/" })
   ```
   Add `dry = true` to see what would change, `autopilot = true` to
   install the test autopilot, `autopilot = false` to remove it.
3. Stop the web server (only the task you started).

The script compiles each file first and leaves Studio alone if one fails. Read its
report: it names what changed and says whether the autopilot is in the place.

## Testing

**Unit tests** run on the server during a play test:

```lua
-- Server datamodel; watch the log for "SUMMARY" and "FAIL"
require(game.ServerStorage.UnitTest.RunUnitTest)(nil, 5)
```

**The autopilot** flies a whole request from the client:

```lua
local A = require(game.ReplicatedStorage.DevAutopilot)
A.run({ pick = 1, pause = 6 })      -- options: seed, plane, pick, pause, boardPause
return A.waitFor("end:", 200)       -- reports stage, mode, coins and errors
```

`A.act()` presses the main button (take off, load, see requests). `A.flyTo(name)` flies
to a strip. After a flight, call `A.act()` to leave the debrief before `A.run` again.

**Test hooks** are attributes set on the player.

Client:
- `DebugSplash`: leaves the title screen. `DebugSeed`: deals the board from that seed.
  `DebugPick`: accepts that card. `DebugAct`: presses the main button.
- `DebugSteer` (Vector2), `DebugBoost`, `DebugTreat`, `DebugFuel`.
- `DebugTime`: `"day"`, `"dusk"` or `"night"`.
- `DebugView`: cockpit (true) or chase view. `DebugLook`: look back.
- `DebugLogbook`, `DebugHangar`: open or close. `DebugHangarStep`: 1 or -1.
- `DebugPlane`: `"four"`, `"six"` or `"twin"`. It buys the plane, so grant coins first.
- `DebugCall`: makes that radio callout.
- `DebugRating`: a rating's key (`student`, `private`, `instrument`, `commercial`,
  `multi`); the next board is dealt as for that rating. `DebugRefresh`: fetches the
  logbook from the server again. `DebugCertificate`: shows the certificate for that
  rating's key.

Server: `DebugGrant` (coins), `DebugFlights` (logbook totals of a pilot with that
many flights, for ratings, with every checkride passed, or as many as `DebugCheckrides`
says if that is set first; set `DebugRefresh` on the client after), `DebugTeamHelp`, `DebugTeamHold`, `DebugGhost`,
`DebugGhostCall`.

The client reports state through attributes too, among them `Mode`, `Phase`, `Strip`,
`Pos`, `Yaw`, `Fuel`, `Coins`, `Plane`, `Requests`, `Pickup`, `Dropoff`, `Aboard`,
`Done`, `Daylight`, `Rating`, `Certificate`, `Cockpit`, `CoachStep`, `AutoStage`, `AutoErrorCount`, `AutoErrors`.

**Names.** Strips: `Home` (Gull Harbor), `Remote` (Pine Ridge), `Diversion`
(Otter Creek), `Seal` (Seal Rock), `Cedar` (Cedar Bay), `Drift` (Driftwood Key).
Planes: `four` (Kestrel), `six` (Heron Six), `twin` (Osprey Twin).

**Phone size.** In Edit:
`game:GetService("StudioDeviceSimulatorService"):SetDeviceAsync("samsung_galaxy_s22_ultra")`,
and `StopSimulationAsync()` to restore. Check new screens at phone size and desktop
size.

## Traps

- **`FlightClient` is near Luau's limit on local variables.** Do not add top-level
  locals there. Hang new state on `views.*` or `live.*`, or put it in a Client module.
- **A new pilot has no coins and sees the tutorial.** The first board has one card
  (`pick = 1`), and the guide card stays on screen for the whole first flight. Fly it
  once, then test or film later flights in the same play test.
- **Two screen layers.** `fullGui` ignores the screen insets; `gui` sits in the safe
  area. World-label positions are in `fullGui` space: convert with
  `AbsolutePosition - fullGui.AbsolutePosition`. The HUD is scaled to about 0.75 at
  phone size.
- **Frame rate in Studio is capped at 60** on the development computer, so it cannot
  show whether a change helps on a real phone.
- **Changes made in the Client or Server datamodel are lost** when the play test
  stops. Lasting changes go through the repo and the sync.
- **Scripted edits to repo files:** files use LF line endings and tabs. When a script
  makes several replacements, check every match before writing any file, so a failed
  run leaves nothing half-changed.
- **A table returned from `execute_luau` with both list and named entries loses the
  named ones.** Return named entries only.
- **Setting an attribute to the value it already has fires nothing.** Clear a test
  hook to nil before setting it again.
- **Test flights change the saved logbook.** The place is published, so a play test
  saves to the real data store, and `DebugFlights` overwrites the totals for good.
  Studio's Edit mode cannot write the store to put them back.
- **`gh` is not installed.** Plain `git` over HTTPS works. Confirm a push with
  `git ls-remote origin refs/heads/main`.

## Open items that need the owner

- **Animal sounds.** The six clips in `assets/sounds/` are uploaded and wired in
  (`Config.Sounds.Bark1`-`Bark4`, `Meow1`-`Meow2`), but nobody has listened to them in
  the game yet. Uploading more needs the folder shared under Assistant Settings (the
  three dots on the Assistant panel in the editor), MCP Permissions, Local file access.
- **Not yet checked by anyone:** two real players together, real touch input,
  performance on a real phone, and the Commercial and Multi-Engine checkrides flown
  in the game (the first two were). Saving to the data store was checked and works.
