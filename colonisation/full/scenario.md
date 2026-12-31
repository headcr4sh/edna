# Arcadia · Recording plan

[English shooting script](screenplay.md) · [Series settings](../../shared/style.toml)

The full episode uses the English E.D.N.A. interface at revision `0549909`. Arcadia is a demonstration system. The recorder uses a disposable database, scripted journal events, ship and carrier inventories and offline market responses.

## Set and cast

Use the pilot's isolated, English-language Arcadia session. Keep “Arcadia · Demo system” on the opening and identify time jumps in the picture. The names, build permissions, markets and cargo quantities are teaching examples. Never present these as a live system, a real trade recommendation or a universal construction recipe. Show E.D.N.A. throughout. A short action caption identifies steps taken in Elite off screen.

The demo journal supplies the system information for Arcadia. Use a population of 1,280, a cooperative government, low security, Agriculture as the primary economy and Industrial as the secondary economy. The live colony calculations appear below that information.

One demo commander, one system address (3932277478098 in the isolated fixture), one supply ship with at least 100 free cargo capacity before loading and one tracked carrier. Only this system has active sites. Keep the map pointed at Arcadia while travelling. Start in Cruising with simulation off, Trade links on Focus and Shopping list on Current. Retain the pilot camera and name seed for the first two plans.

| Place | Layer | Name in first draft | Editor choices | Role in the plan |
| --- | --- | --- | --- | --- |
| Arcadia 1 | Orbit | Darwin Prospect | Outpost → Commercial → Plutus | Primary port once built. Receives all the links we inspect. |
| Arcadia 1 | Surface | Okazaki Farm | Settlement → Agriculture • Small → Consus | The project we actually supply. Strong Agriculture link. |
| Arcadia 2 | Orbit | Faraday Gardens | Installation → Space Farm → Demeter | Weak Agriculture link to the same port. The finished version is named Greenbank Gardens. |
| Arcadia 1 | Surface | Curie Mine | Settlement → Mining • Small → Ourea | Alternative to Okazaki Farm. Strong Extraction link. |

Use a landable high metal content world for Arcadia 1. Its radius is 3,400 km, with no atmosphere, volcanism, biological signals, terraforming flag or tidal lock. That avoids modifiers to the farm's Agriculture link. The estimated slot totals are 1 orbital and 2 surface. The exercise assumes the player checked Elite and saw **one of each**. Store those totals once. Use one orbital slot at Arcadia 2. Leave its surface alone.

## Rehearsal checkpoints

Record the desktop at 1920 × 1080 and 100% scaling. Keep the star fully inside the map while zooming at (1150, 575) by −285 scroll units. Edit coordinates use a 1280 × 720 reference grid.

Start each chapter from the preceding row's exit state. For a pickup, restore that checkpoint or replay its preceding actions silently. Restore the selected panel, zoom, hover and simulation setting separately from the journal. Chapters 03 and 04 share an open editor. The first shot of 01 borrows its finished link from the end of 08.

| Cut | Exit state to preserve | Check on screen |
| --- | --- | --- |
| 01 · 00:25 | Manually claimed in E.D.N.A. No journal claim in the opening fixture. | Green orbital slots appear. Arcadia 1 still reads 0/2. |
| 02 · 01:01 | Save 1 orbit and 1 surface for body 1. | 0/1 on the body. The orbital plus remains. |
| 03 · 01:45 | Darwin saved. Okazaki editor open with correct name and parent. | Exactly one saved plan entry so far. The next click is Save. |
| 04 · 02:27 | Save Okazaki and leave simulation on. Close System information. | 1/1 surface. Two yellow construction points and zero green. System score 3 + 1 = 4. |
| 05 · 03:18 | Save Faraday. Select Darwin and expand Agriculture. | Okazaki +40%, Faraday +5%. Projected score 3 + 1 + 2 = 6. Three yellow points. |
| 06 · 04:05 | Simulation off. Darwin built and marked primary. Okazaki has a real depot. Faraday remains planned. | One farm site with inherited Consus layout. The other farm has no material demand. |
| 07 · 04:52 | Last two materials bought. Keep Shopping list open on Arcadia. | Both To buy values zero, both Missing values unchanged. |
| 08 · 05:28 | Deliver twice and visit the finished settlement. Leave simulation off. | No open depot, no duplicate farm. Darwin and Okazaki contribute 4. Faraday remains planned. |
| 09 · 06:22 | Save Harvest **before** the edit. Enable simulation. Mark Okazaki for demolition, plan Curie in its slot. | Harvest is dirty. Projected score remains 6. Only the weak Agriculture link survives. |
| 10 · 07:31 | Save Mining separately. Reset, introduce Greenbank, preview and load Mining, then load Harvest. Turn simulation off and use Fit system for a wide closing view. | Three finished facilities. No proposals or demolition marks. Two Agriculture links into Darwin. |

