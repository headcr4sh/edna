# Canonn Interstellar Research Group

E.D.N.A. links to [Canonn](https://canonn.science) in Help and bundles its codex reference and a snapshot of Thargoid surface sites. It fetches nothing from Canonn at run time.

## Thargoid surface structures on the Galaxy Map

The [CanonnED3D-Map snapshot](https://github.com/canonn-science/CanonnED3D-Map/blob/1425548bf76afc0a952f63cddf75d9bed6d4598a/Source/data/surface_sites.json) lists 234 sites in 233 systems. [The offline generator](external-services.md#galaxy-map-data) matches `surface_sites.json` to unique system names in the local catalogue, checks known coordinates and groups sites by body. The layer makes no claim about current activity.

For this file distributed with the map, retain [Canonn's MIT notice](../assets/licenses/CanonnED3D-Map-MIT.txt) and credit Canonn Interstellar Research Group. The API has separate terms.

## The codex reference in the Codex

`https://us-central1-canonn-api-236217.cloudfunctions.net/query/codex/ref`
names every entry of the in-game codex Canonn knows - the biology, geology,
anomalies, clouds, Thargoid and Guardian sites - by the `EntryID` of the
journal's `CodexEntry` events: English name, category, kind (genus, kind of
site), whether it came with Odyssey, and what Vista Genomics pays for a
sample. EDMC-Canonn and Canonn's own tools use the same reference.

- **Rules:** Canonn publishes no licence for its codex reference and no usage rules
  for its API (its cloud functions,
  <https://github.com/canonn-science/Canonn-GCloud>, are GPL-3.0; that is
  their code, not the data). E.D.N.A. uses the reference as the community's
  tools do, for a non-commercial fan tool, with credit
  (`lib/help/third_party.dart`, `assets/CREDITS.txt`, the foot of the Codex
  and every codex entry). Ask Canonn before a release
  that ships it; should they object, remove it.
- **Generated, not fetched:** `tool/update_canonn.dart` turns one download of
  the reference into `lib/codex/canonn_catalogue.dart` when a release is
  made. The request names the tool in its `User-Agent` and carries nothing
  about the player. The date of the download is written into the file and
  shown with the entries (`canonnAsOf`). Image links, image credits and the
  links to Canonn's data dumps are left out.
- **The player's log:** what the commander logged comes from their own
  journal (`CodexEntry`, `SellOrganicData`; `lib/codex/codex_log.dart`), kept
  in `codex_log.json` next to E.D.N.A.'s other files. It is not sent
  anywhere but to the player's own clients.
