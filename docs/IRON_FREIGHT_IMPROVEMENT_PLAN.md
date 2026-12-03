# Iron Freight improvement plan

Implementation plan · updated 3 December 2026

Strengthen the existing Strategy entry for OpenGame. Keep the 2D rail chart, the moving front, and the choice between traction and weapons power. Spend the visual budget on making the player train, gun behavior, hostile intent, and impact outcomes easier to read.

## Where we are

- **Published Build 6.** The OpenGame entry is live in Strategy. The hosted browser check reached the title, campaign atlas, and Switchyard deployment. One capture showed a blank game frame during launch, and a longer retry reached the title. Clean cold-start timings still need to be measured. The published Switchyard started with 95 salvage in the checked session.
- **Local Build 8.** The checkout starts the campaign with 120 salvage and contains earlier uncommitted changes, including the Long Grade pad adjustment and an experimental terminal warning. The world campaign has 18 legs per journey, 21 authored charts, and three branch choices. The latest recorded local suite passed 106 tests, including the two end-to-end route simulations. Patch reported no console errors in a short desktop check. A scripted local Saltland run at 3× lost the train at 1:46 with 89% terminal integrity. That run exercised the opening, construction, power switch, floodgate, and defeat flow.
- **Player observations.** Strong defenses can destroy the late hostile trains by midfield. Gun trains seem to fire infrequently, and some red chasers appear to stall after their first shot. Players report long gaps between repairs. The train silhouette, gun models, tracers, and impacts need stronger emphasis.
- **Open questions.** The investigation did not establish a human win rate, the share of late trains that reach midfield, how often a gun train fires twice, or whether the live and local builds exhibit the same balance. Compare builds independently and record the starting hull, salvage, routes, loadouts, and speed used in each run.

## 1. Repair spacing

**Move the Aster Approach repair after leg 8 to Signal Divide after leg 4.** Ravine Exchange and Mason Depot were the original stops. The world expansion added more stops around and beyond them. On all current routes, the move breaks up the five-leg gap before Mason Depot and removes the middle of the three consecutive stops.

| After leg | Current | Proposed |
| --- | --- | --- |
| 2 | Ravine Exchange | Ravine Exchange |
| 4 | — | Signal Divide |
| 7 | Mason Depot | Mason Depot |
| 8 | Aster Approach | — |
| 9 | Winter Port | Winter Port |
| 12 | Meridian Quay | Meridian Quay |
| 14 | Delta Exchange | Delta Exchange |
| 17 | Aster Outer Junction | Aster Outer Junction |

Seven stops remain. The longest gap drops from five legs to three. Keep the current terms of **35 salvage for up to 25 hull**, once per station. Show the next service station and legs remaining on the campaign atlas when a player can act on that information.

**Save compatibility.** The decoder currently validates saved repair markers against the active station list. Treat Aster Approach as a valid legacy marker for a journey that already used it. Keep its paid cost and resulting hull. Test saves before Signal Divide, between Signal Divide and Aster Approach, at a previously serviced Aster Approach, and beyond Winter Port. Verify that each can resume, that a current stop can only charge once, and that the migration grants no retroactive repair. Check all eight routes for three legs or fewer between services.

**Balance check.** Compare identical runs with low hull and limited salvage on entering Signal Divide. Take the repair on one run and keep the money for guns on the other. Track hull and salvage at Mason Depot and Winter Port. The earlier repair should offer a genuine recovery choice. The Long Grade baseline ended in a terminal breach, so test terminal defense independently of repairs.

## 2. Enemy trains and pursuit

### Make the late wave reach meaningful fights

Current campaign scheduling can queue **50 consists in a closing raid**. A late Armored Breaker can reach **390 hull** in the Aster regression. Trains enter from the depot, and later groups can wait on both time and player progress. The first hypothesis is that the current mix and spacing feed an established battery in manageable pieces.

1. Record scheduled and released trains by rail role and group. Count arrivals at midfield and at the terminal, deaths before midfield, train and pad damage, and breaches. Count aim starts, interrupted aim, shots, and second shots from surviving gun trains. Record interruption causes separately for blocked line, lost range, disabled drive, tether, and death.
2. On the same route and starting budget, compare a strong depot battery, a distributed defense, and a terminal-heavy defense. Run the main and bypass at Switchyard and a closing raid at Aster. Use 1× for decisions and quicker scripted runs for repetition.
3. Keep total count, payouts, and hull constant in the first trial. Adjust the closing formation so its heavy lead and threatening follow-up create a short period of overlapping pressure. Place a Pursuit Gun Train where a preceding ram can naturally clear its line of fire. Keep the entry warning clear and track the actual gap between trains as they reach gun range.
4. If a well-played depot defense still erases every group and leaves the terminal idle, test one later group with different timing or a separate **authored, signaled feeder** where the chart supports it. Compare one change at a time. Consider role-specific hull increases only if a key unit still dies too quickly after these trials.

