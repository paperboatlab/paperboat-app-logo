# The ray tracer: the folded sheet as a picture. A paper-art look: light falls off inside each
# facet (a near, soft sphere light), creases roll softly and darken with ambient
# occlusion, neutral greys, film grain. The tile keeps its gradient: no light falloff on it,
# only a soft drop shadow around the paper. Grain is on the paper only.
# Run (from the repository's root): julia -t auto src/render.jl [Name] [px] [spp] [frames]   one app → out/<name>.html
#                     (Name: Simplicial, Julix, Articula or Malachite: the names in DESIGNS, fold.jl)
#                     julia -t auto src/render.jl all [px] [spp] [frames]      every app → out/review.html
# PNGs (final icon + unfolding frames) go to out/png/.
#   → <name>.png (final), <name>-NN.png (unfolding frames at px/2), <name>.html   (needs `magick`)
module Render
include("fold.jl")                   # the letters: designs, folding, centring
using .Fold: DESIGNS, EXAMPLES, OUT, PNG, cells, cfaces, cr, finished, hexrgb, inside, iscard, smooth, smoothstep
using LinearAlgebra, Random, Base64

struct Vec; x::Float64; y::Float64; z::Float64; end
Base.:+(a::Vec, b::Vec) = Vec(a.x + b.x, a.y + b.y, a.z + b.z)
Base.:-(a::Vec, b::Vec) = Vec(a.x - b.x, a.y - b.y, a.z - b.z)
Base.:*(a::Vec, s::Real) = Vec(a.x * s, a.y * s, a.z * s)
Base.:*(s::Real, a::Vec) = a * s
LinearAlgebra.dot(a::Vec, b::Vec) = a.x * b.x + a.y * b.y + a.z * b.z
LinearAlgebra.cross(a::Vec, b::Vec) = Vec(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
LinearAlgebra.normalize(a::Vec) = a * (1 / sqrt(dot(a, a)))
Base.show(io::IO, a::Vec) = print(io, "Vec(", join(round.((a.x, a.y, a.z); digits = 3), ", "), ")")

# ── scene (world: image spans [-0.5, 0.5]², tile on z = 0, camera looks down -z) ──
const SCALE = 0.62                    # paper size relative to the image
const TILE_HALF, TILE_R = 0.46, 0.22
const TILE_EXP = 5.0                  # a card stock design's tile is a squircle: |x/TILE_HALF|^5 + |y/TILE_HALF|^5 <= 1 (TILE_R is for the others)
const LPOS, LRAD = Vec(-0.5, 0.95, 0.55), 0.14    # near sphere light, low from the upper left
const AMB = 0.30                      # ambient share on the paper
const AMB_CARD = 0.25                 # the same for a card stock design
const REACH = 0.4                     # how far ambient occlusion looks for something in the way
const ROLL = 0.025                    # crease roll radius, in sheet units
const BLUR, DROP, DARK = 0.04, 0.0, 0.22     # paper's shadow on the tile: softness, offset down (none: even all round), depth
const LIFT = 0.018                   # paper hovers this far above the tile
const GRAIN = 0.035                   # film grain σ (display space)

struct Tri; a::Vec; e1::Vec; e2::Vec; n::Vec; cell::Int; r::NTuple{3,Vector{Float64}}; end
struct Paper; tris::Vector{Tri}; cells::Vector; normals::Vector{Vec}; lines::Vector; outline::Vector
              sheet::Vector; tile::Float64; end          # + the sheet's flat outline, for the cut edge; the tile's exponent (0: the rounded square)

const APPS = DESIGNS
seg(p, q) = (p, normalize(q - p), norm(q - p))     # a crease: its point, direction and length
appnamed(name) = (every = [APPS; EXAMPLES]; every[findfirst(d -> d.name == name, every)])     # an icon's design, or an example of the notes
# the moments t of the nine (or n) pictures of the unfolding: evenly from where the design's fold starts (`card.start`; the parcel, t = 0, without it) to the icon
fold_start(d) = iscard(d) ? get(d.card, :start, 0.0) : 0.0
frame_times(d, n) = (t0 = fold_start(d); [t0 + (k - 1) * (1 - t0) / (n - 1) for k in 1:n])


function paper(design, t)
    design = finished(design)                                 # a card stock design: with the outline that makes the finished icon a rounded square
    F = cfaces(design, t)
    C = cells(design)
    zmin = minimum(v[3] for f in F for v in f)
    P(v) = Vec((v[1] - 0.5) * SCALE, (v[2] - 0.5) * SCALE, (v[3] - zmin) * SCALE + LIFT)  # floats just above the tile
    tris, normals = Tri[], Vec[]
    for (ci, f) in enumerate(F)
        n = Vec(sum(cross(f[j], f[mod1(j + 1, end)]) for j in eachindex(f))...)
        n = normalize(n.z < 0 ? n * -1 : n)                   # the side facing the camera
        push!(normals, n)
        for i in 2:length(f)-1
            a, b, c = P(f[1]), P(f[i]), P(f[i+1])
            g = cross(b - a, c - a); dot(g, g) < 1e-14 && continue
            push!(tris, Tri(a, b - a, c - a, normalize(g), ci, (C[ci][1], C[ci][i], C[ci][i+1])))
        end
    end
    O, creases = Fold.geom(design)
    lines = [seg(collect(p), collect(q)) for (p, q, _) in creases]
    outline = [[(P(v).x, P(v).y) for v in f] for f in F]     # paper seen from the camera
    Paper(tris, C, normals, lines, outline, O, iscard(design) ? TILE_EXP : 0.0)
end

function hit_tri(T::Tri, o::Vec, d::Vec)        # Möller–Trumbore → (t, u, v)
    p = cross(d, T.e2); det = dot(T.e1, p)
    abs(det) < 1e-12 && return (Inf, 0.0, 0.0)
    inv = 1 / det; s = o - T.a
    u = dot(s, p) * inv; (u < 0 || u > 1) && return (Inf, 0.0, 0.0)
    q = cross(s, T.e1); v = dot(d, q) * inv; (v < 0 || u + v > 1) && return (Inf, 0.0, 0.0)
    t = dot(T.e2, q) * inv; t > 1e-7 ? (t, u, v) : (Inf, 0.0, 0.0)
end
function in_tile(x, y, e = 0.0)
    e > 0 && return abs(x / TILE_HALF)^e + abs(y / TILE_HALF)^e <= 1
    ax, ay = abs(x) - (TILE_HALF - TILE_R), abs(y) - (TILE_HALF - TILE_R)
    ax <= 0 || ay <= 0 ? (abs(x) <= TILE_HALF && abs(y) <= TILE_HALF) : ax^2 + ay^2 <= TILE_R^2
end
# nearest hit: (t, kind, tri index, u, v); kind 0 = miss, 1 = paper, 2 = tile
function trace(S::Paper, o::Vec, d::Vec)
    best, bi, bu, bv = Inf, 0, 0.0, 0.0
    for (i, T) in enumerate(S.tris)
        t, u, v = hit_tri(T, o, d); t < best && (best = t; bi = i; bu = u; bv = v)
    end
    best < Inf && return (best, 1, bi, bu, bv)       # paper is always seen over the tile
    tt = d.z < 0 ? -o.z / d.z : Inf
    if tt > 1e-7
        p = o + d * tt
        in_tile(p.x, p.y, S.tile) && return (tt, 2, 0, 0.0, 0.0)
    end
    (Inf, 0, 0, 0.0, 0.0)
end
occluded(S, o, d, tmax) = (h = trace(S, o, d); h[2] != 0 && h[1] < tmax)

# soft drop shadow: 1 under the paper's outline, fading over `blur` outside it, shifted down by `drop`
function drop_shadow(S::Paper, x, y; blur = BLUR, drop = DROP)
    q = (x, y + drop)
    inpoly(P) = isodd(count(i -> ((a, b) = (P[i], P[mod1(i + 1, end)]);
        (a[2] > q[2]) != (b[2] > q[2]) && q[1] < a[1] + (q[2] - a[2]) * (b[1] - a[1]) / (b[2] - a[2])), eachindex(P)))
    any(inpoly, S.outline) && return 1.0
    d = minimum(S.outline) do P
        minimum(eachindex(P)) do i
            a, b = P[i], P[mod1(i + 1, end)]; e = b .- a
            h = clamp(sum((q .- a) .* e) / max(sum(e .* e), 1e-12), 0, 1)
            hypot((q .- a .- h .* e)...)
        end
    end
    (1 - smooth(min(d / blur, 1)))^1.5
end

# rolled crease: near a crease, blend toward the neighbouring facet's normal (50/50 on the line)
function shading_normal(S::Paper, T::Tri, u, v, roll = ROLL)
    x = T.r[1] .+ u .* (T.r[2] .- T.r[1]) .+ v .* (T.r[3] .- T.r[1])   # point on the unfolded sheet
    n = S.normals[T.cell]
    for (p, d, len) in S.lines
        s = cr(d, x - p); abs(s) >= roll && continue
        a = dot(d, x - p); (a < -roll || a > len + roll) && continue          # beyond the crease's ends
        m = x .- 2s .* [-d[2], d[1]]                                     # mirror across the crease
        j = findfirst(P -> inside(P, m), S.cells)
        (j === nothing || j == T.cell) && continue
        w = 0.5 + 0.5 * smooth(abs(s) / roll)
        n = normalize(n * w + S.normals[j] * (1 - w))
    end
    n
end

function cosine_dir(n::Vec, rng)
    r, φ = sqrt(rand(rng)), 2π * rand(rng)
    a = abs(n.x) > 0.9 ? Vec(0, 1, 0) : Vec(1, 0, 0)
    u = normalize(cross(a, n)); v = cross(n, u)
    normalize(u * (r * cos(φ)) + v * (r * sin(φ)) + n * sqrt(max(0, 1 - r * r)))
end
function sphere_point(rng, lpos = LPOS, lrad = LRAD)
    while true
        p = Vec(2rand(rng) - 1, 2rand(rng) - 1, 2rand(rng) - 1)
        dot(p, p) <= 1 && return lpos + p * lrad
    end
end

srgb2lin(c) = c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055)^2.4
lin2srgb(c) = c <= 0.0031308 ? 12.92c : 1.055c^(1 / 2.4) - 0.055
function tile_color(bg, x, y)                               # diagonal gradient, linear light
    w = clamp((x - y) / (4TILE_HALF) + 0.5, 0, 1)            # top-left → bottom-right
    a, b = hexrgb(bg[1]) ./ 255, hexrgb(bg[2]) ./ 255
    srgb2lin.(a .+ (b .- a) .* w)
