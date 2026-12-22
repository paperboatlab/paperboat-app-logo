# Introduction

The program in this repository folds and ray-traces the icons of the [Paperboat](https://github.com/paperboatlab/paperboat) apps. Each icon is one square sheet of paper on a coloured tile, creased so that the folds show the app's initial: S for Simplicial, J for Julix, A for Articula, M for Malachite.

![The four app icons: S, J, A and M](images/icons.png)

The program makes one set of pictures per app: the icon, and the frames of its sheet unfolding into it. It is written in Julia, uses only the standard library, and calls ImageMagick to write the PNG files. The chapters follow the data through the program, and each one takes what the one before it computed.

## Examples

The Julia blocks in these notes are cells. In Malachite, press **Run** on a cell, or choose **Note > Run all cells** for a whole chapter. The first cell of each chapter loads the program, so run that one first. Change a number in a cell and run it again to see what it does. The cells write no files.

## Input

The input is a list of designs, `DESIGNS` in [src/fold.jl](src/fold.jl). A design has a name, the two colours of the tile, and the creases. This is the J:

```julia
using PaperboatAppLogo
J = appnamed("Julix")
pairs(J)
```

Each crease is two points on the sheet and an angle in degrees. The sheet goes from 0 to 1 in both directions. `front` and `steps` are optional and explained in [Unfolding](unfolding.md). The J has the fewest creases, so it is the example in most chapters.

| App | Initial | Creases | Tile, top left to bottom right |
| --- | --- | --- | --- |
| Simplicial | S | 3 | `#fbb4a0` to `#da481d` |
| Julix | J | 2 | `#b891f8` to `#671cb1` |
| Articula | A | 2 | `#6caef8` to `#125594` |
| Malachite | M | 4 | `#43e5b3` to `#239372` |

Each app has one colour and shares it with no other app. The paper, the light and the tile's shape come from the same constants, so the icons differ only in colour and initial. A design can have its own light, as the J and the A do ([Light](ray-tracing/light.md)).

A design can also have a `card` field, which gives it the card stock finish: paper with a tooth and a cut edge, a squarer sheet, a squircle tile, and a tone of its own ([Usage](usage.md#card-stock)). All four icons have it. A design without a `card` field, such as the V of [New icon](new-icon.md) or the A with a bar that these notes use as an example, is folded and drawn as it was before the finish.

## Output

`render` makes the picture. Here it is small and quick, with 16 samples per pixel instead of 96:

```julia
picture(render(J, 1.0; px = 192, spp = 16))
```

The program writes the full size to files:

| File | Content |
| --- | --- |
| `out/png/julix.png` | the icon, 768 px in this repository |
| `out/png/julix-01.png` to `julix-09.png` | the unfolding at half that size: frame 1 is the folded parcel, frame 9 the icon |
| `out/julix.html`, `out/review.html` | pages to look at one app or all of them |
| `out/preview.html` | the folds, flat-shaded, without ray tracing |

The PNG files are the product and are kept in Git. The pages are made again when needed. These are the nine frames of each app, from the parcel on the left to the icon on the right:

![The unfolding of the four icons, one row per app](images/unfolding.png)

The Paperboat logo is not made by this program.

```toctree
[[architecture]]
[[geometry]]
[[folding]]
[[unfolding]]
[[ray-tracing/index]]
[[output]]
[[usage]]
[[new-icon]]
```
