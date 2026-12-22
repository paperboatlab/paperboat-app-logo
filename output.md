# Output

This stage takes the picture from the ray tracer and writes the files: a PNG for the icon and one for each frame, and pages to look at them.

## Tone

The ray tracer computes in linear light, where twice the number is twice the light. A screen expects sRGB values, which give dark tones more room. For a linear value $c$ from 0 to 1:

$$f(c) = \begin{cases} 12.92 c & c \le 0.0031308 \cr 1.055 c^{1/2.4} - 0.055 & \text{otherwise} \end{cases}$$

```julia
using PaperboatAppLogo
[c => round(lin2srgb(c); digits = 2) for c in (0.0, 0.05, 0.2, 0.5, 1.0)]
```

## Grain

The paper then gets a fine grey grain, as on film: one random number per pixel, the same for red, green and blue. `GRAIN` = 0.035 is its strength, and the tile gets none. Here it is three times as strong. Set it to 0 to turn it off:

```julia
J = appnamed("Julix")
img = render(J, 1.0; px = 192, spp = 16)
picture(img; grain = 0.1, curve = tone(J))
```

The crease of the J, enlarged two times, without and with the grain of the icons:

![The crease of the J without and with grain](images/grain.png)

## Paper tone

A card stock icon keeps the colour of its paper and the colour of its tile apart in the picture that `render` returns ([Samples](ray-tracing/samples.md)), so that the grain and the tone go on the paper alone. `pixels` adds the grain to the paper's colour, puts the tone curve on its luminance, and only then mixes it with the tile's colour by the paper's share of the pixel, in linear light. A pixel without paper is the tile's colour as it is. An edge pixel is a true mix, with no halo from the grain or the curve.

The curve is `curve15`, a +15 contrast curve with a soft shoulder at 0.92, or a version of it that the design brings, `card.tone`. `tone(d)` returns the curve of a design, and `picture` and `save` take it as `curve`. Each icon has its own so that all of them have the same light and the same shadow, measured on the finished icon at 512 px with 96 samples: the brightest facet's median luma is 236.5, the paper-weighted mean of the medians of the facets below the middle between the darkest and the brightest is 126, and fewer than 1 % of the paper's pixels reach 254. A design without `card` has no curve.

## PNG

`save` rounds the values to 8 bits and gives them to ImageMagick, which writes the PNG. Outside the tile the icon is transparent, so it can lie on any background. This is the J at 256, 128, 64, 32 and 16 px on a light and on a dark one:

![The J at five sizes, on light and on dark](images/sizes.png)

## Frames

The unfolding has nine frames by default, evenly spaced from `t = 0` to `t = 1`, or from the design's `card.start` (the A's is 2/48, a little after the parcel). They are half the icon's size. The last one shows the finished icon.

All pictures in `out/png/` are made with the same settings, so that the four icons look alike. After a change to a setting, all of them are rendered again.

The pictures of the four icons in `out/png/` come from a faster build of this ray tracer, which draws its samples from other random numbers. `render.jl` writes the same pictures up to that noise: on the paper of a 768 px icon a pixel differs by about 1.5 of 255 on average and by 30 at most, and the frames, which have a third of the samples, differ more.

## Pages

`page` writes `out/<app>.html`: the unfolding as a loop with a slider, the single frames, and the icon at several sizes on light and on dark. `review` writes `out/review.html`, the same for all apps. The pictures are inside the HTML file, so a page can be moved or sent by itself.
