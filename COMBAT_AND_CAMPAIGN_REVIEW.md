# Iron Freight combat and campaign review

*Design proposal for review · 25 November 2026*

**Iron Freight is a moving-front tower defense game.** Escort the same train across a continent, read where the next attack will develop, and build the guns that can hold it. The train makes each defense temporary. It also gives the player a reason to keep a gun behind, put a gun ahead, or coast under weapons power long enough to survive both fights.

My recommendation is to increase how many enemies arrive **together**, add short setup times for field construction, and let clearly marked demolition units damage guns. Keep the Rail Lance's heavy hit for the first balance pass. Focus that pass on Switchyard, prove that its decisions hold up in Harrow Viaduct, then build the campaign outward from those two legs. The proposed full route has **12 authored operations, nine played on a single journey**.

## What the current build tells us

| System | Current behavior | Design consequence |
| --- | --- | --- |
| Enemy volume | Switchyard has 28 authored contacts across six raids. Harrow Viaduct has 21 across five. Both counts include three rear Interceptors. Most raids total four or five contacts, spread across 14–25 seconds. [Mission definitions](lib/gameplay/simulation/missions/campaign_maps.dart) | Two lanes are present, but individual arrivals rarely force a choice between them. |
| Downtime | At steady Drive speed, the nominal gap from the last spawn in one raid to the first in the next is about 11–29 seconds. At steady Weapons speed it grows to about 85–160 seconds. Existing enemies can still be fighting during those gaps. [Train speed and raid scheduling](lib/gameplay/simulation/operation.dart) | Slowing down gives the player stronger guns and delays the next raid. That can turn a power trade-off into a way to keep each fight isolated. |
| Rail Lance | Mk 1 deals 79 hull damage on a 2.8-second charge cycle, enough to kill a Skiff, Interceptor, or Scrambler in one hit. A Bastion has 118 HP. Today a gun can hold a full charge while waiting for a target. Calculated from the current upgrade multiplier, Mk 3 deals 118.5 damage and crosses the Bastion one-shot threshold. [Weapon and damage rules](lib/gameplay/simulation/operation.dart) | Spaced arrivals let the same gun reload between targets. Adding enemies one by one can feed the same strategy. |
| Construction and damage | A gun occupies its pad immediately and starts at zero charge. The firing cycle already delays the first shot. Guns have no HP. Scramblers slow their charge. Upgrades apply immediately, and recovering a gun instantly returns 70% of its total investment, rounded down. [Tower and placement rules](lib/gameplay/simulation/operation.dart) | Players can react late with little risk to the investment. A gun that has earned its cost can be moved forward quickly by selling and rebuilding. |
| Salvage | Each leg has five +80 supply stops, plus salvage from kills. Initial salvage is 120. Stations carry over remaining salvage up to a cap of 235. [Supplies and checkpoint rules](lib/campaign/campaign_progress.dart) | Higher enemy density also increases buying power. Track the economy alongside difficulty or the opening wins can finance a stronger version of the same strategy. |
| Campaign | Two playable legs plus Saltland Training. The front-end chart draws two rail stretches and three named stations. Saves record the leg index, hull, and salvage. [Campaign chart](lib/campaign/campaign_front.dart) · [Checkpoint rules](lib/campaign/campaign_progress.dart) | The existing chart gives us a starting point. A continent crossing needs a real route with choices, progress, and checkpoints tied to stations. |

### Baseline simulation

I ran the current combat simulation at 1× with 120 starting salvage and full hull for each mission independently. The scripts built when the train or a contact came near a pad, switched to Weapons when a powered gun had a suitable target, and kept their guns. They used the direct route with no upgrades, recovery, or manual target designation.