end

# ── the card stock's tooth and the sheet's cut edge (a design with a `card` field) ──
# value noise on the flat sheet, so it moves with the paper as it folds and never swims
function hsh(i, j, s)
    h = (UInt32(i & 0xffff) * 0x16a09e66 + UInt32(j & 0xffff) * 0x27d4eb2f + UInt32(s) * 0x9e3779b9) ⊻ 0x5bd1e995
    h = (h ⊻ (h >> 15)) * 0x2c1b3c6d; h = (h ⊻ (h >> 12)) * 0x297a2d39; (h ⊻ (h >> 15)) / 2.0^32
end
function vnoise(x, y, s)
    i, j = floor(Int, x), floor(Int, y); u, v = smooth(x - i), smooth(y - j)
    (1 - v) * ((1 - u) * hsh(i, j, s) + u * hsh(i + 1, j, s)) + v * ((1 - u) * hsh(i, j + 1, s) + u * hsh(i + 1, j + 1, s)) - 0.5
end
tooth(x, y, f) = vnoise(f * x, f * y, 1) + 0.5vnoise(2.03f * x + 7.1, 2.03f * y + 3.3, 2) + 0.25vnoise(4.1f * x + 1.7, 4.1f * y + 9.2, 3)
# the sheet's directions in 3D on a triangle: where the flat sheet's x and y axes go
function sheet_axes(T::Tri)
    d1, d2 = T.r[2] .- T.r[1], T.r[3] .- T.r[1]; det = d1[1] * d2[2] - d1[2] * d2[1]
    Tu = T.e1 * (d2[2] / det) + T.e2 * (-d1[2] / det); Tv = T.e1 * (-d2[1] / det) + T.e2 * (d1[1] / det)
    normalize(Tu), normalize(Tv)
