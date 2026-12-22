# Activity suitability

The tooltip of the activity menu says how well the current loadout suits the
chosen activity, from 0 to 100 %, and what would help most. It is an estimate
of E.D.N.A., not something the game tells, and the tooltip says so.

## How it is worked out

[`loadoutMeasures`](../lib/ship/activity_fit.dart) turns the last `Loadout` of
the journal into numbers: tons of cargo, jump range, size of the mining
lasers, collector limpets at once and so on. Each activity has one or more
styles in [`activities-model.json`](../assets/activities-model.json), each
with the factors it needs. A factor scores 0 at `from` and 1 at `to`, and its
`penalty` is the share lost at 0. The suitability is the product of
`1 - penalty * (1 - score)` over the factors, so nothing makes up for a
missing essential such as the refinery of a miner. The best style counts.

| Activity | Styles |
|---|---|
| Cruising | none needed: any ship and loadout has 100 % |
| Trading | hauling |
| Exploration | one |
| Mining | laser, deep core, sub-surface deposits, surface deposits |
| Hunting | one |
| Powerplay | hauling, combat |

The hints are the factors of the best style that cost the most, at most three.

## Training

There is no public collection of loadouts labelled with how well they served:
EDDN does not carry `Loadout`. The examples in
[`activity_examples.json`](../tool/activity_examples.json) are therefore
**scored by hand** by E.D.N.A., following the advice of community guides. The
file names the guides (`sources`) and gives a reason for each score. The
ranges of the factors (`factors`) are set by hand from the same advice; the
penalties are learned.

    dart run tool/train_activity_model.dart

fits the penalties with the least squared error by gradient descent and writes
the asset. It uses no random numbers and no network, so the same examples
always give the same model; `test/ship/activity_fit_test.dart` trains again and
compares. To change the model, edit the examples, not the asset.

The script prints two errors per style, as a share of 1: over the examples it
learned from, and for each example judged by a model that never saw it. The
first is 0.03 or less. The second is up to 0.3, because many needs appear in a
single example: leave out the only one without a refinery, and nothing says
that a refinery matters. The model repeats the advice it was given and finds
nothing new. It has not been checked against earnings or results in the game.

## Limits

- Limpets at once: 1 to 4 per collector controller of size 1, 3, 5 and 7; 4 for
  a mining multi limpet controller, 14 for its Mk II, 8 for the universal one,
  one of them kept for a prospector.
- Engineering counts only through the jump range and the cargo capacity.
- Damaged or switched off modules count as fitted.
- Anti-xeno combat, passengers and exobiology are not told apart.
