# Rescue Flight — design

Status: rewritten 2026-12-24 around a new direction: the game is about volunteer pilots moving animals on to a home, not collecting them. Requests, capacity and the reward follow how Angel's Wings Transport actually works, as described by its chief pilot the same day. A grey-box flight prototype exists (see "What is built"). Everything under "Requests", "Capacity" and "Why come back" is design only. All numbers are starting proposals to tune in playtests.

**Pitch:** you are a volunteer pilot. A shelter asks for help, you choose the request, and you fly the animals through weather to someone who is waiting for them. One to four players, with no chat needed.

**Platform:** Roblox. **Audience:** age 16 and up at launch (to be verified, see Open decisions). Computer, tablet and phone are all targets, with keyboard, gamepad and touch controls from the start. Sessions of 10–15 minutes.

## Core loop

1. Dispatch sends you the open requests that start near your base airfield. Accept one.
2. Fly to the pickup strip.
3. Land, meet the animals, and load as many as the plane can carry.
4. Fly them to the drop-off, managing fuel and weather.
5. Hand them over, get paid, and the flight goes in your logbook.

A run takes 3–6 minutes. The first one takes under two.

## Requests

A request is the reason for every flight. A shelter sends it to dispatch, and dispatch sends it on to every pilot based near the pickup, and to pilots at airfields along the route in case it needs a relay. In the game it arrives as a card on the board at your base.

- **Who is asking:** a named shelter or rescue.
- **Which animals:** by name and kind, with the crate size and weight of each, and how each one is coping.
- **From and to:** a pickup strip and a drop-off strip. The drop-off is a receiving rescue, a foster or an adopter, and is often not your base.
- **Why:** one of four reasons, each of which changes the flight:
  - **Overcrowded shelter:** out of space, and a rescue elsewhere has room. The plain case, with no extra pressure.
  - **Disaster:** flood or wildfire evacuation. Worse weather on the route, and more animals than one load.
  - **Medical:** the animal needs a vet that the pickup does not have. Time matters more than fuel.
  - **Adoption:** a family is waiting at the drop-off. Calm weather, and the warmest hand-over.
- **What it pays.**

Two or three requests are open at once, differing in distance, weather and urgency. Choosing between them is the first decision of every flight. Requests the plane cannot carry in one load, or cannot reach on one tank, are shown, and marked as needing two trips, a larger plane, or a relay with a second pilot.

## Flying

**The skill is judgement, not stick flying:** which route to take, when to go around a storm or through it, and whether you have the fuel to get there or need to divert.

- **Controls:** one thumb steers; throttle is automatic, with a boost button that burns extra fuel.
- **Landing:** the pilot chooses where to land by pressing Land near a strip, lines up with a glowing approach path, and the plane handles the touchdown. Crosswinds push you off the path, and holding it is the player's job. A rough landing costs coins but never the animals.
- **Hazards:** a storm front across the route, with thin places to push through; wind that helps one way and hurts the other; icing at altitude; and low fuel.
- **Running out of fuel:** the plane glides to the nearest strip. The animals are always safe; the flight ends there with a reduced payout. There is no crash.
- **Fuel is never sold.** It refills free at every strip, so it stays a decision inside the run.

## Capacity

What the plane can carry is a real limit, set by both room and weight, and the main thing a better plane buys.

- **Room:** the starter plane is a four-seater with the back seats out, which fits about two medium dog crates. A large dog fills the space of two; a cat, rabbit or puppy carrier takes half of one.
- **Weight:** with full tanks the four-seater carries about 600 pounds, and the pilot is part of that. Every animal and crate has a weight on the request card.
- **Fuel against load:** taking on less fuel lets the plane lift more. A heavy load on a long route means choosing between a fuel stop, a second trip, and a lighter tank with less margin for weather. This is the loading decision, made on the ground before take-off.
- **Over capacity:** a request bigger than the plane means a second trip against the clock, or sharing it with another pilot. No request is ever impossible alone.

## The animals

The animals are not cargo. Each one has a temperament, and it changes during the flight.

