# Rescue Flight — one-page design

Status: design only, written 2026-12-23 and revised the same day after a concept review. Nothing has been built. All numbers are starting proposals to tune in playtests.

**Pitch:** fly a small plane out to stranded animals, load them, and get them home through weather before the fuel runs out. One to four players, with no chat needed.

**Platform:** Roblox. **Audience:** age 16 and up at launch (to be verified, see Open decisions). Computer, tablet and phone are all targets, with keyboard, gamepad and touch controls from the start. Sessions of 10–15 minutes.

## Core loop

1. Pick a mission from the board at your home airfield.
2. Fly out to a remote strip.
3. Land and tap to load the animals.
4. Fly home, managing fuel and weather.
5. Get paid, and the rescued animal joins your sanctuary.

A run takes 3–6 minutes. The first one takes under two.

## Flying

**The skill is judgement, not stick flying:** which route to take, when to go around a storm or through it, and whether you have the fuel to get home or need to divert.

- **Controls:** one thumb steers; throttle is automatic, with a boost button that burns extra fuel.
- **Landing:** line up with a glowing approach path and the plane handles the touchdown. Crosswinds push you off the path, and holding it is the player's job. A rough landing costs coins but never the animals.
- **Hazards:** storm cells to fly around, icing at altitude, crosswinds on approach, and low fuel.
- **Running out of fuel:** the plane glides to the nearest strip. The animals are always safe; the mission ends there with a reduced payout. There is no crash.
- **Fuel is never sold.** It refills free at every strip, so it stays a decision inside the run.

## Co-op

- A flight of up to four flies the same mission side by side and shares one payout bonus.
- Every mission can be finished solo. A player who leaves never blocks the others.
- Communication is by map pings and preset callouts.
- No player can take another player's animals.

## Progression

- **Planes:** five tiers, from a two-seat trainer to a twin-engine hauler, each with more range and crate space. Three ship in version 1.
- **Sanctuary:** every rescued species appears at your hangar, where other players can see it. There are four rarity tiers, and rare animals only show up on harder routes or in bad weather.
- **Pilot rank:** a "new certificate" reset that trades coins for a permanent earnings multiplier, reachable by about minute 5 the first time.

## Money

All direct purchases, with no random items, and nothing that removes a flying decision:

- Plane paint and tail art
- A second hangar slot
- A cosmetic co-pilot companion in the right seat
- One-time coin packs

## First five minutes

Spawn beside your plane, fly a 60-second rescue with a tailwind, land with full assist, and get enough coins for an immediate upgrade.

## Updates

A new route or species every two weeks, launched as a timed "storm front" event where the whole server flies one large rescue.

## Discovery

Short vertical videos whose story is the game loop: weakest pilot, worst plane, storm closing in, one last animal on the strip. Each video carries its own promo code so we can see which one brings players in.

## Version 1 scope

- **In:** one island map with six strips, three planes, twelve species, four hazards, side-by-side co-op, the shop, and saving.
- **Out for now:** relay missions, loading animals on foot, trading, player-built sanctuaries, night flying, and more maps.

The 2–6 week estimate below assumes these cuts.

## Risks, in the order to test them

1. **Route and fuel decisions on a phone.** Prototype this alone first, in a grey box with one storm and one diversion strip. If choosing a route isn't fun there, nothing else matters.
2. **Co-op with strangers and no chat.** Check that pings and callouts are enough, and that sharing a mission feels better than flying alone.
3. **Animal models:** twelve original species is the largest art job.
4. **Content depth.** Three planes and twelve species may not last past the first reset; measure how long playtesters take to see everything.

## Open decisions

- **Name:** "Rescue Flight" is a working title. Something that states the instruction, like "Fly Animals Home", may do better in search.
- **Audience:** the 16-and-up launch framing rests on an unverified claim (see the research summary). Recheck it before anything else depends on it; an animal theme normally skews younger.
- **Relays:** cut from version 1. If side-by-side co-op works, test a relay as an optional bonus mission that one pilot can also finish alone.
- **Angel's Wings Transport tie-in:** none, a quiet credit, or a branded plane skin. Recommended: a quiet credit. No donation claims.
- **Lookalikes (checked 2026-12-23, Roblox search, top ten results for twelve queries):** no game found that combines piloting a plane, rescuing animals and co-op runs. Nearest neighbours:
  - *Wildlife Rescue Sim* (launched Dec 2026, ~250K visits): ranger job sim in a 4x4, with a rescue helicopter as a late unlock. Closest in theme; flying is not its core.
  - *RotorOps* (~8.3M visits): realistic helicopter rescue of people.
  - *Flight World* and *Pilot Training Flight Simulator*: cargo and passenger flying with real aircraft, 1–3K concurrent players.
  - *Fly For Animals*, *Fly and Catch Animals*, *Throw Planes For Animals*, *Snipe For Animals*: a current "... For Animals" clone wave of launch-and-collect games. Avoid a name in that pattern.

## Why this idea (research summary, December 2026)

- Pet and animal collection is the current wave on the Roblox charts, but "Steal a ___" and brainrot clones are saturated and get demoted.
- Co-op runs with a finish line have retained players better than passive-income games.
- New games release first to age-checked players 16 and up, and adults are the fastest-growing group.
- Text chat requires an age check, so the game must work without it.
- A solo developer with an AI assistant driving Roblox Studio can realistically ship a small co-op game with one map in 2–6 weeks.

Several of these figures came from secondary sources and should be rechecked before relying on them.