end
# distance from a flat-sheet point to the sheet's outline, and the outward direction there
function edge_dist(O, x)
    best, dir = Inf, (0.0, 0.0)
    for i in eachindex(O)
        a, b = O[i], O[mod1(i + 1, end)]; e = b .- a
        h = clamp(sum((x .- a) .* e) / sum(e .* e), 0, 1); c = a .+ h .* e; dd = hypot((x .- c)...)
        dd < best && (best = dd; dir = dd > 1e-12 ? Tuple((c .- x) ./ dd) : (0.0, 0.0))
    end
    best, dir
end
const TOOTH = (freq = 110.0, slope = 0.05)    # tooth: features about 1/110 of the sheet, normals tilt about 3° on average
const RIM = (width = 0.0045, tilt = 0.75)      # cut edge: a band this wide (sheet units) turns toward the outside

# the light's settings are arguments: main.jl sets them, and scripts/figures.jl draws the picture with each of them off.
# A design without `card` gives a 5 × px × px array: linear red, green, blue of paper and tile together, alpha, share of paper.
# A card stock design gives 8 × px × px: 1-3 the paper's colour (the average over the samples that hit paper), 4 alpha, 5 share of paper,
# 6-8 the tile's colour (the average over the samples that hit the tile), so that `pixels` can put the grain and the tone on the paper alone.
function render(design, t; px = 512, spp = 96, seed = 7, amb = nothing, reach = REACH, roll = ROLL, lrad = LRAD, shadows = true,
                dark = DARK, blur = BLUR, drop = DROP, tooth_on = true, rim_on = true)
    S = paper(design, t)
    card = iscard(design)
    ambient = amb !== nothing ? amb : card ? AMB_CARD : AMB
    lpos = hasproperty(design, :light) ? Vec(design.light...) : LPOS   # per-icon light, if set
    img = zeros(Float64, card ? 8 : 5, px, px)
    Threads.@threads for j in 1:px
        rng = Xoshiro(seed + j)
        for i in 1:px
            acc, tacc, hits, onpaper = (0.0, 0.0, 0.0), (0.0, 0.0, 0.0), 0, 0
            for _ in 1:spp
                x = (i - 1 + rand(rng)) / px - 0.5; y = 0.5 - (j - 1 + rand(rng)) / px
                o, d = Vec(x, y, 5.0), Vec(0, 0, -1)
                th, kind, ti, u, v = trace(S, o, d)
                kind == 0 && continue
                hits += 1; onpaper += kind == 1
                p = o + d * th
                if kind == 2      # tile: its gradient + a soft drop shadow all around the paper
                    c = tile_color(design.bg, p.x, p.y) .* (1 - dark * drop_shadow(S, p.x, p.y; blur, drop))
                else              # paper: neutral, light falloff + AO, rolled creases
                    T = S.tris[ti]
                    g = dot(T.n, d) > 0 ? T.n * -1 : T.n
                    n = shading_normal(S, T, u, v, roll)
                    if card
                        # light the side of the paper the camera sees. The facet normals are averages over welded (slightly non-planar)
                        # facets and were always turned toward +z: when a flap passes edge-on its average flips while parts of it still
                        # face the camera, and their light would jump.
                        dot(n, g) < 0 && (n = n * -1)
                        if tooth_on || rim_on
                            x2 = T.r[1] .+ u .* (T.r[2] .- T.r[1]) .+ v .* (T.r[3] .- T.r[1])
                            Tu, Tv = sheet_axes(T)
                            if tooth_on                       # the paper's tooth: a fine bump on the flat sheet
                                f, e = TOOTH.freq, 0.25 / TOOTH.freq
                                hx = (tooth(x2[1] + e, x2[2], f) - tooth(x2[1] - e, x2[2], f)) / (2e * f)
                                hy = (tooth(x2[1], x2[2] + e, f) - tooth(x2[1], x2[2] - e, f)) / (2e * f)
                                nn = normalize(n - (Tu * hx + Tv * hy) * TOOTH.slope)
                                n = dot(nn, g) > 0 ? nn : n
                            end
                            if rim_on && (min(x2[1], x2[2], 1 - x2[1], 1 - x2[2]) < 0.03 || !(0 < x2[1] < 1 && 0 < x2[2] < 1))
                                dd, out = edge_dist(S.sheet, x2)        # the cut edge of the card: turns toward the outside
                                if dd < RIM.width
                                    w = RIM.tilt * (1 - smooth(dd / RIM.width))
                                    n = normalize(n * (1 - w) + (Tu * out[1] + Tv * out[2]) * w)
                                end
                            end
                        end
                    end
                    o2 = p + g * 1e-5
                    L = sphere_point(rng, lpos, lrad) - o2; dist = sqrt(dot(L, L)); L = L * (1 / dist)
                    direct = max(0, dot(n, L)) * dot(lpos, lpos) / dist^2
                    shadows && direct > 0 && dot(g, L) > 0 && occluded(S, o2, L, dist) && (direct = 0.0)
                    ao = occluded(S, o2, cosine_dir(g, rng), reach) ? 0.0 : 1.0
                    val = clamp((1 - ambient) * 1.5direct + ambient * ao, 0, 1.2)
                    val = 0.95 * val^1.4                      # more contrast, shade stays grey
                    c = (val, val, val) .* (1.0, 0.99, 0.97)
                end
                card && kind == 2 ? (tacc = tacc .+ c) : (acc = acc .+ c)
            end
            hits == 0 && continue
            if card
                onpaper > 0 && (img[1:3, i, j] .= acc ./ onpaper); hits > onpaper && (img[6:8, i, j] .= tacc ./ (hits - onpaper))
            else
                img[1:3, i, j] .= acc ./ hits
            end
            img[4, i, j] = hits / spp; img[5, i, j] = onpaper / hits
        end
    end
    img
