# From Claim to Colony

## Full episode

[Read the English shooting script](full/screenplay.md) · [Follow the Arcadia scenario](full/scenario.md)

The 07:31 episode follows the same colony through ten chapters, from the first claim to two saved designs. The storyboard below describes the original 70-second pilot.

## Pilot

[Timed shooting script](script.toml)

The pilot follows a single decision in the fictional Arcadia system. Can a small farm support a commercial outpost? The guide ends with the simulated result. The demo uses an isolated copy of E.D.N.A.'s screenshot journal and in-memory planning responses. The claim updates the demo in E.D.N.A. only.

## Storyboard

| Start | Chapter ID | Picture and teaching point |
| --- | --- | --- |
| 00:00.0 | intro | Open on “Where would you build your first port?” Introduce the trade link experiment and reveal the System Map. |
| 00:07.2 | claim | Select Colonisation from the activity menu. Use the flag to record ownership when the journal has no claim. |
| 00:18.5 | slots | Right-click the green orbital plus. Open Edit build slots. Highlight both totals while explaining the missing journal data. Count occupied slots too. Leave the orbital total at one and correct the surface total from five to one. Save. |
| 00:36.3 | outpost | Click the orbital plus. Pick Outpost, keep Commercial and the proposed name Darwin Prospect. Point out the contribution preview. |
| 00:45.3 | settlement | Click the 0/1 badge for Arcadia 1. Select the small agricultural settlement Okazaki Farm. |
| 00:52.0 | simulation | Save, turn on Simulate completion, hover over the farm and open its details. Show the +40% Agriculture strong link to Darwin Prospect. |
| 01:01.9 | score | Open System information and expand System score. Show the three points from the outpost and one from the farm. End at 01:10.5. |

## Editing the script

[script.toml](script.toml) contains the actual spoken text and edit decisions. Each chapter starts its own clock at zero. Lengthening one chapter shifts the following chapters automatically. See the [series guide](../STYLE.md) for voice and pacing.

| Entry | Meaning |
| --- | --- |
| chapter.line | Stable WAV ID, local start time and spoken text. An optional caption overrides the displayed text. A split specifies the offset within the take and the first words of the second cue. |
| shots | Local start, capture name and optional cursor travel time in seconds. A travel time adds a click. Zero allows an explicit move. Optional button and lead time follow. |
| camera | Local time, zoom, centre X and Y in logical UI pixels. |
| focus | Start, end, left, top, width and height in logical UI pixels. |
| moves | Start, end and either UI coordinates or a recorded click target. |
| badges | Start, end, left, top, width and short text in final output pixels. |
| cursor | Seconds before the pointer appears and seconds it stays hidden at the end of the guide. |