A good depot position should matter. The closing wave should also make the player look forward, decide whether to keep the rear battery, and cover the terminal. A later group must have a visible origin and enough lead time for a useful response.

### Gun cadence and attack recovery

| Enemy | Current behavior | First trial |
| --- | --- | --- |
| Pursuit Gun Train | 1.55s aim and 6.4s reload. Needs a clear line to the rear coach. A blocked shot can reset its aim. | Keep the 1.55s warning and 9 damage. Try a 4.5s reload and a visible rearming cue. Verify that it can complete a second aim when it survives and has range. |
| Battery Train | 1.9s aim and 4.6s reload. Needs a clear line to an exposed pad. | Keep cadence and damage initially. Test formation and firing opportunity first. Check that it can threaten a forward pad without deleting an entire battery before the player can respond. |
| Off-rail Interceptor | Holds a preferred distance while reloading and can look stationary after firing. | Use a short peel-away curve and a readable second approach. Commit the side at release, respect the chart bounds, and preserve the aim warning. Keep the existing damage and cooldown in the first movement trial. |
| Track-following raiders and rail consists | Constrained to the rail or an authored feeder. | Keep the rail alignment. Show reload on the gun car and resume closing when there is room. Retain the berth, shared-track, and cutoff rules. |

Track one surviving gun train across first aim, shot, reload, and second aim. Confirm that a well-timed Lance drive hit or Tether interruption still buys time. Hold and clear the depot on both branches. Watch for an off-screen breach with too little warning, aim resetting repeatedly behind friendly trains, and idle time that makes the last wave feel finished early. Label any remaining uncertain chase behavior with the exact unit type and chart.

## 3. Visual and combat effects for every gun

Keep the schematic aesthetic. At overview, the train silhouette, active combat, and warnings should draw the eye first. The rail network and terrain should remain readable in the gaps. Use layered strokes and short effects before reaching for full-scene blur.

### Train, targets, and chart

- Give the locomotive and each coach a thicker outer contour, a dark body fill over the rails, and a narrow halo. Keep couplers and interior seams finer. Tune the minimum screen-space stroke at overview and cap it at close zoom. Preserve the Drive and Weapons color difference and the readable enemy-red silhouette.
- Give armed hostile trains a clear gun-car profile and distinct aim, fire, and rearm states. Retain direction and source during a hit. Check the player train crossing a junction, a rail gun lined up behind it, and both consists inside the same gun range overlay.
- Use a bright core for active friendly shots. Give fast rounds short tails, and reserve longer halos for heavy events. Put the emphasis at contact and briefly show which hull or drive was hit. Preserve hitboxes, projectile paths, target selection, and all current damage during the visual pass.
- Check overview and close zoom at 1024×640 and 1920×1080, then resize in a busy wave. Check reduced motion and the 3× control. Keep warning cues legible at either speed. Keep rapid effects bounded and cull effects outside the view.

### Gun-by-gun treatment

