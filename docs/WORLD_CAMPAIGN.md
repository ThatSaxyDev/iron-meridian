# World campaign

The journey starts at Port Kestrel and ends at Aster Station after 18 operations. Three choices create eight continuous routes across 21 tactical charts. The globe uses unwrapped eastbound longitude from −128° to 232°. Aster Station and Port Kestrel are distinct stations at the same longitude. Atlas edges use mission IDs, so a chosen fork and its unplayed alternative have independent paths and highlights.

| Region | Operations in travel order |
| --- | --- |
| Kestrel Coast | Switchyard, Harrow Viaduct, Salt Causeway or Freight Belt |
| Inland Waterways | Floodworks, Relay Ridge or Black Tunnel, Dry Docks |
| Eastern Mainline | Long Grade or Cinder Pass, Blackout Terminal, Icebreak Narrows |
| Polar Coast | Polar Switchbacks, Whalebone Shelf, Meridian Icefield |
| Meridian Basin | Saffron Estuary, Monsoon Spiral, Red Mesa Escarpment |
| Western Return | Gale Strait, Homeward Junction, Aster Station |

## Authoring and balance

Each tactical chart authors its rail, both road approaches, gun pads, raid entries, distances, and supplies in departure-local coordinates. Shared station connectors preserve the exact engine handoff. Relief centers are authored per map. Terrain marks share a renderer, with each map supplying its own landforms and structures.

Salt Causeway concentrates defenses on four islands along long embankments. The longest stretch beyond all possible Mk I Repeater positions is about 37 active seconds in Drive. Freight Belt uses three compact, connected yards with overlapping positions. Its longest Repeater gap is about 11 seconds. The coverage calculation considers every possible pad and measures route centerline reach. Actual combat adds salvage, setup, enemy targets, and power mode.

The nine new operations set hull threat values by operation. Early operations retain their original campaign hull tiers. The existing Aster scaling applies at the new finale. Meridian Icefield and Saffron Estuary have supplies before their exposed approaches. Repair stops extend into the second half, with the existing costs and repair limits.

The map checks compare the normalized rail and road shapes, confirm opening-pad reach and route continuity, and enforce the Salt Causeway and Freight Belt coverage difference. Campaign checks validate all eight station sequences, simulate a complete run through both branch extremes, and exercise the first fork and the route across 180° on the atlas.

## Existing checkpoints

Save schema 3 retains cleared operation IDs, hull, salvage, and used repair stops. Version 1 checkpoints still resume at their original station. A version 2 checkpoint that had selected Aster before departure opens the eastbound world route from Aster Approach. A previously completed delivery is recorded and remains replayable. Its enlarged journey resumes at Aster Approach with the saved hull and salvage.
