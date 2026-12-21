# LandingPad

The cockpit overlay uses the numbering of the 16 personal fleet carrier pads
from [Bernd Gollesch's LandingPad plugin](https://github.com/bgol/LandingPad/blob/master/lpads/fleetcarrier.py#L35-L54).
The deck geometry is from CMDR Kayahr's edited diagram. E.D.N.A. bundles its
closed polygon paths in `assets/fleet-carrier-docking.svg`, with `dock-outline`
and `pad-01` through `pad-16` identifying their shapes. The plugin's code and
artwork are separate from E.D.N.A.'s overlay. No service is contacted.

`DockingRequested` identifies a personal carrier by its reported pad counts
(4 small, 4 medium, 8 large). `DockingGranted` gives the pad for the same
`MarketID`. A squadron carrier can share the journal's `FleetCarrier` station
type, so the pad counts identify the deck. Once docking ends, the overlay
clears the guide.
