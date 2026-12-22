# Unfolding

This stage gives every crease an angle for every moment `t`. At `t = 0` the sheet is a folded parcel, at `t = 1` it is the icon.

![The J unfolding in nine frames, from t = 0 to t = 1](images/julix-unfolding.png)

Change 0.4 to any moment from 0 to 1:

```julia
using PaperboatAppLogo
J = appnamed("Julix")
draw(J, 0.4)
```

## Plan

Two choices decide how a sheet unfolds: the side to which each crease folds, and the order in which the creases open. Together they are the plan.

```julia
plan(J)
```

The first list has one number per crease: 1 is folded to the front, toward the viewer, and −1 behind. The second list is the order. The J opens crease 1 first, then crease 2.

## Angles

A crease goes from its angle in the parcel to its angle at rest, $\alpha$:

$$\theta(t) = \alpha + (s D - \alpha) (1 - p(t))$$

$s$ is the fold side from the plan. $D$ is how far the parcel is folded: `FOLDED` = 150°, or a design's own `folded`, which is 178° for the A. $p(t)$ is the progress of the crease, from 0 to 1.

A card stock design lists the creases whose turn is slowed, `card.ease_on`. `crease_angle` turns them with a speed proportional to $1 / (\varepsilon + |\sin\theta|^8)$, with $\varepsilon$ = `CARD.ease` = 0.15, so a flap that passes upright, where one side of the paper gives way to the other, takes several frames instead of one. The angles and their order are the same.

## Stages

The creases open one or two at a time. Each step of the order is a stage, and all stages take equally long. Within its stage, the progress of a crease follows a curve that starts and stops gently:

$$\sigma(x) = x^2 (3 - 2x)$$

where $x$ goes from 0 to 1 during the stage. These are five moments of the J:

```julia
hcat((draw(J, t) for t in 0:0.25:1)...)
```

## Overlaps

Paper must not pass through paper. `overlaps` cuts the facets into triangles and counts the facets that an edge of another one pierces, at one moment. This compares the plan with one that folds both creases to the front:

```julia
front = ([1.0, 1.0], [[1], [2]])
[(t = t, front = overlaps(J, t, front), plan = overlaps(J, t, plan(J))) for t in 0:0.05:0.2]
```

With both to the front, the two flaps pass through each other while the parcel is closed. Here is the same mistake in the S, on the left, beside its real plan:

![The S at t = 0.2 with all creases to the front, and with its plan](images/sides.png)

## Search

`plan` tries every combination of sides and orders, and counts the overlaps of each at 20 moments.

![The search for a plan](diagrams/search.diagram.svg)

Between equals it prefers folds to the front, then fewer stages.

There are 2 combinations for the J, 96 for the S, 8 for the A, 1056 for the M and 384 for the A with a bar. The search takes a moment for the J and about half a minute for the M. It runs once per design in a Julia session.

| Icon | Fold sides | Stages |
| --- | --- | --- |
| S | front, behind, front | 2, then 1 and 3 |
| J | front, behind | 1, then 2 |
| A | behind, front | 1, then 2 |
| A with a bar | behind, front, front, front, front | 3, then 2, then 1 |
| M | behind, front, behind, front | 2 and 3, then 1 and 4 |

The creases 4 and 5 of the A with a bar are in no stage because nothing turns about them ([Folding](folding.md#welding)).

A card stock design does not search again on its own sheet. Its plan is the one found on today's sheet: radius 0.2, no square finish and no slowed turns, which is the same design without its `card` field. The tests check that its finished sheet has no overlaps either.

A design can fix a part of its plan. `front` lists creases that must fold to the front, and `steps` gives the order. The J uses both.

Only the A with a bar needs the step on the right, because each of its combinations has overlaps. One small step is enough: its bar folds to 166° instead of 178°.

A crease that crosses another in the middle of the sheet may also start flat, because paper cannot hold two crossing folds. None of the designs has such a crossing. If no clean plan exists, the program still runs, but the [tests](usage.md#tests) fail.

## Centring

A folded parcel lies to one side of the centre facet. `cfaces` moves the paper so that it stays in the middle of the tile. This is the J's parcel before and after:

```julia
[draw(faces(J, 0.0), J) draw(J, 0.0)]
```

`centring` measures how far the middle of the paper is from the middle of the tile at 201 moments. It corrects only the direction, x or y, with the larger distance, and smooths the result over `t` so that the paper glides. The correction ends at zero, so the icon lies exactly where its creases were designed.

The J's parcel moves 0.19 of the sheet's side to the right, the S's 0.13 up and that of the A with a bar 0.20 down. The A's and the M's do not move.