end

# ── the tone of the paper in a card stock icon: the +15 curve, `curve15` (display luminance in, out), and one made from it for each icon ──
const CURVE = (brightness = -18, contrast = 15, highlights = 35, shadows = -11, whites = -12.5, blacks = 47.5, knee = 0.92)
function curve15(x; s = map(v -> v / 100, CURVE), knee = CURVE.knee)
    x = x^(2.0^(-s.brightness)); x = 0.5 + (x - 0.5) * (1 + s.contrast)
    x += 0.40s.highlights * smoothstep(0.45, 0.85, x) * (1 - x)
    x += 0.40s.shadows * smoothstep(0.08, 0.30, x) * (1 - smoothstep(0.30, 0.55, x)) * x
    x += 0.30s.whites * smoothstep(0.85, 1.0, x)
    x += 0.35s.blacks * (1 - smoothstep(0.0, 0.30, x)) * (1 - x)
    x > knee && (x = knee + (1 - knee) * tanh((x - knee) / (1 - knee))); clamp(x, 0, 1)
end
# The curve of one icon: the +15 curve with its own `brightness`, `contrast` and `knee` (sliders from -100 to 100, the other three as in CURVE),
# then `gain` and `offset` on the result, then a `shoulder = (T, M)` that eases what is above T toward M, so that no light face clips.
# No argument: the +15 curve itself.
function tone_curve(; gain = 1.0, offset = 0.0, shoulder = nothing, o...)
    c = merge(CURVE, NamedTuple(o))
    s = map(v -> v / 100, (brightness = c.brightness, contrast = c.contrast, highlights = c.highlights, shadows = c.shadows, whites = c.whites, blacks = c.blacks))
    function (x)
        y = offset + gain * curve15(x; s, knee = c.knee)
        shoulder === nothing || y <= shoulder[1] || (y = shoulder[1] + (shoulder[2] - shoulder[1]) * tanh((y - shoulder[1]) / (shoulder[2] - shoulder[1])))
        clamp(y, 0, 1)
    end