| Strategy | Switchyard | Harrow Viaduct |
| --- | --- | --- |
| Mixed defenses | Won in 4:43. Hull 82, terminal 89. Peak 3 live contacts, longest clear interval 27s. | Won in 3:54. Hull 100, terminal 100. Peak 2, longest clear interval 32s. |
| Rail Lances along the route | Won in 4:57. Hull 82, terminal 100. Peak 3, longest clear interval 34s. | Won in 3:56. Hull 100, terminal 100. Peak 3, longest clear interval 21s. |
| Rail Lances confined to the first four pads | Lost the terminal at 3:29. | Lost the terminal at 2:55. |

This reproduces the broad strategy behind the spawn-camping report. The exact pad or moment from your run remains unverified. A fixed opening battery can already lose to threats farther up the route. A rolling Lance-only defense still clears both legs with little pressure to change weapons. The 20 existing campaign and operation tests passed as well. Those results establish behavior and a baseline for balancing. A player session is still needed to judge readability, tension, and enjoyment.

## How the next version should play

### 1. Build raids around overlapping objectives

Increase Switchyard from 28 to roughly **40–44 authored contacts** for the first trial. Keep the first attack small. Put most of the increase into the junction, freight district, and terminal fights, where players already know the controls. Aim for **6–9 enemies in a major raid**, with several contacts reaching useful firing range at the same time. Measure when they actually reach a gun or objective. Spawn times alone can hide the overlap when roads differ in length.

- **Opening.** Teach the road attackers and the train hunter. Let the player see both and understand why a Mortar or Repeater helps.
- **Junction.** A Bastion leads Skiffs down one road while an Interceptor emerges at a previously used entrance behind the train. Give advance notice of the source, target, and time. A Lance can take the Bastion's drive out while a separate gun covers pursuit.
- **Freight district.** Fast Skiffs reach a junction in a pack. A Scrambler arrives on an adjacent approach close enough to interfere with the battery, with enough spacing to let an Arc Projector counter it. Direct and bypass routes change which encounter reaches the train first.
- **Terminal.** Give the player a final fight spread across the terminal approach and the train. Keep it possible to prioritize one front and absorb a manageable loss on the other.

Keep the main raids tied to geography. After the first junction, test a **marked pursuit reserve** if the train spends long enough in an exposed district. Start with a 30–40-second active-time window and an explicit countdown. Clear the reserve when the train leaves the district. Cap it at one per district, with no additional payout beyond that district's assigned salvage budget. This closes the long coasting gap while giving the player time to inspect, deploy, and make a deliberate power switch. Tune the warning against actual travel times and avoid stacking it on a major raid already at full pressure.

