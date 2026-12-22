# Folding

This stage takes the facets and an angle for each crease, and returns the corners of every facet in space. The sheet lies flat in x and y, and z points toward the viewer. This is the J from the side: flat, then with crease 1 at −26°, then with crease 2 at 26° as well.

![The J from the side, flat and with its creases turned one after the other](images/folding.svg)

`draw` shows the folded paper. `yaw` and `pitch` turn it, in degrees, so that you see it from the side:

```julia
using PaperboatAppLogo
J = appnamed("Julix")
draw(J, 1.0; yaw = -32, pitch = 28)
```

## Tree

The facet that contains the sheet's centre never turns, so the icon always faces the viewer. `tree` starts there and goes to every neighbour across a crease, then to the neighbours of those. Each facet gets one parent, and turns about the crease between them. For the J, both other facets hang on the centre facet, which has the number 2:

```julia
[(parent = a, child = b, crease = k) for (a, b, k) in tree(J)[4]]
```

The A with a bar has more levels. These are its six facets, with the creases in circles:

![The facets of the A with a bar](images/facets.svg)

And this is its tree. Each arrow goes from a parent to a child:

![The tree of the A with a bar](diagrams/tree.diagram.svg)

When the bar turns about crease 3, facet 2 takes facets 4 and 6 with it. Then these two turn about the legs as well.

## Rotation

A child facet turns by an angle $\beta$ about its crease, a line through $q$ with the direction $u$. A point $x$ of the facet goes to

$$A(x) = q + R (x - q), \qquad R = I + \sin\beta K + (1 - \cos\beta) K^2$$

$R$ is the rotation matrix, and $K$ is the matrix that takes the cross product with $u$. In words: move the crease to the origin, turn, and move it back. After that the child makes every turn its parent makes.

`faces` does this for all facets. These are the lowest and the highest corner of each facet, for the J at rest:

```julia
[round.(extrema(v[3] for v in facet); digits = 2) for facet in faces(J, 1.0)]
```

The first facet is the corner that crease 2 lifts, the second the centre facet, which stays at 0, and the third the side that crease 1 drops.

At rest every crease keeps its angle: the paper is propped and never pressed flat. If all facets lay in one plane, there would be no light and shade between them, and no letter.

## Welding

Facets that meet at a corner each compute where it goes. In the S, the J, the A and the M they agree.

In the A with a bar, four facets meet around each point where the bar touches a leg, and the tree reaches them by two routes that end in slightly different places. The sheet would tear there. `faces` therefore takes the average of all the places computed for a corner. The corners stay joined, and the facets bend a little instead: at rest no corner moves by more than 3.4 % of the sheet's side.

For the same reason the angles written for the creases 4 and 5 of the A with a bar have no effect. Their angles follow from the legs and the bar.