end
# the curve `pixels` takes for a design: nothing for one without `card` (it has no curve), else its own `card.tone`, or the +15 curve
tone(d) = !iscard(d) ? nothing : haskey(d.card, :tone) ? tone_curve(; d.card.tone...) : curve15

# tone + grain → 8-bit RGBA
# A 5-channel picture (no `card`): the grain on the paper's share of each pixel, as always.
# An 8-channel one: the paper's own colour gets the grain and `curve`, then it is mixed with the tile's own colour by coverage, in linear light.
# A pixel with no paper is the tile's average; an edge pixel is a true mix, with no halo from the curve or the grain.
function pixels(img; seed = 11, grain = GRAIN, curve = curve15)
    _, w, h = size(img); rng = Xoshiro(seed)
    buf = Vector{UInt8}(undef, 4w * h); k = 1
    card = size(img, 1) == 8
    for j in 1:h, i in 1:w
        if card
            g = grain * randn(rng); cov = img[5, i, j]
            if cov == 0
                for ch in 1:3 buf[k] = round(UInt8, 255clamp(lin2srgb(clamp(img[5+ch, i, j], 0, 1)), 0, 1)); k += 1 end
            else
                d = [clamp(lin2srgb(clamp(img[ch, i, j], 0, 1)) + g, 0, 1) for ch in 1:3]
                if curve !== nothing
                    Y = 0.2126d[1] + 0.7152d[2] + 0.0722d[3]; d = clamp.(d .+ (curve(Y) - Y), 0, 1)
                end
                for ch in 1:3
                    lin = cov * srgb2lin(d[ch]) + (1 - cov) * img[5+ch, i, j]
                    buf[k] = round(UInt8, 255clamp(lin2srgb(clamp(lin, 0, 1)), 0, 1)); k += 1
                end
            end
        else
            g = grain * randn(rng) * img[5, i, j]
            for ch in 1:3
                buf[k] = round(UInt8, 255clamp(lin2srgb(clamp(img[ch, i, j], 0, 1)) + g, 0, 1)); k += 1
            end
        end
        buf[k] = round(UInt8, 255clamp(img[4, i, j], 0, 1)); k += 1
    end
    buf