- **At pickup:** some are scared and hang back from the plane; some are loving and playful and bound straight in.
- **In the air:** a scared animal settles as the flight goes on, faster on a smooth flight and slower through a storm or after a rough landing. A short line says so: the shaking has stopped, the tail is going.
- **At the hand-over:** how the animal arrives is part of the result, shown beside the payout and written in the logbook.

Nothing bad ever happens to an animal. A rough flight means a more nervous arrival, never harm.

## Why come back

In order of importance:

1. **Knowing they made it.** This is what brings real pilots back. The hand-over shows who was waiting, and the next time you play, news has arrived: an animal you flew is in its new home, came through surgery, or is safe and has a chance. The receiving rescue sends a line and a picture.
2. **Logbook.** Every animal you have flown, by name, with where it came from, where it went, why, how it took to the flight, and what became of it.
3. **Planes.** Five tiers, from the four-seat single to a twin-engine hauler, each with more room, payload and range, which open requests you could not take before. Three ship in version 1.
4. **Places and weather.** More strips and harder routes open as you fly further.
5. **Shelter trust.** Fly for one shelter often and it offers you its harder, better-paid requests first.
6. **Pilot ratings.** Milestones named after real ones, each of which opens a kind of request: longer routes, worse weather, bigger loads. This replaces the earlier "reset for a multiplier" idea. Built: the ladder is Student Pilot (adoptions and full shelters, short routes, clear daylight), Private Pilot at 3 flights (night flights, longer routes, vet requests), Instrument Rating at 8 flights and 6 relaxed arrivals (routes through the storm, flood evacuations), Commercial Pilot at 15 flights and 25 animals (larger groups), and Multi-Engine Rating at 24 flights and 20 relaxed arrivals (the Osprey Twin). A rating takes two things. First the logbook's totals must show what it asks for. Then dispatch puts that rating's checkride first on the board, in place of one of the usual requests: one set request, marked CHECKRIDE. Private Pilot is a longer route flown after dark; Instrument Rating is a scared animal carried through the storm; Commercial Pilot is a bigger group; Multi-Engine is the long way, through the storm, after dark. Delivering the animals passes it and brings the certificate; anything else leaves the checkride on the board to try again. The server checks the flight and keeps the number of checkrides passed in the logbook (`Checkrides`), so a rating cannot be bought or claimed by a client. The numbers are in `Config.Ratings` and are first guesses, to be tuned by play. The request board names the next rating and what is left to earn it; a checkride that earns one ends with a pilot certificate; and a request shared by all pilots is only offered if the pilot's rating opens its route.

There is no sanctuary and no collecting. Animals do not stay with the pilot; they go on to a home, and the logbook remembers them.

## Co-op

- A flight of up to four can share one large request, splitting the animals between planes, and shares one payout bonus.
- A request too long for one tank can be flown as a relay: one pilot carries the animals to a strip along the route and hands them to the next. Dispatch offers each leg to pilots based near it.
- Every request can be finished solo. A player who leaves never blocks the others.
- Communication is by map pings and preset callouts.
- No player can take another player's animals.

## Money

All direct purchases, with no random items, and nothing that removes a flying decision:

- Plane paint and tail art
- A second hangar slot
- A cosmetic co-pilot companion in the right seat
- One-time coin packs

## First five minutes

Spawn beside your plane with one request on the board: an adoption, two small animals, a short hop with a tailwind. Land with full assist, hand them over, and see the first logbook entry. The coins are enough for an immediate upgrade.

## Updates

A new route, shelter or kind of animal every two weeks, launched as a timed disaster request where the whole server flies one large evacuation.

## Discovery

Short vertical videos whose story is the game loop: a shelter out of time, a storm closing in, one last animal on the strip, and the hand-over at the other end. Each video carries its own promo code so we can see which one brings players in.

## What is built

A grey-box prototype, single player, saved in the Studio place file with the scripts in this repository:

