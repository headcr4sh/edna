# EDDI (landing pad layout, suit and weapon modifications)

[EDDI](https://github.com/EDCD/EDDI), the voice companion of the EDCD
organization EDDI development team, tells commanders where their landing
pad is once a station granted docking. E.D.N.A. uses its table for the same
purpose: `lib/station/landing_pad.dart` holds the 45 pads of its
"Landing pad report" script (`SpeechResponder/eddi.json`, read at commit
`1b927c6` of 2026-12-17), each as the hour of a clock face and near, mid or
far.

The clock is as EDDI states it: as seen flying in through the entrance
with the green lights on the right. Like EDDI's "Docking granted" script,
E.D.N.A. gives the position only at stations of the types `Coriolis`,
`Orbis`, `Bernal`, `Ocellus`, `Dodec` and `AsteroidBase`, by the
`StationType` of the journal's `DockingGranted`. Elsewhere only the pad
number is shown.

## Where it is shown

- The feed entry "Docking granted" adds the position to the pad.
- With the X52 connected, its display shows the pad while docking
  (`x52DockingLines`, `lib/input/x52_display.dart`), from `DockingGranted`
  until `Docked`, or until the docking ends otherwise (cancelled, denied,
  timed out, supercruise, a jump; see `DockingTracker`): `Pad #12` with
  `[R←→G]`, the side of the lights the clock is told for, and the
  position below it.
- The cockpit overlay draws the docking cylinder with twelve sectors and
  three rows of square fields. It uses the relative pad sizes in the supplied
  diagram and pulses the assigned pad in orange. Large and small pads sharing
  a field retain their size ratio within the available space. In the diagram,
  pads 7 and 22 are in the middle ring. EDDI's spoken guidance places both in
  the far band.

## Modifications of suits and weapons

The journal names them by symbols such as `suit_improvedradar`. Their names in
`lib/commander/equipment_view.dart`, and the German ones, are those of EDDI's
`DataDefinitions/SuitMod.cs`, `HandWeaponMod.cs` and `Properties/*.resx`, read
on 2026-12-31. They are shown in the pilot dossier and on the page for being on
foot. A symbol missing there is shown as it is.

## Licence and credit

EDDI is under the Apache License 2.0. Its notice and the licence text are
bundled as `assets/licenses/EDDI-Apache-2.0.txt`; EDDI is credited in
`assets/CREDITS.txt` and under Help > Third-party
(`lib/help/third_party.dart`). E.D.N.A. adapted the table into Dart; it
uses no other code of EDDI and talks to no EDDI service.

## Changing anything here

Should EDDI change its table, compare it with `starportLandingPadPositions`
and update the commit named above and in `assets/CREDITS.txt`.