end

# 8-bit RGBA → PAM → PNG via magick
function save(img, path; o...)
    _, w, h = size(img); buf = pixels(img; o...)
    mkpath(dirname(path)); pam = path * ".pam"
    open(pam, "w") do io
        write(io, "P7\nWIDTH $w\nHEIGHT $h\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n", buf)
    end
    run(`magick $pam $path`); rm(pam)
end

# self-contained page: each image embedded once, so it opens anywhere (synced folders, previews)
function page(name, frames; dir = PNG, out = OUT, start = 0.0)        # dir: where the PNGs are, out: where the page goes, start: the t of frame 1
    file = lowercase(name)
    uri(f) = "data:image/png;base64," * base64encode(read(joinpath(dir, f)))
    F = [uri("$file-$(lpad(k, 2, '0')).png") for k in 1:frames]
    final = uri("$file.png")
    ts = range(start, 1, length = frames)
    figs = join(["<figure><img data-k='$k'><figcaption>t = $(round(t, digits=3))</figcaption></figure>" for (k, t) in enumerate(ts)])
    sizes = join(["<img data-k='0' width='$s' height='$s'>" for s in (256, 128, 64, 32)])
    write(joinpath(out, "$file.html"), """<!DOCTYPE html><html><head><meta charset="utf-8"><title>$name · paperboat-app-logo</title>
    <style>body{margin:0;font:13px ui-monospace,monospace;background:#f1f0ed;color:#555}
    section{display:flex;gap:24px;align-items:end;flex-wrap:wrap;padding:32px}.d{background:#1c1c1e;color:#999}
    figure{margin:0;text-align:center}figure img{width:180px}#play img{width:360px}
    input[type=range]{width:360px}</style></head><body>
    <section id="play"><div><img id="f" data-k="1"><br><input id="s" type="range" min="1" max="$frames" value="1">
    <label><input id="a" type="checkbox" checked> loop</label></div>
    <img data-k="0" width="360"></section>
    <section>$figs</section>
    <section>$sizes</section><section class="d">$sizes</section>
    <script>const F=$("[" * join(["'" * f * "'" for f in [final; F]], ",") * "]");   // F[0] = final
    document.querySelectorAll('img[data-k]').forEach(i=>i.src=F[+i.dataset.k]);
    const f=document.getElementById('f'),s=document.getElementById('s'),a=document.getElementById('a');
    const show=k=>{s.value=k;f.src=F[k]};s.oninput=()=>show(+s.value);
    let k=1,dir=1;setInterval(()=>{if(!a.checked||matchMedia('(prefers-reduced-motion: reduce)').matches)return;
    k+=dir;if(k>$frames||k<1){dir=-dir;k+=2*dir}show(k)},260);</script></body></html>""")