## From a plan to a depot

1. **Time cut at 06.** The player built Darwin in Elite between scenes. Use the first recorded encounter with the finished outpost, without a recorded construction ship. Register a docked outpost named Darwin Prospect in Arcadia. Confirm the parent, Commercial subtype and Primary port flag in Edit. Set any missing values before the next cut. A colonisation ship has its own identity, so avoid implying its name must match the eventual primary port.
2. **Before opening the depot.** In Elite the player has placed the named surface project Okazaki Farm. Record a fresh `Docked` for `Planetary Construction Site: Okazaki Farm`, type `PlanetaryConstructionDepot`, in the same system. Stop before the depot snapshot. The dock links the market to the name and system. The first materials list still awaits the depot.
3. **Open the depot.** Supply `ColonisationConstructionDepot` with that market ID and `ResourcesRequired`. Keep the initial construction type, subtype and layout unspecified in the journal. E.D.N.A. matches a unique project for this commander and system by name after removing the construction prefix, ignoring case. Surface and orbital projects must agree. Known observations take precedence. Check that the missing plan details are filled and the proposal is gone.
4. **Deliveries.** Record each `ColonisationContribution` after the preceding snapshot, refresh ship cargo and follow with a newer absolute depot snapshot. Use strictly increasing timestamps and wait for both panels to settle. Count the delivery once. Record completion on the last delivery and hold before the next encounter.
5. **Leave and visit.** Encounter the finished Okazaki Farm under a different market ID, with the same name and system, after completion. Use a valid `ApproachSettlement` followed by a visit. Confirm the completed depot has been retired and the finished settlement retained its details.

## Cargo ledger

Use a small offline test vector. In 06 the depot can show 200 steel and 60 aluminium outstanding. Advance the example by 80 steel and 30 aluminium during the explicit break before 07. Start the close-up with only the following amounts outstanding. For each commodity, Missing equals required minus provided. To buy equals Missing minus ship and carrier stock, with a floor of zero.

| End of action | Steel missing | Carrier | Ship | To buy | Aluminium missing | Carrier | Ship | To buy |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 07 · Before search | 120 | 50 | 20 | 50 | 30 | 0 | 0 | 30 |
| 07 · Buy 50 and 30 | 120 | 50 | 70 | 0 | 30 | 0 | 30 | 0 |
| 08 · Deliver 70 and 30 | 50 | 50 | 0 | 0 | 0 | 0 | 0 | 0 |
| 08 · Transfer 50 from carrier | 50 | 0 | 50 | 0 | 0 | 0 | 0 | 0 |
| 08 · Deliver 50 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

Use recorded or fixture market responses with one eligible orbital port covering both purchases and one alternative covering only steel. Keep both within carrier range, with compatible pads and prices below Average. Fix report times against the demo clock. Run the existing stop selector. Only the first port should appear under Suggested stops. Both should appear under All results. Never query a live market for the fictional demo.

Film the shopping panel after closing the results dialog. A fully supplied row disappears there. The open search results can retain rows with zero To buy. Pause and planned demolition both exclude an active site from demand. Keep this site enabled throughout.

## Replaying a saved plan

Harvest captures Darwin, Okazaki and the proposed Faraday. Mining captures Darwin, Curie and Faraday. Save both in Arcadia. Reset clears the working proposals and demolition marks. Keep the claim, the corrected slot totals, real facilities and saved plans.

After reset, record Greenbank Gardens as a finished installation around Arcadia 2. Fill in Space Farm and its parent manually if necessary. There is no active Faraday proposal at this point. The different name tests the **saved plan** comparison, separately from the named depot in 06.

| Load preview | Matched stations | Matched construction sites | Planned facilities | Planned demolitions | Conflicts |
| --- | ---: | ---: | ---: | ---: | ---: |
| Mining | 2 | 0 | 1 · Curie Mine | 1 · Okazaki Farm | 0 |
| Harvest | 3 | 0 | 0 | 0 | 0 |

Check each preview before applying it. A known facility on the right body with the same type and subtype fills one place, regardless of name or layout. An unmatched known addition can become a demolition. A missing facility can return as a proposal if there is space. The primary port is protected. If a rehearsal shows a conflict, check the parent, subtype, primary flag and slot counts.

## Capture checks

Replay the same sequence of events even when recording a single chapter. Use the following checkpoints to verify a new recording.

- After the first delivery, Aluminium drops out of the shopping list. The remaining 50 Steel move from Carrier to Ship before the final delivery.
- Greenbank Gardens fills the planned Space Farm slot despite its different name.
- The Mining preview matches two facilities, adds one and marks one for demolition. Harvest matches all three finished facilities.
