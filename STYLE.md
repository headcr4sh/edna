# E.D.N.A. Field Guides

## Voice and pacing

Open with a practical goal. Close by inviting the viewer to apply it to their own system. Address the viewer as “you”. Skip greetings, ranks and “Commander”. Use warm conversational English and pronounce E.D.N.A. as “Edna”. Spell it E.D.N.A. in captions. Use the English names shown in the app, including British spellings such as Colonisation.

Give a reason for a manual step when it matters. For instance, build slot counts are absent from the journal, so the player needs to check the estimates against the game. Say the result when it appears and leave time to read it. End each demonstration on a visible outcome.

Keep each thought in a short take. Allow about half a second between takes and a second at chapter boundaries. Leave longer gaps only for actions that need time to follow. Use the shared Kokoro af_heart profile in [style.toml](shared/style.toml), with quiet click sounds and no music. Use the same profile when making pickups. Listen across the join with the preceding and following lines.

## Picture and sound

| Element | Series standard |
| --- | --- |
| Master | 1920 × 1080 at 60 fps, H.264, BT.709, YUV 4:2:0, fast-start MP4 |
| Audio | English AAC mono, 48 kHz, 160 kb/s, target −16 LUFS and −1.8 dBTP |
| Typography | Lato Heavy for the two-line title, Aldrich for the series name and control labels |
| Opening | Episode number, white and amber title, cyan setting label, E.D.N.A. logo and orbital motion |
| Interface | English desktop app in dark mode, 1920 × 1080 at 100%, captured at 2560 × 1440 and 30 fps |
| Motion | One continuous view, eased reframing, pointer arriving slightly before each click |
| Focus | Thin cyan corners and subtle dimming outside the selected area. Amber click rings for left clicks, cyan for right clicks |
| Accessibility | Optional English captions and a separate SRT. Keep cues to two lines and split long sentences at a natural pause |

Use the shared compositor for title animation, wipe, cursor and focus cues. Pick a two-line title that fits beside the logo. Preview at playback size. Keep field values, button labels and results readable. Keep animated indicators running during camera moves and holds. Record a full cycle for repeating effects. Check that controls are visibly enabled before a click. Use real UI captures from an isolated scenario, with a visible demo label in the opening. Avoid player data, service credentials and external uploads.

## Before delivery

Watch the edited chapters at normal speed. Verify the spoken result against the final UI, especially totals and percentages. Check time boundaries, watch pointer placement on both sides of cuts and test chapters with subtitles enabled. For picture-only edits verify the original audio packets. A fresh capture can vary with GPU, Flutter and animated content. Preserve approved frames and WAV takes for repeatable edits.
