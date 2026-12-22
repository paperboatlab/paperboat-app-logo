# Architecture

The work is done by two files. [src/fold.jl](src/fold.jl) computes where every piece of paper is at a moment `t`, from 0 (the folded parcel) to 1 (the icon). [src/render.jl](src/render.jl) turns one such moment into a picture.

Two small files make them easy to use. [src/picture.jl](src/picture.jl) shows drawings and pictures in these notes and in Julix, and [src/PaperboatAppLogo.jl](src/PaperboatAppLogo.jl) loads everything with one line, `using PaperboatAppLogo`. [main.jl](main.jl) is a script that goes through all the stages for one icon.

## Stages

Each box is a function and what it returns, except the first, which is the input. The left column is `fold.jl`, the right one `render.jl`.

![The stages from a design to the PNG files](diagrams/architecture.diagram.svg)

| Function | Takes | Returns | Chapter |
| --- | --- | --- | --- |
| `cells` | the design | the facets: convex polygons on the flat sheet | [Geometry](geometry.md) |
| `tree` | the design | the facets, the centre facet, and for each other facet its parent and its crease | [Folding](folding.md) |
| `plan` | the design | a fold side per crease and the stages in which the creases open | [Unfolding](unfolding.md) |
| `faces` | the design, `t` | the corners of every facet in space | [Folding](folding.md) |
| `cfaces` | the design, `t` | the same corners, moved to stay centred in the tile | [Unfolding](unfolding.md) |
| `paper` | the design, `t` | a `Paper`: triangles, facet normals, crease lines, the outline from above | [Scene](ray-tracing/scene.md) |
| `finished` | a card stock design | the design with its outline cut so that the finished icon is a rounded square | [Geometry](geometry.md#square-finish) |
| `render` | the design, `t`, a size, samples per pixel | a 5 × size × size array: linear red, green, blue, alpha, share of paper; 8 × size × size for a card stock design, with the tile's red, green and blue as well | [Ray tracing](ray-tracing/index.md) |
| `save` | that array, a path | a PNG file | [Output](output.md) |
| `page`, `review` | the PNG files | an HTML page | [Output](output.md) |

These are the sizes of the data on the way, for the J at rest:

```julia
using PaperboatAppLogo
J = appnamed("Julix")
img = render(J, 1.0; px = 96, spp = 8)
(facets = length(cells(J)), triangles = length(paper(J, 1.0).tris), picture = size(img))
```

`main` runs the chain for one app and `render_all` for every app: once at `t = 1` for the icon, then once per frame.

## Cache

Three results are computed once per design and kept until Julia stops: the plan, whose search is the slowest part of the folding, the centring, and for a card stock design its finished sheet (`render` and `paper` ask for it). A changed design counts as a new one and gets its own. Everything else is computed again for each picture.

## Parallelism

`render` shares the rows of the picture between Julia's threads, which work at the same time. Each row writes only its own part of the array. Everything else runs on one thread.

## Repeatability

The same command gives the same pixels, whatever the number of threads. Each row draws its random numbers from its own generator with a fixed start, 7 plus the row's number, so it does not matter which thread takes it. The grain has one generator, which starts at 11.

```julia
img == render(J, 1.0; px = 96, spp = 8)
```

Another version of Julia may give other random numbers, and so slightly different pixels. The bytes of a PNG file also change between runs, because ImageMagick writes the time into it.

## Source

Both files whole. **Run** on one of these cards only loads the file: it draws nothing, and the cells do not need it. A second run warns that it replaces the first, which is harmless.

![[src/fold.jl]]

![[src/render.jl]]
