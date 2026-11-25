# Iron Meridian — Game plan

**Status** — First campaign slice in playtest. Timing, scale, and scoring targets below are starting points.

The campaign follows one train carrying a replacement Aster relay core across
the continent. The first playable route begins at Port Kestrel, crosses
Switchyard, and transitions at Harrow Junction into Harrow Viaduct. The last
stop in this slice is Aster Station. Harrow is the physical endpoint of one
chart and the starting coordinate of the next. Train hull and a bounded
salvage allowance carry forward through a local checkpoint. Campaign expansion
and competitive modes below remain planned.

## The game

Command an evacuation train and the defenses that keep it moving. Read incoming threats, choose a route, deploy weapons, and decide when to give the train's power to traction, heavy guns, or infrastructure. You win by getting your passengers out. In a good mission, you change your plan at least once because a crossing, enemy formation, or exit changes the situation.

The current prototype proves the power switch, four weapon roles, and separate attacks on the train and gate. Its first and last assaults start at 0:00 and 2:15 in-game. One browser win took about 2:44 in-game, faster in real time with 2× enabled. The opening, two approaches, and exit fit into one glance. There is little reason to leave overview, and a player who solves the opening can largely execute the same plan to the finish. Keep this map as a short training mission.

## Camera and sense of scale

- **Start at the train.** The first shot frames the locomotive, its cars, the first junction, and nearby defenses. Depot sidings, signal gantries, bridge spans, and industrial blocks give the train a visible size reference. The detail view shows couplers, mounted weapons, and damage on the part that took the hit.
- **Overview fills the display.** The entire playable map fits inside the visible safe area. The black chart, contour lines, grid references, and surrounding district linework extend past the playable boundary and fill the remaining viewport on every side. On a tall display, the game draws more chart above and below. On an ultrawide display, it draws more on the sides. The safe area governs controls and labels only. No letterbox bars, stretching, or clipping of playable objectives. Test at 16:10, 16:9, 21:9, and a narrow browser window.
- **Give zoom three useful scales.** Overview shows districts, train route, and critical alerts. Sector view shows where the next fight will happen and which guns cover it. Close view shows the individual contacts, firing lines, hardpoints, and damage. Line weights and labels adapt across levels so the map remains readable. The starter target is an overview-to-detail range of roughly 5×, tuned against representative screens.
- **Make moving around quick.** Wheel zoom anchors to the cursor. Drag pans. **0** fits the operation, **F** returns to the train, and numbered sector shortcuts and clickable alert markers jump to distant trouble. Show the selected route and train progress in overview, including when the player is inspecting a different sector.
- **Make the large map matter.** The train and its next exit should routinely be in different camera views. One fight can be underway at the train while an attack develops at a bridge or relay ahead. Off-screen alerts identify the location, threat, and time to act. Players can roam and inspect without missing crucial information or being forced to babysit the camera.

## Level roster

| Mission | Layout | Decision that changes the run |
| --- | --- | --- |
| **Saltland** | One short route from depot to gate with two incoming lanes | Training for placement, targeting, and switching between Drive and Weapons |
| **Switchyard** | Three distinct districts connected by an asymmetric rail network with a physical fork, an exposed shortcut, a sheltered bypass, and two ways into the terminal | Throw a switch before the train commits. Locate interceptors ahead, decide whether the shorter route is worth the risk, and defend the crossing the train actually takes. |
| **Broken Viaduct** | A gorge, a high bridge, and a lower crossing approached from opposite sides | Bridge spans can lose sections. Defend the repair crew or commit to the other crossing. Show bridge integrity and closure on the map before the route changes. |
| **Blackout Terminal** | A surface approach, a tunnel, and a station with blind platforms | Spend power on a relay to reveal movement beyond the train's local sensors, or commit with less information. Known track and structures always remain on the chart. |

**Build Switchyard first.** Start close at a depot where the player can place two guns. The opening pressure covers the first junction and teaches how to read an incoming contact. Midway through the mission, threats at the train and the rear approach overlap while a terminal warning comes in from ahead. The train commits at a clearly marked switch and the enemy response changes with the chosen route. The finale tests the defenses built at the chosen terminal approach. Each district gets its own rail geometry, infrastructure symbols, and visual landmarks, all drawn in linework over black.

Author distinct event chains for both branches. Show a switch’s last safe throw point and preview the consequences for arrival time and current threats. Prevent trap states where a visible valid route silently becomes unusable. A timed emergency route or a visible fail condition resolves cases where the player loses both options.

## Menu and player flow

