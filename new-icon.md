# New icon

[main.jl](main.jl) makes one icon from start to end. All its settings are at the top, so a new icon is a change to those few lines. The example is a V, which is not an icon of any app.

## Run

Open the repository's folder in [Julix](https://github.com/paperboatlab/julix), open `main.jl` and press **Run**. Or run it in a terminal, from the repository's root:

```sh
julia --project=. -t auto main.jl
```

It goes through the stages of these notes in order: creases, facets, fold, plan, unfolding, icon, files. Each is a section, which Julix can also run on its own, and shows its result as a figure. The whole script takes under a minute. The files go to `out/main/v/`, which Git ignores: the icon, the frames, and a page that plays them.

![The V unfolding in nine frames](images/v-unfolding.png)

## Settings

The first three settings make the letter:

```julia
using PaperboatAppLogo
name    = "V"
colours = ("#e9c46a", "#b5832a")    # the tile: top left, bottom right
creases = [                         # from a point, to a point, angle in degrees
    ((0.12, 1.0), (0.5, 0.0), 34),
    ((0.5, 0.0), (0.88, 1.0), 34)]
V = (; name, bg = colours, creases)
[sheet(V; facets = true) draw(V, 1.0)]
```

The V has two creases that meet at the bottom edge, and both lift their far side. For another letter, change the creases and run the cell again until the letter is right. Then write them into `main.jl`.

## Card stock

`main.jl` makes the V as the A is made: a rounded-square tile, ambient 0.30, no tooth. The icons of the S, the J and the M have the card stock finish, which a design asks for with a `card` field ([Usage](usage.md#card-stock)). This V has it, and its creases `ease_on`, which are slowed while they are edge-on:

```julia
Vc = merge(V, (card = (ease_on = (1, 2),),))
[sheet(Vc; facets = true) draw(Vc, 1.0)]
```

Add the same field to the design in `main.jl` to render the V with the finish. It then finds the square finish of its sheet first, which takes a few seconds, and the picture's tone is the +15 curve unless `card` has a `tone`: pass `curve = tone(design)` to `picture`.

- A crease runs from edge to edge, or ends on another crease.
- The sheet's centre lies inside a facet and not on a crease. That facet stays still.
- The angles are large enough to separate the facets. The four icons use 26° to 34° for the strokes of the letter and 13° for the A's bar.
- Few creases. The search for a plan grows fast with their number.

The other settings can stay as they are. `folded`, `front` and `steps` guide the [unfolding](unfolding.md), `light` to `roll` the [light](ray-tracing/light.md), `shadow` and `blur` the [shadow on the tile](ray-tracing/tile.md#shadow), and `grain` the [grain](output.md#grain). For the final quality, set `px` to 768 and `spp` to 96.

## Check

The sheet must unfold without passing through itself. `main.jl` prints the number of overlaps, which has to be 0:

```julia
(plan = plan(V), overlaps = sum(overlaps(V, t, plan(V)) for t in 0:0.05:0.95))
```

If it is not 0, a shorter crease, a smaller `folded` or a different place can help.

## App icon

An icon that belongs to an app goes into the list: add it at the end of `DESIGNS` in [src/fold.jl](src/fold.jl), as the others are written there. Then these commands check it and write it to `out/png/`:

```sh
julia --project=. -e 'using Pkg; Pkg.test()'
julia -t auto src/render.jl V 768 96 9
```

Every app has its own colour. Commit the new pictures with the changed `src/fold.jl`, and add the icon to the table in the [Introduction](index.md).

![The finished V at 512 px](images/v.png)
