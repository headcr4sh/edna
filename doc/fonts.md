# Fonts

E.D.N.A. wants to read like the game. This file records which typefaces
Elite Dangerous uses, which of them E.D.N.A. may ship, what it ships in
their place, and why. Checked in December 2026.

## What the game uses

The English (Latin-script) interface of the game uses three typefaces:

| Typeface | Where in the game |
|---|---|
| Euro Caps | Most of the cockpit panels: tabs, headings, buttons, readouts of the shields |
| Sintony | Smaller text: descriptions, Galnet articles, missions, module details |
| Telegrama (Render) | Numeric readouts: hull integrity, percentages, technical HUD elements |

Where the language needs Cyrillic, the game falls back to Hypatia Sans Pro.

## What may be shipped

| Typeface | Licence | Shipped? |
|---|---|---|
| Euro Caps | None found. Credited to Tom Oetken ("Ash Pikachu Font", 2010), offered as "freeware" by download sites which disagree on whether commercial use is allowed. Its own metadata names it "Eurostile Gothic Capitals" and dates it 1994: most likely a renamed copy of the commercial Eurostile. | No |
| Telegrama | YOFonts FREE, by Yamaoka Yasuhiro (yoworks.com): freeware, but its read-me says "DO NOT publish these files without permission". Shipping it inside an app is publishing it. | No (not without the designer's permission) |
| Hypatia Sans Pro | Commercial, Adobe. | No |
| Sintony | SIL Open Font License 1.1, Eduardo Rodríguez Tunni. | Yes |

## What E.D.N.A. ships

Every font E.D.N.A. bundles is under the SIL Open Font License 1.1, taken
unchanged from Google Fonts (<https://github.com/google/fonts>), its
licence next to it in `assets/fonts/`:

| Font | In place of | Used for | Files |
|---|---|---|---|
| Aldrich, Matthew Desmond (MADType) | Euro Caps | Headings, tabs, buttons, labels (`EdnaTheme.fontFamily`) | `Aldrich-Regular.ttf`, `Aldrich-OFL.txt` |
| Sintony, Eduardo Rodríguez Tunni | itself | Text (`EdnaTheme.bodyFontFamily`) | `Sintony-Regular.ttf`, `Sintony-Bold.ttf`, `Sintony-OFL.txt` |
| Share Tech Mono, Carrois Type Design | Telegrama | Numeric readouts (`EdnaTheme.numbers`) | `ShareTechMono-Regular.ttf`, `ShareTechMono-OFL.txt` |

They are credited in `assets/CREDITS.txt` and under Status & information >
Third parties (`lib/help/third_party.dart`), where their licences are shown.

### How they were chosen

Candidates were set in the lettering of the game's options menu and compared
with a screenshot of it:

- **Instead of Euro Caps**: Aldrich is square cornered and of normal width,
  as Euro Caps (Eurostile) is. Michroma and Orbitron, often suggested, are
  extended: as wide as Eurostile Extended, too wide for the game's tabs and
  buttons. Oxanium, used before, is lighter and more angular.
- **Instead of Telegrama**: Share Tech Mono is monospaced with squared
  figures, as Telegrama is. Chakra Petch is proportional.

Aldrich has one weight; E.D.N.A. draws it as it is, never made bold. It
lacks `≈` and `≥`, which come from Sintony (`EdnaTheme.fontFallback`). All
three cover the letters of German, French, Spanish and Italian. None covers
Cyrillic; E.D.N.A. has no Russian translation.

## Changing anything here

A font is only bundled if its licence allows it to be shipped inside an app,
and with its licence. Telegrama could replace Share Tech Mono if YOWorks
(mail@yoworks.com) allows it in writing; record that here.