- One plane, with steering, boost, fuel, and a glide when the fuel runs out.
- Three strips with town names: Gull Harbor, where the pilot starts, Pine Ridge and Otter Creek.
- A request board, shown wherever the plane is parked: three requests, each with a pickup, a drop-off, named animals, one of the four reasons, and its own pay. The reasons change pay, urgency, how many animals travel and, for a flood, how fierce the storm is.
- A storm front rolled fresh each flight, with wind, and a minimap that shows it.
- Landing by choice, with approach gates and assisted touchdown.
- Ten animal models. The ones on the request hop aboard, and hop out at the drop-off.
- Capacity. The plane holds two medium crates. Each animal has a size and a weight: a large dog fills the plane, two small animals share a crate space. A request that does not fit in one load takes a second trip, which adds pay. Two crates never reach the 600 lb limit, so what weight costs is range: a loaded plane burns fuel faster.
- Temperament. Each animal starts scared or playful. A scared one settles over time in the air; a storm or a rough landing unsettles any of them. Each animal that arrives relaxed adds a care bonus. How the plane is flown matters: gentle flying settles them, holding the controls hard over or boosting does not. The pilot carries three treats per request, each calming the most nervous animal aboard. A very nervous animal, or any unsettled one in a storm or thrown about, may be sick in its crate, which costs a cleaning fee. Their mood shows on the card, on their name label, in how they move, in lines during the flight and at the hand-over.
- Phone, tablet and desktop layouts.
- A logbook, opened from the request board: totals, and the newest 40 flights with each animal by name, the reason, the route, and how it took to the flight.
- Saving. A server script keeps each pilot's logbook and coins in a data store keyed by user ID. It checks every flight the client reports against what the game could produce, and refuses reports that come too close together. Flying itself still runs on the player's own device. Saving only works once the place is published; until then the logbook lasts for the session and says so.
- Later news. After the pilot's next flight, or the next time they come back, the logbook entry for an earlier flight gains a line about each animal: adopted, on the mend, safe until the water goes down. The Logbook button on the board says when there is news. The lines are a small fixed set chosen by reason, and do not yet depend on how the animal took to the flight.
- A map built from terrain: sea, an island under each strip with mown ground around the runway, low islets between the strips, and tall islands on the horizon outside the flying area. Nothing inside the flying area is taller than the lowest flying height, because the plane does not collide with anything. Drifting clouds overhead, and the storm drawn as dark cloud over a faint column of rain. `studio/build_terrain.luau` rebuilds it.
- A second plane and a hangar. The Heron Six, a six-seat single, costs 600 coins: four crate spaces against the Kestrel's two, 770 lb of animals against 420, a little faster, and less bothered by weight. Dispatch sends it groups of four for a full shelter or a flood, each extra animal paying 20 more. The hangar opens from the request board to buy a plane or switch between the ones owned; the server checks the purchase and saves it with the logbook. The figures follow real aircraft of each class and the names are made up.
- Aircraft models. Each plane is about 23 simple parts made in code (`PlaneModels`): the Kestrel a white and red high-wing with struts and a sprung main gear, the Heron Six a cream and teal low-wing with a cargo door. Both have a windscreen, windows, a tapered tail, wheels, a shadow, and a propeller that blurs when the engine runs. They are still angular; rounded bodies would need meshes.
- Airfields. `studio/build_airports.luau` builds one at each strip, about 150 parts each, with no collisions: threshold bars, runway numbers taken from the real heading (36/18 at Gull Harbor, 34/16 at Pine Ridge, 33/15 at Otter Creek), aiming marks, white edge lights and green threshold lights, a paved apron with a yellow taxi line, a terminal with the town's name, an animal shelter and vet with a fenced yard, a fuel tank and pump, a rescue van, trees, and a windsock that points downwind and droops in light wind. Gull Harbor has a control cab and a large hangar, Otter Creek a smaller hangar, Pine Ridge a log cabin and tool shed among pines. Buildings stand to the right of each strip's heading, beyond where animals wait, and the terrain script levels and mows the ground under them. Run it after the terrain script. Nothing happens at the buildings yet: they are scenery.
- Transitions. The request board, result panel, logbook and hangar fade in, rising a little, and fade out, in about a fifth of a second. At the last drop-off the camera leaves the chase view for a spot beside the plane, facing the animals as they hop out, drifts slowly, and eases back when the board reopens. When the result panel opens, the payout counts up from nothing and the coin total in the corner counts up with it; the total also counts down when a plane is bought. With the device's reduced-motion setting on, panels switch at once and the camera stays in the chase view.
- Shelter hand-off. Animals at a pickup wait in a row in front of the airfield's animal shelter, and hop across to the plane when it lands. At the last drop-off they hop out beside the plane, then go on to the shelter there; the camera follows and ends out on the runway, facing them in front of the building. They are shown for 8.5 seconds before the result panel.
- Shelter staff. Each airfield has a shelter worker, built from simple parts with a look of their own per strip (`ShelterStaff.luau`). They stand at the end of the row of animals, walk along when the row changes length, wave at a plane coming in and at animals leaving for it, cheer with both arms up as delivered animals come over, and bend down to pet the nearest one while they wait. Like the animals they are drawn larger than life, and larger again on a phone.
- Animal animation. Each animal is one solid mesh, so it moves as a whole body: squashed on the ground and stretched in the air on every hop, nose up then down; standing, it breathes and turns to watch the worker or the plane. A happy dog wags and bounces with its head on one side, a cat sways and bows into a stretch, a rabbit twitches and sits up tall, a frightened animal crouches and shivers, and one reaching the shelter jumps and spins once. Tails, ears and eyes cannot move on their own until the meshes are split or rigged.
- Lighting: a warm mid-afternoon sun set low enough to throw shadows across the aprons, light haze over the sea, and a gentle colour grade. Buildings, trees and vehicles cast shadows; paint and markings do not. Set by `studio/build_lighting.luau`.
- Storm look: inside a storm the picture darkens and loses colour, the air thickens, and rain streaks past the plane. It fades in and out over a couple of seconds. One soft lightning flash every 6 to 12 seconds, never for players with reduced motion on.
- Plane meshes: each plane is one smooth mesh kept in the place file (`ReplicatedStorage.RescueFlight.PlaneMeshes`), with a propeller that still turns. `studio/fit_plane_meshes.luau` sizes a new mesh and stands it on its wheels. A plane with no mesh falls back to its part-built shape in `PlaneModels`.
- Menus: the request board, logbook, hangar and result share one look: deep navy panels with a lit header and thin edge, cards outlined in the colour of their reason, buttons with a little depth, and a small picture beside each animal's name.
- First-flight guide: a pilot with an empty logbook is offered one request instead of three: an adoption, one playful beagle, from the nearest strip and back, in calm weather with no storm. A card under the minimap walks them through it in six steps (accept, take off, follow the marker, land, load, deliver), and a pulsing gold outline marks what each step is about: the request board, then Take off and Load animals. The landing step says to fly down through the gates: the destination needs no button press. On a short screen the card sits under the status lines on the right, clear of the message line. It follows what the pilot does rather than making them wait, names the right controls for keyboard, touch or gamepad, and can be skipped. The Tanks and Cockpit buttons are left off the screen for that one flight. After it, three one-line tips appear in the same card, each once, the first time it is of use, for a pilot's first few flights: tanks (parked), cockpit (in the air) and treats (the first time an animal aboard is scared).
- Landing assist: a plane already lined up is taken as soon as it enters the approach funnel. One that is not is left to the pilot until 150 studs from the runway, so there is time to line up for a smooth landing.
- Screen text: the lines under the fuel bar wrap in a narrow column clear of the status lines, and labels pinned to the world stack upward instead of overlapping.
- Fuel against load, on every plane: parked with a request in hand, a Tanks button (F on a keyboard, B on a gamepad) steps through full, three-quarters and half. Fuel is weight, so a plane fuelled light flies faster and burns less, and every plane gets a little quicker as its tanks empty; animals aboard now cost speed as well as range. The button shows what each level is good for (seconds of flight, how much faster) beside the time to the next strip. The choice lasts one take-off: every landing goes back to full. Fuel left behind is also weight the plane can lift, and a load too heavy for full tanks caps the level, but with the two planes built the cabin fills before the weight limit does, so that cap never bites yet. It will on the larger planes.
- Proportions: animals are drawn oversized (`AnimalModelScale`) only while the plane is in the air, so they can be seen from above. Once it is low and within `AnimalNearRange` of their strip they ease down to `AnimalHeights`, sized against the people (an adult is about 9 studs) and against each other: a labrador about 6, a beagle about 5, a kitten under 3. That is still a little larger than life. The planes are drawn `PlaneScale` (1.6) times their model size, so that they stand properly against the people and buildings; the camera, the hangar and where the animals wait beside the plane are sized to match. Parked beside animals waiting to load, the camera comes round close to them with the plane behind, and stays while they hop in.
- Airfields (`studio/build_airports.luau`): buildings have framed windows, doorways with canopies, trim, roof details, benches, planters and lamps; the hangar has ribbed sliding doors; the home tower has a rail, a mast and a beacon. The rescue van and a fuel truck are models with cabs, glass, lights, hubs and lettering. Nothing has collisions.
- Life around the airfields, all drawn by the client and all still under reduced motion: the tower beacon turns, a flag at each terminal flies in the day's wind, gulls wheel off the home strip, and the rescue van drives down the apron to the shelter as the plane comes in with animals for that strip. The fuel truck does not move yet.
- Someone waiting: whoever the animals are flown to stands at the drop-off from the moment the request is accepted, past the end of the row from the shelter worker, under a sign: the adopting family (an adult and a child, "Biscuit's new family"), the vet, a foster carer for flood evacuees, or a rescue volunteer when a shelter is full (`ShelterStaff.Waiting`). They wave the plane in, cheer as the animals come over, and bend down to pet the nearest one. They are simple block figures like the shelter workers, with no voices or names of their own yet.
- Title screen: the game opens on the plane parked at Gull Harbor with the camera drifting round it, the name, and a Fly button. Pressing it (or the Act key) eases the camera back behind the plane and brings up the request board. The name on it is the working title.
- Hangar view: the Hangar button takes the camera inside a hangar (`studio/build_hangar.luau`, a closed room kept far from the map) where the planes are shown one at a time, turning slowly on a painted circle. A panel gives each one's name, room, lift and speeds, with arrows to step between planes and one button to buy it or fly it.
- Cockpit view: a button beside the fuel bar (V on a keyboard, D-pad up on a gamepad) swaps the chase camera for the pilot's seat while in the air: the left seat, as in any light aeroplane. The airframe is hidden and a modelled cabin is drawn in its place. In front of the pilot are the six standard flight instruments, all working: airspeed with its coloured arcs, attitude, altimeter (the long hand goes round once in a hundred), turn coordinator, heading indicator and vertical speed. The middle of the panel has three warning lamps (low fuel, ice, storm), a GPS showing the town the flight is bound for with bearing, distance and time to go, and a radio. On the right are fuel and revs, kept clear of the touch buttons, then oil and a flight clock. There is a yoke at each seat that turns and slides with the plane, a throttle that goes in with boost, a red mixture knob, a compass on the glareshield, the engine cowl ahead, and the wing outside (overhead with a strut on the Kestrel, below the windows on the others). Along the bottom of the panel are the magneto key, a row of switches (the landing light and fuel pump go on for take-off and landing, pitot heat up where ice forms), the flap lever (a notch for take-off, down to land) and the circuit breakers; a placard names the plane. From the seat the Land button moves up over the cowl, clear of the instruments. Messages go up into the windscreen with it. In the air the screen is kept sparse in either view: only the airfield the flight is bound for is marked from afar, in gold with its distance, while the others show their name once the plane is close enough to land there; the corner shows the bonus, the wind and who is aboard, and coins and the waiting list appear on the ground. A floating label that would sit behind the minimap or the first-flight guide's card drops just below it instead. The guide's card hides while the logbook is open. Each request card gives the facts of the flight in one short line each: distance and whether the storm is on the route, trips and weight, and the pay. The Osprey Twin has a throttle and a mixture knob for each engine, two needles on its tachometer, and its engines out on the wings. The view banks and pitches with the plane, except for players with reduced motion on. On the ground the camera goes back outside, where the animals are. A Look back button (R on a keyboard, D-pad down on a gamepad) turns the pilot round to the crates, where each animal sits in its own crate with a tag giving its name and how it is doing; a scared one trembles.
- Time of day: each board is dealt an afternoon, a sunset or a night (about one in four at sunset, one in five at night), and its heading says which. A pilot's first two flights are always by day. It changes the look and nothing else. The sky fades from one to the next; night is a bright moonlit one with stars, so the ground and the sea stay easy to see. At sunset and at night the apron lamps come on, the runway's edge and threshold lights are drawn larger, and the plane shows a red light on its left wingtip, a green one on its right, a white one on its tail, and a landing light in the nose for take-off and landing. The cockpit's instruments stay lit. The logbook writes down when a flight was flown at sunset or at night, and counts the night flights. An apron lamp casts light only while the plane is within range of it, and that range is shorter on a phone or tablet. The landing light is tipped down to fall on the runway ahead.
- Result panel: the title in the lit header, the story under it, and the payout in gold.
- Sound effects, beside the engine and storm loops: tyres chirp at touchdown (louder and lower after a rough approach), a click as a panel opens or a request is accepted, coins while the payout counts up and a chime when it finishes. All are from Roblox's licensed library and their ids are in `Config.Sounds`. Each animal is set up to bark or meow as it hops out, but `Bark` and `Meow` are empty. Four barks and two meows, generated with ElevenLabs, are in `assets/sounds`; one of each needs choosing by ear and uploading to Roblox, and its id put in `Config.Sounds`. Nobody has listened to any of the effects yet.
- A third plane, the Osprey Twin: six crate spaces, the fastest of the three, and so heavy with full tanks that it lifts only 260 lb of animals. A full cabin means going at three-quarters or half tanks. It costs 1,500 coins. Its airframe is a generated mesh with a part-built propeller blur on each engine.
- Team requests (`TeamJobs` on the server, `Config.Team`): two jobs are always open to every pilot in the server, and the board offers one of them as a fourth card. A relay takes one or two animals between two airfields by way of a third, a leg at a time, handing over wherever makes the longer leg shortest: whoever flies a leg leaves them at the next airfield, calm as they had become, for the next pilot, and one pilot alone can fly every leg. A closing shelter has seven animals to move, and each pilot takes what their plane can carry. Each load pays as an ordinary request; when the last animal arrives, every pilot who carried one gets 60 coins and is told; a pilot who has left by then has the coins added to their saved logbook. A load that does not arrive, or whose pilot leaves, goes back to wait. Team requests have their own ten animals, so none is ever on two boards at once. A pilot on their very first flight is not offered one.
- Other pilots: each client tells the server where its plane is eight times a second, and the server passes that on, so pilots see one another's planes in the air and on the ground, with a name over each and a dot on the minimap. They are pictures only: nothing collides.
- Callouts and pings: with another pilot in the server, a Call button under the minimap (C on a keyboard, D-pad left on a gamepad) opens six set things to say, such as "Storm ahead" or "I'll take the next leg". The callout shows on every pilot's message line with the caller's name, as a gold label where they are, and as a ring on the minimap for eight seconds. The server allows one every three seconds. There is no typed chat.
- Shared-job panel: under the minimap, while another pilot is about, a small panel lists the two team requests: for the relay, each leg and who has it or where the animals are waiting; for the closing shelter, how many are safe, how many are waiting, and who is in the air with how many.
- Six airfields: Gull Harbor, Otter Creek and Seal Rock south of where the storm front lies; Pine Ridge, Cedar Bay and Driftwood Key north of it. Each has its own buildings, shelter worker and gate colour. No one pilot is asked to carry animals more than 3,800 studs in one hop (`Config.MaxLeg`); towns farther apart are joined only by relays.
- Icing and wind aloft: the wind grows stronger with height, up to double at the ceiling, so climbing helps with a tailwind and hurts into a headwind. Above 210 studs ice builds on the wings, twice as fast inside a storm: the plane slows by up to 30 percent and burns up to 60 percent more fuel, and past four-fifths iced it sinks whatever the pilot does. Below 210 the ice melts in a few seconds. A height readout and an ice bar sit beside the fuel bar, the screen edges frost over, and the warning line says what to do.
- The client is one script and seven modules (`ReplicatedStorage.RescueFlight.Client`): `Ui`, `Sounds`, `Sky`, `Coach`, `Views`, `Ambient` and `Others`. The main script keeps the plane, the HUD, the board and the mission. Plane and animal textures are asked for at the start.
- Unit tests for the flight rules, the request rules, the planes, the logbook, later news, team requests, and saving and loading. `tests/Autopilot.luau` is a test pilot that flies a whole request through the client's test hooks; it is not kept in the place.

