# Tile

This step takes a point on the tile and returns its colour. The tile is a calm surface in the app's colour, with a gradient and the paper's shadow. The light of the [last chapter](light.md) does not fall on it.

## Gradient

The gradient goes from the first colour of the design, at the top left, to the second, at the bottom right. `tile_color` mixes the two. It returns linear light, where twice the number is twice the light, because sums of light are only right in those units. `lin2srgb` turns it back into the values a screen uses:

```julia
using PaperboatAppLogo
J = appnamed("Julix")
[p => round.(Int, 255 * lin2srgb.(tile_color(J.bg, p...))) for p in ((-0.46, 0.46), (0.0, 0.0), (0.46, -0.46))]
```

The first and the last are the J's two colours, `#b891f8` and `#671cb1`, as red, green and blue from 0 to 255.

## Shadow

The paper's shadow on the tile is not traced. `drop_shadow` takes the distance to the paper's outline, seen from above. It is 1 under the paper and fades to 0 at the distance `BLUR` = 0.04. Here it is along a line to the right, across the paper's edge:

```julia
scene = paper(J, 1.0)
[x => round(drop_shadow(scene, x, 0.0); digits = 2) for x in 0.28:0.01:0.34]
```

The tile loses at most `DARK` = 22 % of its light to it. The shadow has the same width on all sides, so the paper stands off the tile without pointing to a light.
