# ICARUS Terminal

A companion app by Iain Collins: <https://github.com/iaincollins/icarus>.
E.D.N.A. links to it (Links > Companion apps) and ships its icon font. It
fetches nothing from it at run time.

## The icons

`tool/update_icarus_icons.dart` copies the icon font ICARUS builds
(`resources/assets/icon-font/icarus-terminal.ttf`) to
`assets/fonts/IcarusTerminal.ttf`, its `LICENSE` to
`assets/licenses/ICARUS-ISC.txt`, and writes an `IconData` per icon to
`lib/theme/icarus_icons.dart` (`IcarusIcons`). The commit and its date go
into the generated file.

- **Licence:** ISC, Copyright (c) 2021 Iain Collins. Copying, changing and
  passing on are allowed if the copyright and permission notice go along:
  the licence text is bundled and shown on the licences page
  (`lib/help/third_party.dart`), and listed in `assets/CREDITS.txt`. The
  script stops if the licence is no longer ISC.
- **Frontier's imagery:** ICARUS's README says its icons are original,
  inspired by those of Elite Dangerous, or based on those of edassets.org
  (which traces the game's icons); it does not say which is which, so the
  whole set is treated as partly Frontier's. That part is used under
  Frontier's Elite Dangerous Media Usage Rules
  (<https://customersupport.frontier.co.uk/hc/en-us/articles/4404292442642-How-can-I-use-Elite-Dangerous-media>),
  as ICARUS itself does:
  - non-commercial use only: E.D.N.A. is free; its MIT licence does not
    cover the icons (said in `assets/CREDITS.txt` and the README);
  - Frontier's long attribution is shown at the head of the licences page
    and in the README;
  - nothing may suggest that Frontier made or endorses E.D.N.A.
  The rules list fan sites, videos and art; apps are not named. Should
  Frontier object, or E.D.N.A. ever be sold, remove the icons. Asking
  community@frontier.co.uk settles it for good.
- **Updates:** run the script on a new checkout of ICARUS when its icons
  change; check its README and LICENSE first.