Not built: the two larger planes. Sounds are placeholders. Team requests, callouts, the shared-job panel and other pilots' planes have only been tested in Studio with one real player and a made-up second pilot driven by test hooks on the server (`DebugTeamHelp`, `DebugTeamHold`, `DebugGhost`, `DebugGhostCall`); two real players have not yet been in the same server.

## Build order from here

1. **Requests and reasons.** Built, as text: the hand-over does not yet show anyone waiting.
2. **Capacity and temperament.** Built, with the choice between fuel and load.
3. **Logbook, and saving.** Built. Saving is untested against a real data store: that needs the place published.
4. **Later outcomes.** Built as a first version: fixed lines by reason.
5. **A second plane, bought with coins.** Built: the six-seat single. The six-seat twin is built too.
6. **Co-op.** Built as a first version: shared requests, relays, and seeing other pilots. Untested with two real players.

## Version 1 scope

- **In:** one island map with six strips, three planes, twelve kinds of animal, four request reasons, room and weight limits, animal temperaments, four hazards, shared-request co-op, the logbook with later outcomes, the shop, and saving.
- **Out for now:** loading animals on foot, trading, night flying, and more maps. Relays are undecided (see Open decisions).

## Risks, in the order to test them

1. **Route and fuel decisions on a phone.** The prototype suggests this works, but only scripted flights have tested it. It needs flying by hand.
2. **Do the reasons change how a flight feels,** or are they only text? Test with the board and two reasons before building the rest.
3. **Is a logbook enough reward** without something to collect? Watch whether playtesters open it unprompted.
4. **Co-op with strangers and no chat.** Check that pings and callouts are enough, and that sharing a request feels better than flying alone.
5. **Content depth.** Measure how long playtesters take to see everything.

