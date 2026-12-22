# Samples

This step takes the samples of a pixel and returns the pixel: the numbers that `render` keeps for every pixel, five for a design without `card` and eight for one with it. This is the pixel in column 40 and row 60 of the J, a card stock design:

```julia
using PaperboatAppLogo
J = appnamed("Julix")
img = render(J, 1.0; px = 128, spp = 16)
round.(img[:, 40, 60]; digits = 2)
```

- **Red, green, blue**: the average over the samples that met something. In a card stock design this is the paper's colour: the average over the samples that met paper.
- **Alpha**: the share of samples that met something. It is 0 outside the tile, 1 on it, and between the two along the edge, which makes the edge smooth.
- **Paper**: the share of those that met something that met paper. The [grain](../output.md#grain) uses it.
- **Tile** (card stock only, the last three numbers): the average colour of the samples that met the tile, so that [paper and tile](../output.md#paper-tone) are mixed after the paper's own tone.

## Noise

The samples are random, so the average is never exact. The error shrinks with the root of the number of samples: four times the samples halve the noise, and take four times as long. This is 1 sample per pixel beside 16:

```julia
picture([render(J, 1.0; px = 128, spp = 1) img]; grain = 0)
```

Enlarged, with 1, 4, 16 and 96 samples per pixel:

![The J with 1, 4, 16 and 96 samples per pixel](../images/samples.png)

The icons are made with 96. The unfolding frames use a third of that, since they are half as large and shown in motion.

## Cost

A sample on paper traces up to three rays: from the camera, to the light, and for the occlusion. Each is tested against every triangle. An icon of 768 px has about 57 million samples.
