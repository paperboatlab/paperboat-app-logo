# Geometry

This stage takes a design and returns its facets: the flat pieces between the creases, still lying on the unfolded sheet. These are the sheet of the J, its two creases, and its three facets.

![The J: sheet, creases, facets](images/geometry.svg)

## Sheet

The sheet is a square of side 1, with (0, 0) at the bottom left and y pointing up. Its corners are rounded with `RADIUS` = 0.2. `rounded_square` makes it a polygon with 44 points, 11 on each corner. A design with a `card` field has a squarer sheet: `CARD.radius` = 0.15, with 24 segments on each corner, so 100 points. The J has it, the A with a bar, which is not an icon any more, does not:

```julia
using PaperboatAppLogo
J = appnamed("Julix")
using PaperboatAppLogo.Render.Fold: rounded_square
(J = length(rounded_square(J)), A_with_bar = length(rounded_square(appnamed("A with a bar"))))
```

It is one sheet, and no stage cuts it. The letter is made by the creases alone.

## Creases

A crease is `(p, q, α)`: a line from `p` to `q`, and the angle `α` at which it rests. A positive angle lifts the far side of the crease toward the viewer, a negative one drops it. The far side is the one away from the sheet's centre.

`sheet` draws the creases of a design, the lifting ones solid and the dropping ones dashed. The numbers are their places in the design.

```julia
using PaperboatAppLogo
J = appnamed("Julix")
sheet(J)
```

These are the creases of the four icons and, last, of the A with a bar, which the notes use where a crease must end on others:

![The creases of the four designs](images/creases.svg)

Most creases run from edge to edge. The A with a bar, the A of the earlier icon, shows the other case: its bar, crease 3, ends exactly on the two legs, and creases 4 and 5 continue it to the edge.

## Facets

`cells` starts with the whole sheet and divides it along one crease after another.

```julia
sheet(J; facets = true)
```

The facets are polygons, kept as lists of corners. This counts the facets of each design:

```julia
[d.name => length(cells(d)) for d in DESIGNS]
```

To divide a polygon, `split` asks for each corner $a$ on which side of the crease it lies. The crease passes through $p$ in the direction $d$:

$$s(a) = d_x (a_y - p_y) - d_y (a_x - p_x)$$

Corners with a positive $s$ go to the left piece, corners with a negative one to the right piece, and corners on the line to both. Where an edge crosses the line, both pieces get the crossing point.

A line has no end but a crease has. `runs_through` therefore checks 99 points along the crease, and only a polygon with one of them inside is divided. This is how the bar of the A with a bar can stop at the legs.

## Square finish

The paper at rest is propped, not flat: a flap tilted by $\alpha$ shows only $\cos\alpha$ of its width from above. A sheet cut as a rounded square would end with notches where the flaps are. A card stock design is therefore cut differently, so that the finished icon is an exact rounded square. `finished` folds the design at $t = 1$ with its plan and walks along the rounded square. For each point it finds the flap that covers it, and the place on that flap's flat sheet that lands there. The creases do not move. Only the cut edge of each flap does, and the creases that meet it are made a little longer, so that they still cut the larger flaps. The flat sheet's cut reaches this far beyond the square, in percent of its side, on each side of the J:

```julia
finished(J).dev
```

`render` and `paper` call `finished` themselves. It takes a few seconds, once per design in a session. While the icon unfolds, every point of the outline goes from its place on the flat sheet to its final place, so the sheet is whole at every moment and no point crosses a crease on its way.

## Example

A sheet with one crease of your own. Move its two points and run the cell again:

```julia
mine = merge(J, (creases = [((0.3, 0.0), (0.6, 1.0), 26)],))
sheet(mine; facets = true)
```