end

function main(name = "Articula", px = 512, spp = 96, frames = 9)
    d = appnamed(name)
    file = lowercase(name); dir = PNG
    @time save(render(d, 1.0; px, spp), joinpath(dir, "$file.png"); curve = tone(d))
    ts = frame_times(d, frames)
    @time for (k, t) in enumerate(ts)
        save(render(d, t; px = px ÷ 2, spp = max(spp ÷ 3, 16)), joinpath(dir, "$file-$(lpad(k, 2, '0')).png"); curve = tone(d))
    end
    page(name, frames; start = fold_start(d))
    println("wrote $file.png, $frames frames, $file.html  (", Threads.nthreads(), " threads)")
end

# every app: final icon + unfolding frames, then one review page
function render_all(px = 768, spp = 96, frames = 9)
    for d in APPS
        file = lowercase(d.name); dir = PNG
        save(render(d, 1.0; px, spp), joinpath(dir, "$file.png"); curve = tone(d))
        for (k, t) in enumerate(frame_times(d, frames))
            save(render(d, t; px = px ÷ 2, spp = max(spp ÷ 3, 16)), joinpath(dir, "$file-$(lpad(k, 2, '0')).png"); curve = tone(d))
        end
        println("rendered ", d.name); flush(stdout)
    end
    review(frames)
end

# review.html: per app an unfolding loop (all in step) and the icon from 512 down to 16 px,
# on light and dark. Images are embedded once, so the page opens anywhere.
function review(frames = 9)
    dir = PNG
    uri(f) = "data:image/png;base64," * base64encode(read(joinpath(dir, f)))
    imgs, rows = String[], String[]
    for d in APPS
        file = lowercase(d.name); base = length(imgs)
        push!(imgs, uri("$file.png")); append!(imgs, [uri("$file-$(lpad(k, 2, '0')).png") for k in 1:frames])
        sizes = join(["<img data-k='$base' width='$s' height='$s'>" for s in (512, 256, 128, 64, 32, 16)])
        push!(rows, """<h2>$(d.name)</h2><section><img class='anim' data-base='$(base + 1)' data-k='$(base + 1)' width='256' height='256'>
          <div class='l'>$sizes</div></section><section class='d'>$sizes</section>""")
    end
    write(joinpath(OUT, "review.html"), """<!DOCTYPE html><html><head><meta charset="utf-8"><title>paperboat-app-logo · all icons</title>
    <style>body{margin:0;font:13px ui-monospace,monospace;background:#f1f0ed;color:#555}
    h2{font-weight:normal;font-size:13px;margin:0;padding:24px 32px 0}
    section{display:flex;gap:24px;align-items:end;flex-wrap:wrap;padding:16px 32px}.l{display:contents}
    .d{background:#1c1c1e}</style></head><body>
    <h2>paperboat-app-logo · all icons (loop: unfolding t = 0 → 1 and back)</h2>
    $(join(rows, "\n"))
    <script>const F=$("[" * join(["'" * f * "'" for f in imgs], ",") * "]");
    document.querySelectorAll('img[data-k]').forEach(i=>i.src=F[+i.dataset.k]);
    const A=[...document.querySelectorAll('img.anim')];let k=0,dir=1;
    if(!matchMedia('(prefers-reduced-motion: reduce)').matches)setInterval(()=>{k+=dir;if(k>=$frames||k<0){dir=-dir;k+=2*dir}
      A.forEach(i=>i.src=F[+i.dataset.base+k])},240);</script></body></html>""")
    println("wrote review.html")
end

if abspath(PROGRAM_FILE) == @__FILE__
    a = ARGS
    if get(a, 1, "") == "all"
        render_all(length(a) >= 2 ? parse(Int, a[2]) : 768, length(a) >= 3 ? parse(Int, a[3]) : 96,
                   length(a) >= 4 ? parse(Int, a[4]) : 9)
    else
        main(length(a) >= 1 ? a[1] : "Articula", length(a) >= 2 ? parse(Int, a[2]) : 512,
             length(a) >= 3 ? parse(Int, a[3]) : 96, length(a) >= 4 ? parse(Int, a[4]) : 9)
    end
end
end
