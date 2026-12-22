# Scene

`paper` takes the corners of the facets and builds what the rays can meet.

## Space

The picture goes from −0.5 to 0.5 in x and y. The tile lies at z = 0: a square of half width `TILE_HALF` = 0.46 with corners of radius `TILE_R` = 0.22. The tile of a card stock design is a squircle of the same half width instead, the shape with $|x/h|^5 + |y/h|^5 \le 1$ (`TILE_EXP` = 5), which has no radius and rounds off smoothly. The sheet's side is `SCALE` = 0.62 of the picture. Its lowest corner is always `LIFT` = 0.018 above the tile, so the paper never touches it.

Each facet is cut into triangles that share its first corner. It also gets a normal, the direction at right angles to its surface, which the light needs.

```julia
using PaperboatAppLogo
J = appnamed("Julix")
scene = paper(J, 1.0)
length(scene.tris)
```

Most of these triangles lie along the rounded corners. And these are the normals of the three facets; the centre facet looks straight up:

```julia
scene.normals
```

## Camera

The camera looks straight down, and all its rays are parallel. A ray starts at a random point of its pixel, at height 5, and goes in the direction (0, 0, −1). The random point spreads the samples over the pixel, which makes edges smooth.

## Intersection

`trace` finds the first thing a ray meets. It returns the distance, what it met (0 nothing, 1 paper, 2 tile), the triangle's number, and the place $u, v$ on that triangle. This ray goes down through the middle of the picture:

```julia
trace(scene, Vec(0, 0, 5), Vec(0, 0, -1))
```

And these are eleven rays from the left edge to the right one, with what each one met:

```julia
[x => trace(scene, Vec(x, 0, 5), Vec(0, 0, -1))[2] for x in -0.5:0.1:0.5]
```

A ray starts at $o$ and goes in the direction $d$. It meets a triangle with the corner $a$ and the edges $e_1$ and $e_2$ where

$$o + \tau d = a + u e_1 + v e_2$$

$\tau$ is the distance. The point lies inside the triangle if $u$ and $v$ are not negative and $u + v$ is at most 1. `hit_tri` solves this with the method of Möller and Trumbore. `trace` does it for every triangle and keeps the nearest one. Only if no triangle is hit does it look at the tile.