1. **Main menu** — Continue, Operations, Challenge, Settings. Continue opens an existing campaign checkpoint. The opening artwork can be a large live line model of the train in profile, with the same visual language as the diagnostic view.
2. **Operations** — An original rail-network map shows the training mission and available operations. Select a node for the route, objective, threats, and terrain preview. A local campaign later connects these nodes and carries train damage and unlocks between missions.
3. **Briefing and deployment** — Show the route, passengers, win condition, and starting salvage. Inspect a weapon, place an opening defense, see what **Drive** and **Weapons** change, then dispatch. The first mission teaches one action at a time, through map cues.
4. **Live play** — Full-screen chart with edge-mounted controls. Keep the train profile and show a large damage-responsive model when the player inspects a contact. Show urgent orders on the chart or as jump links. Esc opens Resume, Controls, Restart, and Return to Menu.
5. **Debrief** — Show passengers evacuated, train hull, mission time, and a short incident timeline the player can inspect. Offer Retry, Next Operation, or Compare Run as appropriate. An early loss identifies the hit or breach that ended the run and where it happened.
6. **Settings** — Volume, remappable shortcuts, pan and zoom sensitivity, reduced motion, text size, and fullscreen. Save settings locally.

## Pacing and replayability

| Mode | Initial duration target | Rules |
| --- | --- | --- |
| **Training** | 3–5 active minutes | Short authored scenarios, pause and 2×, explain power, targeting, and camera. |
| **Operations** | 10–14 active minutes for a standard mission | Three connected phases with pressure moving around the map. Threats escalate through decisions and changing objectives. Allow pause and local checkpoints. |
| **Challenge** | 8–12 active minutes for a ranked clear, with a 15-minute cap | Same contract, seed, starting kit, and rules for every player. Each route and encounter can be studied and replayed. |

A standard mission earns its length with an opening deployment, at least one consequential route decision, concurrent threats in separate sectors, and a distinct extraction fight. Travel between districts should contain decisions, with brief gaps to inspect the next sector or reposition defenses. Repeated artillery waves, extra health, and long empty rail stretches would inflate time without creating new decisions. Log first critical contact, first meaningful power switch, route commitment, and time between major decisions in playtests. Early losses should be possible from readable mistakes. A proposed first benchmark is that fresh players get a chance to understand at least one threat and respond before an unrecoverable failure.

## Competitive play

Start with **asynchronous ranked contracts**. Players compete on the same mission with the same seeded events, starting salvage, weapons, and difficulty. Offer one featured weekly contract and keep practice unrestricted. Ranked contracts run at 1×, with a fixed deployment window and no time freeze after dispatch. Campaign upgrades and progress stay out of ranked runs.

Rank completed clearances first by **passengers evacuated**, then by **train hull remaining**, then by **active elapsed time**. When a contract starts with a fixed passenger count and has no optional pickups, all successful runs tie on passengers and compete on hull, then time. Later contracts can add optional pickups for a route risk that changes the passenger total. Credit a rescue only when the exit objective is secured. Failed attempts go into the player's history and personal best breakdown. Exact ties share a rank. Keep a single board per contract and rules version, and publish these rules in the briefing and debrief.

Ship local challenges and replay verification first. Record inputs against simulation ticks with the map version, rules version, and seed. Use reproducible simulation and input ordering, then have the server verify runs from the replay for any public board. The server calculates results and accepts uploads only while a contract's rules version is supported. Replay verifies simulation time. Public ranked play also needs a server-issued session and a defined timing and reconnect policy to enforce the live time limit. Test replay parity across web and desktop, time limits, disconnect handling, duplicate submissions, and reproducible results before opening a public season. A shared top-run replay lets competitors learn from actual placements and decisions.

Consider head-to-head play after the ranked contract proves repeatable and worth replaying. A candidate is two commanders running the same operation in parallel, with progress and damage shown live. Measure interest in rematches and route variety before funding real-time netcode or more elaborate PvP rules.

## Build order and review gates

| Milestone | Deliverable and acceptance check |
| --- | --- |
| **1. Menu and play flow** | Main Menu → Operations → Briefing → Deploy → Play → Debrief → Retry or Menu. Verify keyboard and pointer input, settings persistence, and separate restart and exit behavior. Train and enemy models read clearly over the chart. |
| **2. Full-bleed camera and Switchyard** | An authored three-district operation, full-map overview without bars at all target aspect ratios, and both routes playable to the end. Test starting focus, zoom anchor, pan bounds, sector jumps, off-screen alerts, and return-to-train. |
| **3. Mission pressure and balance** | All four weapons have a place, both routes have credible winning strategies, and a shifting threat rewards revising a plan. Watch fresh desktop players complete or lose a run and explain why. Tune duration against those runs. |
| **4. Challenge and replays** | Launch a versioned seed from the menu, finish under competitive rules, and see the same result on replay. Test that stalling or deliberately taking damage gives no scoring advantage. Add public verification and leaderboards once fairness checks pass. |
| **5. Campaign** | Add Broken Viaduct and Blackout Terminal with distinct terrain rules, a branching rail map, repair and upgrade choices, and save/resume between missions. Validate progression on a complete route before expanding the roster. |

Keep Flutter and Flame for the first slice. Put the map graph, hardpoints, hazards, sectors, and event definitions in mission data. Keep the simulation independent of the camera and screen widgets so campaigns and ranked runs use the same combat rules. The renderer consumes map data for both the wide overview and close-up chart. No change to Regun is required.

**Decision for review** — The first product milestone should be one polished flow from the main menu through a full Switchyard mission and debrief. The criteria that matter most are whether the overview feels big, whether alerts make it worth moving the camera, and whether both routes create different memorable fights.
