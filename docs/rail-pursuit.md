# Rail pursuit and route construction

Iron Freight uses one chart for two fronts. Road contacts approach on the red lanes. On marked raids, hostile consists enter the rail network and put the cleared line back in play. All four rail stock types use the existing contact hull curve, weapon damage, powered guns, salvage, and targeting.

## What each rail enemy changes

| Enemy | Base hull | Speed | Train or gun threat | Terminal breach | Salvage |
| --- | ---: | ---: | --- | ---: | ---: |
| Ram Engine | 105 | 58 | 9 train hull on contact, 5 with drive disabled | 13 | 6 |
| Pursuit Gun Train | 145 | 45 | 9 train hull after a 1.55s aim, with a 6.4s reload before the next aim, or 4.5s on later barrage charts | 15 | 9 |
| Battery Train | 175 | 41 | 22 gun hull after a 1.9s aim, with a 4.6s reload before the next aim | 17 | 11 |
| Armored Breaker | 245 | 35 | 14 train hull on contact, 7 with drive disabled | 24 | 15 |

Speed is in chart units per active second. Enemy hull scales with the campaign leg and raid. The Armored Breaker takes the same damage modifiers as a Bastion. Intercept a rammer before contact, use a Rail Lance against heavy hull, or switch a Tether Winch onto a gun train during its aim. Mortars have a 72-unit minimum range. Their blast loses damage toward the rim. Fortified roof plating limits a centered Mk I mortar shell to 34 damage on Rams, 27 on Pursuit Gun Trains, 20 on Battery Trains, and 12 on Breakers before other modifiers. Rail Lances deliver 117 hull damage to a Breaker in Hull mode. A disabled drive prevents gunfire and reduces ram and terminal damage. A tether interrupts aiming for its hold and slows movement. Hitting a wagon damages the same consist.

Rail waves are scheduled separately from road arrivals. The depot marker shows the entry, time, and number of remaining consists. Every consist enters at rail distance zero and must travel the approach. Campaign raid two opens the first depot wave with 12 consists in two groups. The opening groups contain ten Ram Engines and two Pursuit Gun Trains, with 2.1 active seconds between departures. From raid three onward, each interval schedules three groups, with the closing raid reaching 50 consists with light, armed, and armored stock. Follow-up groups require both an elapsed delay and progress towards the next raid, so they can arrive after the roads clear. All groups share the same depot timer. Most campaign departures are at least 1.65 active seconds apart. The closing wave on later barrage charts can release every .9 seconds. The road schedule runs alongside them. Depot pads can be built or reinforced before the line comes under pressure. Switchyard and Harrow Viaduct have later waves that split at the junction. Some consists follow the player's branch while others take the unused branch. Cutoff trains target the terminal. If they merge behind the player, they keep their distance until the berth clears. If they merge ahead, they can breach while the player is still approaching.

Enemy consists move independently on the rail centerline. They can overlap as they pass slower or stopped trains and when they merge. Wrecks fade in place. Pursuit guns need a clear shot at the last coach. Battery cars fire sideways at exposed pads when they have a clear shot. Both gun trains keep 85% of their travel speed while aiming and resume full speed during reload. An amber bar beside a firing car shows its reload progress. Road Interceptors carry the road heading into a bank, build a 1.9-second lock while moving, then fire only during a close forward pass. They extend beyond the train before banking back from a different offset. Rear-column Interceptors and Skiffs enter off the cleared rail, sweep their entry area, and can strafe an exposed gun before attacking the last coach in moving passes. Both targets receive short machine-gun bursts. Airborne train hunters stagger their locks so multiple warnings do not overlap. An enemy ahead on the shared rail also holds up the player’s locomotive until there is clearance. Once the player’s last coach passes into the berth, the transfer starts and rail enemies can continue to the terminal breach point.

## How campaign routes are built

An authored `Mission` defines the main rail, an optional bypass, road approaches, pad positions, sector labels, and raid and supply markers. `RailPath` bakes corners into a smoothed centerline with cumulative distances. Every vehicle samples that line by distance. Cars use different offsets on the same path, so each articulates through the corner. Junctions use common centerlines at the switch approach and shared run-in.

Campaign charts stretch their longitudinal coordinates by 16%. Rail, roads, pad positions, facility positions, and static terrain art share that coordinate transform. Raid and supply distances are remapped to the same point along the stretched rail. That keeps a warning at its intended crossing or district while increasing travel distance at the existing train speeds. The fixed geometry of the vehicles, gun ranges, and the terminal berth stays in chart units. Saltland retains its original training footprint and gains rail encounters and a berth.

The track ends at the breach line. The rail continuation sits under the terminal roof. The renderer clips the locomotive and each coach as they cross the entrance. The run starts its docked phase once the whole train is inside. Main tracks and roads still meet at the authored station coordinate, which also anchors the next campaign chart.

## Procedural route spec for a future endless mode

Generate a route from connected authored or parameterized **sectors**. One sector should define these inputs before terrain decoration:

| Input | Constraint |
| --- | --- |
| Rail connectors | Entry and exit pose, including heading. Adjacent sectors agree on both. Use turn limits that keep a full consist within the track envelope. |
| Route graph | Main rail by default. Optional forks carry a commitment point and a shared merge with enough room to wait for a gap. A cutoff needs a distinct entry and a visible destination. |
| Distance markers | Raid warnings, supply stops and checkpoints bind to distances along the route. Keep their order and spacing when a sector is stretched or rotated. |
| Defense pads | Include earlier coverage for the rail approach and separate coverage for the next road wave. Check time in effective gun range at the fast rammer’s speed and the slower breaker’s speed. |
| Threat schedule | Budget rail and road load together. Mix fast, armored and firing stock to create targeting choices. Leave a recoverable interval between heavy combinations. |
| Bounds and terrain | Build train-clearance and defense checks from centerlines and anchors. Paint the terrain after the playable geometry is accepted. |

Generate candidates from a seed and a versioned sector catalog. Validate connector continuity, pads in bounds, rail coverage before a ram window, merge clearance, and a reachable supply stop. Run the existing campaign-style simulation against each new sector and discard layouts that need an exact gun purchase or produce a queue that cannot move. Save the seed and generator version so a playtest report can reproduce the layout.

### Assemble and run sectors

1. Choose the next sector from the seeded catalog and align its entry pose to the previous sector’s exit. Build the shared centerline first, then attach branch tracks, roads, pads and distance markers. Sample a full locomotive and coach chain across the join to check for a kink or overlap.
2. Check usable defense on both fronts before accepting the sector. A legal, affordable placement must get enough firing time before a fast rammer reaches the coach. A different placement or coverage pattern must have a viable chance against the armored lead. Cap concurrent attackers and queue length at the merge, and check that supply and warning markers can be reached with either route choice.
3. Prepare the next sector before the switch or first warning comes into view. Keep passed sectors active while they contain a living contact, queued arrival, or gun that can still affect play. Retire a sector after the rear coach and all of those dependencies clear it. Follow the same rule when a raid reopens old track.
4. Use periodic stations as service stops with a berth and a defended transfer window. Between stations the track keeps going. Record the seed, generator version and sector index along with the run state so a resumed run has the same geometry and encounter schedule.
