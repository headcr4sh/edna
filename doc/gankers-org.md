# gankers.org

A kill board of player versus player fights, run by the Galactic Gank
Initiative: <https://gankers.org/elite>.

- **No API to read.** Kills are submitted by its members (Discord, EDMC
  plugin); there is no documented way to read them.
- **robots.txt** disallows every program but the big search engines
  (`User-agent: *` / `Disallow: /`). E.D.N.A. does not fetch or scrape its
  pages.
- **Session challenge:** every page redirects to `/session`, a proof-of-work
  check in the browser's JavaScript, whatever the User-Agent (checked with
  `E.D.N.A./<version>`). E.D.N.A. does not solve it.
- **What E.D.N.A. does:** the comms and the details of a commander link to
  their page, `https://gankers.org/elite/cmdrs/<name>`, for the player to open
  in the browser (`gankersOrgUrl` in `lib/hostile/gankers_org.dart`: fixed
  scheme and host, the name one encoded path segment).

Whether a commander is hostile is decided from the player's own journal alone,
see `HostileRules` in `lib/hostile/hostile_model.dart`. That list is kept in
`commanders.db` on the server and sent to its own clients, never uploaded.

Reading the kill board would need the operators' permission, or an API from
them.
