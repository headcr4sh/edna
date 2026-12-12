# External services

Every service E.D.N.A. talks to has a file of its own: the rules E.D.N.A.
must keep there, where they are written down, where E.D.N.A. keeps them, and
the gaps known.

| Service | File |
|---|---|
| Frontier: login, Companion API, server status, Galnet | [frontier.md](frontier.md) |
| EDDN | [eddn.md](eddn.md) |
| EDSM | [edsm.md](edsm.md) |
| Inara | [inara-cz.md](inara-cz.md) |
| Spansh | [spansh.md](spansh.md) |
| I.N.T.R.A. | [intra.md](intra.md) |
| Raven Colonial (read only) | [ravencolonial.md](ravencolonial.md) |
| The Fuel Rats | [fuel-rats.md](fuel-rats.md) |
| The Hull Seals | [hull-seals.md](hull-seals.md) |
| gankers.org (link only) | [gankers-org.md](gankers-org.md) |
| EDSY (link only) | [edsy.md](edsy.md) |
| Coriolis (link; coriolis-data generated into the app) | [coriolis.md](coriolis.md) |
| EDEngineer (data generated into the app) | [edengineer.md](edengineer.md) |
| Canonn (codex reference generated into the app) | [canonn.md](canonn.md) |
| Deep Space Network (habitat observations) | [deep-space-network.md](deep-space-network.md) |
| ICARUS Terminal (icons bundled with the app) | [icarus.md](icarus.md) |
| Elite Dangerous Wiki on Fandom (link only) | [fandom-wiki.md](fandom-wiki.md) |

Only the instance in server mode talks to them (`ExternalAccess`); clients ask
their server. The links shown in the app are in `lib/help/links.dart`.
