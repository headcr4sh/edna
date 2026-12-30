# Raven Colonial

The [construction material catalogue](../assets/construction-materials.json)
uses [Raven Colonial's commodity quantities](https://github.com/njthomson/RavenColonialWeb/blob/114d213ad11be575c209f6890a3146fbf03cf875/src/assets/haul-costs.json).
Credit njthomson and the Raven Colonial contributors. The editable data retains
the [GPL-3.0 licence](../assets/licenses/SrvSurvey-GPL-3.0.txt). EDNA reads the
bundled file offline and sends no colony data to Raven Colonial.

Each template groups facilities with identical commodity quantities. Keys use
the journal type and optional EDNA subtype separated by a colon. Primary ports
have a separate set of templates. When updating the data, keep the source
revision and change date with the file and test every facility and subtype.

For actual construction, the journal's `ResourcesRequired` takes precedence.
Only a complete match on commodity symbols and required quantities can fill in
missing classification fields. If several types share a template, leave the
type open. If only the subtype varies, keep the common type.