| Gun | Model and firing motion | Shot and impact |
| --- | --- | --- |
| **Repeater** | Compact single barrel with a slim receiver. Give each shot a small, fast recoil and return. | Short, bright tracer and tight sparks. Keep Drive stagger distinguishable from a normal hull hit. |
| **Rail Lance** | Long paired rails around a rigid core. Walk a charge light down the barrel, then give the whole mount a heavy recoil. | Crisp launch streak and a brief, strong impact. Hull focus leaves fragments. Drive focus leaves a localized breakdown cue so the player can tell which order landed. |
| **Mortar** | Broad tilted tube, visible baseplate, short downward recoil, and a settle into the mount. | Make the shell and its landing distinct from direct fire. Use a bright low impact core, dust that spreads along the ground, and visible Mk III embers within the actual burn area. Preserve the minimum range and readable landing point. |
| **Arc Projector** | Split emitter with a compact coil silhouette. Show a short charge between the tips before release. | Render one clear first strike and thinner chain links. Suppression at the affected jammer or shield emitter should outlast the bolt briefly. |
| **Flechette Rack** | Three visible channels, with a tight mechanical kick. Keep the channels readable at close zoom and the whole rack recognizable in overview. | Three fine dart trails with separate contact ticks and a readable cone. Keep the Drive grouping distinguishable from Phalanx fire. |
| **Tether Winch** | Large spool and forked launcher. Show launch, taut hold, and release as distinct poses. | Make the head visible in flight and the cable solid while holding. Emphasize the latch point and show Mk II and III cable slots without obscuring the target. |
| **Rocket Battery** | Boxy rack with visible tubes. Show the firing slot and a brief backwash at launch. | Layer a bright nose, a short exhaust trail, and a tight impact. At Mk III, leave a compact incendiary patch. Preserve the visible flight path and first-hull collision. |
| **Phalanx** | Round six-barrel rotary drum with a ring collar on a broad traverse base. Show spin-up, sustained fire, and recalibration. The Flechette Rack keeps three flat parallel channels. | Draw discrete bright pulses on a straight path from the turning mount. Group sound and small impact sparks over a burst to keep other cues audible and visible. The pause must read as recalibration. |

For each gun, capture the idle outline, prefire cue, first shot, hit, and recovery. Then capture a crowded mixed battery where the gun is identifiable at overview without inspecting its name. Compare the same combat sequence before and after. Give the train and attack warnings priority when effects overlap. Assess sound and motion in a hands-on session as well as from frames.

### Projectile refits for all eight guns

Every shot takes its appearance from the mark installed **at launch**. Preserve each weapon's color family and build the refit cue from both color and size. Visual dimensions are separate from collision and blast geometry.

| Mark | Drawn width or body scale | Color treatment |
| --- | --- | --- |
| I | 1.00× | Readable weapon-colored core. |
| II | 1.20× | Brighter core with a fuller weapon-colored edge. |
| III | 1.45× | Pale hot center inside a pronounced weapon-colored mantle. |
| IV | 1.70× | Near-white center and a broad, clearly colored mantle. Keep the identifying hue on the outside. |

Apply the scale to the Repeater and Phalanx tracers, Lance beam, Mortar shell, Arc strike and chain links, Flechette darts, in-flight Tether head, and Rocket body. Keep the three Flechette darts distinct and the Phalanx pulses individually readable. The mortar landing outline and persistent fire footprint follow actual combat geometry. At 3×, compare side-by-side captures of all four marks at overview and close zoom. Size should communicate the refit even in reduced motion or when hues are hard to distinguish.

## 4. Mk III incendiary artillery

- **Mortar.** Test a broad ground patch around the center of the blast that persists for roughly three active seconds. It should reward landing a shell ahead of a group at a merge or bend.
- **Rocket Battery.** Test a smaller, hotter patch for roughly two active seconds. Keep the rocket’s direct hit as its largest contribution. Its patch should pay off against a tightly packed group.
- **Shared rules.** Apply burn to eligible enemies crossing the rendered footprint. Evaluate a rail consist once even when multiple cars overlap. Start with a per-target non-stacking rule and cap active patches so sustained artillery stays readable. Keep the starting damage low and preserve the Armored Breaker’s resistance to mortar damage. Use simulation time for burn ticks and lifetime, so pause and game speed work consistently. Confirm cleanup at the end of an operation and on restart.
- **Balance check.** Run Mortar and Rocket at Mk II and Mk III against one light group, a moving rail column, and an Armored Breaker. Measure direct and burn damage separately. Verify that a target can leave the patch, overlapping projectiles cannot multiply the burn unexpectedly, and the fire does not create a dominant strategy on its own. Compare both guns against a mixed battery that uses Lance or Tether for heavy targets.

## 5. Phalanx

**48 salvage and 130 base range.** Phalanx is a close-defense mount that works in Drive. It traverses with a moving contact and aims ahead based on the contact's motion on the chart. Each round travels straight after release. The mount can pick up a new contact during a burst. It waits for alignment before firing again, and previously fired rounds continue on their own path.

Use a **two-second burst and one-second recalibration**. Start with 2.3 damage per light hit and 0.55 against heavy armor, with no Drive stagger. Fire straight pulses every .08 active seconds when aligned. Keep the **Repeater** the cheaper gun with an uninterrupted cycle and a Drive stagger option. Keep the **Flechette Rack** the close-range spread gun. Compare them against a contact crossing the pad, a pursuit column, and an armored Breaker. Measure time on target, missed rounds while changing target, and damage over the whole cycle.