Valve's *Left 4 Dead* presentation distinguishes pacing from difficulty and describes alternating bursts with recovery. That supports measuring when decisions pile up and when the player has room to regroup. Matthew Davis's *Into the Breach* postmortem shows how committed enemy intents can become the material of the puzzle. Here the countdown should tell you where to look and what is at risk, while leaving you free to decide how to respond. [Valve AI pacing presentation](https://valvearchive.com/Presentations/AIIDE%202009/ai_systems_of_l4d_mike_booth.pdf) · [Subset Games design postmortem](https://media.gdcvault.com/gdc2019/presentations/Into%20the%20Breach%20Postmortem%20Final.pdf)

### 2. Let deployment take time

| Question | Proposed starting rule |
| --- | --- |
| Should a gun work as soon as I place it? | **Before dispatch, place guns fully assembled.** Their firing charge still follows the power rules. **In the field, give them a short setup.** Try 2s for Repeaters, 3s for Arc Projectors and Mortars, and 5s for Lances. Show a ghost outline and visible countdown on the pad. |
| Should there be a cooldown? | Use a **per-gun setup timer and the existing shot cycle**. During field setup, build the first charge in parallel when the power mode permits. A new gun can fire when both are ready. This keeps the first shot predictable and avoids two unexplained waits. Pause freezes active timers. |
| Can it take damage? | **Yes, from a readable source.** Keep the four current roles intact. First test one marked Demolition unit in the freight district. On its authored route it can stop to breach a nearby gun. It shows a line to the pad and a committed windup. Killing it or disabling its drive during that windup cancels the shot. Test three hits to destroy an intact gun, with room for an alert to reach the player after the first hit. |
| Can I recover or repair it? | Test a short **3s recovery**, during which the gun is offline and can still take damage. Show the return before committing. Start from the existing 70% rate scaled by remaining gun health, and pay it once on completion. Let a replacement use the original setup rules. If one breach then cascades into an unrecoverable run, test limited repair at secured districts. |
| What about upgrades? | Keep existing Mk upgrades for the initial raid comparison. If Mk 3 Lances still displace every other weapon, test one role-specific choice such as stronger drive disruption versus improved sustained fire, and compare it with the current flat damage and range. |

*Factorio* demonstrates why an explicit attacker target and repair rule matter. Its turret has health, and nearby military structures can draw a biter's attention. Iron Freight can use a narrower rule because one player is already monitoring the train, terminal, and distant pads. Knuckle Cracker's *Creeper World 4* makes the time and supply needed to extend a defensive line part of the strategy. *Defense Grid* and *Kingdom Rush* offer examples of giving weapons different jobs through placement and upgrades. Those games support the design direction. The proposed seconds and damage thresholds are values to test in Iron Freight. [Factorio turret](https://wiki.factorio.com/Gun_turret) · [Factorio enemy priorities](https://wiki.factorio.com/Enemies) · [Creeper World 4](https://knucklecracker.com/games/creeper-world-4/) · [Defense Grid](https://store.steampowered.com/app/18500/Defense_Grid_The_Awakening/) · [Ironhide on tower upgrades](https://www.ironhidegames.com/News/Details/487)

### 3. Make camping a choice with a cost

Keep enemy entries visible. A good firing position should pay off. A Lance guarding a feeder should be able to kill a single contact there, while a pack arrives before it reloads or a second attack threatens another objective. Use the current counter relationships before widening the roster. A Repeater follows up quickly, a Mortar rewards bunching, an Arc Projector suppresses Scramblers, and a Lance stops the thing that absolutely has to die.

Compare staged raids with the same total enemy HP and then with higher headcount. Keep total available salvage in the same ballpark during the comparison by sharing payouts across denser groups. If Lance-only still dominates across routes, inspect its range coverage and Mk 3 one-shot threshold before changing base damage. The opposite failure is a scripted encounter that demands one exact gun. Accept a route only when at least two materially different loadouts can solve it.

## The continental rail chart

The reference screenshot shows why a campaign map can sell the journey before the first fight. One view gives you a point of departure, the shape of the continent, reachable crossings, and distant territory. Iron Freight can do this with an original rail atlas. Put the train at the current station, trace the route already taken, and show available outgoing tracks with a short risk and reward preview. Use dark contours below the rail network and distinct shapes for the current station, completed legs, available branches, and locked routes. Keep Port Kestrel and Aster Station visible in the fit-to-continent view. Clicking a reachable route opens the briefing. The completed route remains visible after arrival, and replaying a cleared leg leaves the journey checkpoint intact.

*FTL* demonstrates how power decisions in single encounters add up across one vehicle's journey. *Last Train Home* makes the same train and its upkeep the thread between crises. EXOR's *Riftbreaker* campaign gives players different reasons to visit distinct biomes and outposts. For Iron Freight, a branch should change an objective, available resource, or threat pattern before it changes the scenery. [Giant Robot Game developer page](https://filiph.itch.io/giant-robot-game) · [FTL](https://store.steampowered.com/app/212680/FTL_Faster_Than_Light/) · [Last Train Home](https://store.steampowered.com/app/1469610/Last_Train_Home/) · [The Riftbreaker campaign overview](https://www.youtube.com/watch?v=pU1WU78f6UI)

### Proposed roster

These are 12 operations across six shared legs and three pairs of alternative routes. A single crossing plays nine. Saltland Training sits outside the campaign. Harrow Viaduct currently ends at Aster. In this proposal it ends at **Ravine Exchange**, and Aster is the final delivery.

| Sequence | Operation | Decision that makes the map distinct |
| --- | --- | --- |
| 1 | **Switchyard** | Keep an aft gun through the first pursuit or recover it to strengthen the exposed freight crossing. |
| 2 | **Harrow Viaduct** | Take the exposed upper crossing or the longer low crossing with pressure from both banks. |
| 3A | **Salt Causeway** | Rush across a stretch with sparse pads or spend time securing the last battery before entry. |
| 3B | **Freight Belt** | Use plentiful industrial pads and gather supplies while demolition teams threaten your investment. |
| 4 | **Floodworks** | Use power to close one attack route temporarily while the train coasts, then defend the open approach. |
| 5A | **Relay Ridge** | Hold an exposed signal station to reveal the following ambush ahead of time. |
| 5B | **Black Tunnel** | Commit to the shorter route with limited sensor coverage and fixed, known warning points. |
| 6 | **Dry Docks** | Hold through a loading stop for supplies or leave early and preserve hull under lighter fire. |
| 7A | **Long Grade** | Keep traction on through an exposed climb while light guns cover repeated pursuit. |
| 7B | **Cinder Pass** | Prepare a compact defense for a heavier but more predictable attack and reach the repair junction. |
| 8 | **Blackout Terminal** | Protect a signal relay while the terminal comes under attack from a second sector. |
| 9 | **Aster Station** | Deliver the core and defend the transfer under simultaneous train and terminal pressure. |

Start with six playable operations covering the first branch and its rejoin. Use Switchyard, Harrow Viaduct, Salt Causeway, Freight Belt, Floodworks, and a shortened Aster finale for this milestone. A player can finish a five-operation journey through either branch. Show previewed hazards, arrival station, and expected reward in the briefing. Carry train hull and bounded salvage through each handoff. At a designated service stop, offer a simple repair-versus-supply trade and test recovery from low hull on the following leg. Store progress by stable station and operation identifiers before inserting stages, and explicitly migrate current two-leg checkpoints. A test campaign should have an actual end-to-end route before more branches are added.

## Review and playtest gates

| Pass | Evidence to look for |
| --- | --- |
| **Raid density** | Compare current and denser Switchyard schedules under Lance-only, mixed, and rapidly recovered defenses. Measure peak threats near guns and objectives, longest period with no actionable event, train hits, breaches, salvage earned, and unused salvage. Record when the player spends, recovers, switches power, and changes camera focus during a warning. |
| **Deployment and damage** | Compare density alone with density plus setup time. Add the Demolition unit once placement timing feels understandable. Test that a late placement can still help, losing a first gun can be recovered from, and the player can identify what damaged it from a different camera view. |
| **Branch choice** | Run both branches at normal speed with no manual targeting first, then with manual priority. Confirm that at least two loadouts can clear each route, that the safer-looking route actually offers a different problem, and that the terminal can still be defended after early hull damage. |
| **Player check** | Ask new players to explain where the last attack came from, what it threatened, and which decision altered the outcome. Watch at least one returning strategy player try to break the economy. Treat the first small group as evidence of usability and tuning direction. |
| **Campaign scale** | Add the first atlas branch when Switchyard and Harrow both sustain worthwhile decisions. Verify station handoff, save/resume, recovery from a poor leg, and replay from a cleared node. Then expand toward the full roster. |

Use recorded event counts and short observation sessions together. Mega Crit's GDC presentation describes the practical value of early instrumentation and sustained player feedback during balancing. The first review should turn on three questions. **Did the player change their plan? Did they understand why? Did they want to take the next leg?** [Mega Crit balance talk](https://www.gdcvault.com/play/1025731) · [Valve playtesting slides](https://media.gdcvault.com/gdc09/slides/GDC09_Ambinder_ValvesApproach.pdf)

**Suggested sequence for approval** — Diagnose the current baseline → tune Switchyard raids and salvage → test field setup → test one destructible-gun encounter → validate both existing legs → build the first branch on the atlas. The unresolved choices are how much setup time feels fair, whether demolition adds more tension than upkeep, and which branch rewards make players choose differently on a second run.