## Open decisions

- **Still to ask the chief pilot:** what a real request lists about each animal; typical crate and animal weights; and whether the 600 pounds should be shown to the player as a number or as a simple gauge.
- **Animals only, or people too:** the game is animals only. Confirm.
- **Name:** "Rescue Flight" is a working title. Something that states the instruction, like "Fly Animals Home", may do better in search.
- **Audience:** the 16-and-up launch framing rests on an unverified claim (see the research summary). Recheck it before anything else depends on it; an animal theme normally skews younger.
- **Relays:** the earlier draft cut them from version 1, but real requests go out to pilots along the route precisely so they can be relayed. A relay is also co-op that needs no chat: each pilot flies one leg and meets the other at a strip. Recommended: build shared requests first, then a relay that one pilot can also finish alone with a fuel stop, and decide on version 1 after testing it.
- **Angel's Wings Transport tie-in:** none, a quiet credit, or a branded plane skin. Recommended: a quiet credit. No donation claims.
- **Lookalikes (checked 2026-12-23, Roblox search, top ten results for twelve queries):** no game found that combines piloting a plane, rescuing animals and co-op runs. Nearest neighbours:
  - *Wildlife Rescue Sim* (launched Dec 2026, ~250K visits): ranger job sim in a 4x4, with a rescue helicopter as a late unlock. Closest in theme; flying is not its core.
  - *RotorOps* (~8.3M visits): realistic helicopter rescue of people.
  - *Flight World* and *Pilot Training Flight Simulator*: cargo and passenger flying with real aircraft, 1–3K concurrent players.
  - *Fly For Animals*, *Fly and Catch Animals*, *Throw Planes For Animals*, *Snipe For Animals*: a current "... For Animals" clone wave of launch-and-collect games. Avoid a name in that pattern.

## Why this idea (research summary, December 2026)

- Pet and animal collection is the current wave on the Roblox charts, but "Steal a ___" and brainrot clones are saturated and get demoted. Moving animals on, instead of collecting them, sets this game apart from that wave; it also gives up the wave's main hook, which is risk 3 above.
- Co-op runs with a finish line have retained players better than passive-income games.
- New games release first to age-checked players 16 and up, and adults are the fastest-growing group.
- Text chat requires an age check, so the game must work without it.
- A solo developer with an AI assistant driving Roblox Studio can realistically ship a small co-op game with one map in 2–6 weeks.

Several of these figures came from secondary sources and should be rechecked before relying on them.