Add it through the existing emplacement, setup, refit, recovery, targeting, power, input, and inspection systems. Reserve **8** as the desktop shortcut if it is free in the actual control map. Check the eighth slot at narrow desktop widths and on the existing touch layout. Keep burst state and visual or audio budgets bounded during large encounters. Decide Mk II and III upgrades once there is evidence that the base gun has a distinct role.

## 6. Mk IV refits

Raise the maximum from Mk III to **Mk IV** for all eight guns. Preserve Mk I–III balance and costs. Mk IV uses a smaller step because it competes with buying another emplacement. These are trial values for playtesting.

- **Cost:** 150% of the gun's original build cost, rounded up. The cost uses the existing salvage and recovery rules.
- **Damage and range:** 8% more direct damage than that gun's Mk III value. Range rises from 116% to 120% of its base value. Preserve current power gates, rate limits, minimum ranges, and targeting rules.
- **Role-specific changes:** keep each existing upgrade curve through Mk III. Apply the following limits or increments at Mk IV.

| Gun | Cost of Mk IV | Mk IV behavior in addition to damage and range |
| --- | ---: | --- |
| Repeater | 45 | Cycle multiplier goes from 0.86× to 0.83× baseline. |
| Rail Lance | 90 | Existing target lock, fire interval, and drive-disable behavior. |
| Mortar | 68 | Blast radius grows from 64 to 67 chart units. The Mk III burn footprint, tick damage, and duration carry forward. |
| Arc Projector | 60 | Chain reach gains 4 units. Jammer suppression gains 0.3s and shield suppression gains 0.2s. |
| Flechette Rack | 53 | Three darts. Base spread tightens from 0.081 to 0.075 radians, before the existing Drive adjustment. |
| Tether Winch | 75 | Holds three contacts. Hold duration gains a small 0.1s. The firing cycle stays at its Mk III value. |
| Rocket Battery | 120 | Blast radius grows from 40 to 41.5 chart units. The Mk III incendiary patch carries forward. |
| Phalanx | 72 | Two-second burst and one-second recalibration stay in place. |

Give Mk IV a distinct body cue in the overhead model and inspection projection in addition to the shot treatment. Inspect normal purchase, unaffordable purchase, recovery, max-rank display, and all eight gun entries on desktop and touch. Compare one Mk IV emplacement with an equal-budget mix of lower-marks at a fork and at Aster. Confirm that Mk IV Mortar and Rocket still ignite and that an in-flight Mk III shot retains its own appearance if its gun is upgraded before it lands.

## 7. Delivery and acceptance

| Order | Work | Playable evidence |
| --- | --- | --- |
| 1 | Establish repeatable rail-wave measurements and compare the published and local builds. | Recorded loadouts and outcome summaries for Switchyard and Aster, including how many gun trains fire twice. |
| 2 | Move the repair stop. Trial gun-train cadence, interception recovery, and closing-wave formation in small steps. | Save migration checks, a battered train reaching the moved repair, and a late wave that still produces useful decisions at midfield and the terminal. |
| 3 | Update train and weapon readability for all existing guns. | Before-and-after captures of every gun plus the same crowded fight at overview and close zoom. |
| 4 | Validate incendiary artillery and Phalanx, then trial Mk IV and rank visuals across all eight guns. | Separate damage breakdowns, four-mark visual comparisons, and equal-budget placement trials. At least two materially different defensive plans can beat the test encounters. |
| 5 | Check the release candidate end to end. | Clean analyzer and tests, Patch browser check, desktop screenshots, and real-input sessions covering launch, training, a campaign leg, a repair, the two rail routes, and the finale. |

In the browser handoff, measure **Play now → usable title → deployment** on a cold visit and again on a warm visit. A short Patch smoke run cannot establish hosted time-to-play or busy-wave performance. OpenGame's performance targets include a playable frame under 10 seconds and a median of at least 45 fps at 1080p. Check busy effects on a representative desktop as well as the development machine. Keep the existing launch and build identities explicit when sharing results. A live update should use the exact build played and receive separate approval before deployment.

### References

- [World campaign and checkpoint notes](WORLD_CAMPAIGN.md)
- [Rail pursuit and route construction](rail-pursuit.md)
- [Existing game plan](../GAME_PLAN.md)
- [Current player guide](../HOW_TO_PLAY.md)
- [OpenGame judging and review rules](https://opengame.io/rules)
