# The designs, the folding and the unfolding plan, with a flat-shaded preview.
# Each icon is one uncut rounded-square sheet. A crease is a segment: it runs across the sheet, or ends on
# another crease (the bar of the A with a bar ends on its legs). The facets fold rigidly about the creases
# from a fixed centre facet, and shared corners stay welded, so the paper is never cut.
# t ∈ [0,1] eases the fold angles from the parcel (t=0) down to the propped relief (t=1).
# A design with a `card` field has the card stock finish (CARD below, `finished`, square.jl); one without it is folded as before.
# Run (from the repository's root): julia src/fold.jl → out/preview.html
module Fold
using LinearAlgebra

# every generated file goes to out/ (PNGs in out/png/)
const OUT = normpath(joinpath(@__DIR__, "..", "out")); const PNG = joinpath(OUT, "png")

const RADIUS = 0.2       # the sheet's corner radius (the sheet is the unit square)
const FOLDED = 150.0     # parcel fold angle at t=0, degrees
# The card stock finish, for a design with a `card` field: a squarer sheet (corner radius and the points on a corner), and the turn of
# the creases that pass edge-on to the camera slowed by `ease` (`crease_angle`). The field lists those creases: card = (ease_on = (1, 2), tone = …).
# Optional in it: `start` (the moment t where the unfolding pictures begin; 0, the parcel, without it), `farside` and `keep` (options of the square finish, square.jl).
const CARD = (radius = 0.15, segments = 24, ease = 0.15)
iscard(d) = hasproperty(d, :card)

# crease = (p, q, α°): line through p, q. The side AWAY from the centre (ROOT) tilts by α
# (negative = down), so the centre facet stays flat and tilts never pile up across the sheet.
# Points in the unit square, y up.
const ROOT = [0.5, 0.5]
const DESIGNS = [
    (name = "Simplicial", bg = ("#fbb4a0", "#da481d"), creases = [          # a Z-zigzag S
        ((0.0, 0.605), (0.80, 1.0), -26),
        ((0.0, 0.605), (1.0, 0.475), 26),
        ((1.0, 0.452), (0.15, 0.0), -15)],                                  # the bottom flap tilts down, away from the light
        card = (ease_on = (1, 2, 3), tone = (gain = 0.7661, offset = 0.1705))),
    (name = "Julix", bg = ("#b891f8", "#671cb1"), front = [1], steps = [[1], [2]], light = (-1.064, -0.285, 0.491), creases = [   # right part: front fold, opens first; light low from the left
        ((0.62, 0.0), (0.62, 1.0), -26),
        ((0.62, 0.0), (0.0, 0.50), 26)],
        card = (ease_on = (1, 2), tone = (gain = 0.9656, offset = 0.1567, shoulder = (0.9216, 0.9863)))),
    (name = "Articula", bg = ("#6caef8", "#125594"), folded = 178.0, light = (0.0, -3.15, 1.35), creases = [   # symmetric A: two legs, the side panels tilted back; light far below
        ((0.5, 1.0), (0.12, 0.0), -30), ((0.88, 0.0), (0.5, 1.0), -30)],
        card = (ease_on = (1, 2), start = 2 / 48, farside = true, keep = true)),
    (name = "Malachite", bg = ("#43e5b3", "#239372"), creases = [
        ((0.10, 0.0), (0.30, 1.0), -27), ((0.30, 1.0), (0.50, 0.0), 27),
        ((0.50, 0.0), (0.70, 1.0), -27), ((0.70, 1.0), (0.90, 0.0), 27)],
        card = (ease_on = (1, 2, 3, 4), tone = (brightness = -35.94, contrast = -1.46, knee = 0.92))),
]
# The A as it was before its new icon: a crossbar across the legs, no card stock finish. It is not an app's icon, so it is not in DESIGNS (and no
# picture is rendered of it), but the notes use it where they need a crease that ends on other creases, and the tests use it for a design without `card`.
const A_WITH_BAR = (name = "A with a bar", bg = ("#9cc4f2", "#4570c0"), folded = 178.0, light = (-0.15, 1.05, 0.55), creases = [   # symmetric A: top light
    ((0.5, 1.0), (0.12, 0.0), 34), ((0.88, 0.0), (0.5, 1.0), 34),         # legs
    ((0.2796, 0.42), (0.7204, 0.42), -13),                                # bar, ends exactly on the legs
    ((0.0, 0.6684), (0.2796, 0.42), -13), ((0.7204, 0.42), (1.0, 0.6684), -13)])  # bar mirrored across each leg (reverse fold)
const EXAMPLES = [A_WITH_BAR]

# ── 2D geometry ──
cr(a, b) = a[1] * b[2] - a[2] * b[1]
smoothstep(a, b, x) = (t = clamp((x - a) / (b - a), 0, 1); t * t * (3 - 2t))
function rounded_square(r = RADIUS, n = 10)
    pts = Vector{Vector{Float64}}()
    for (cx, cy, a0) in ((1 - r, r, -90), (1 - r, 1 - r, 0), (r, 1 - r, 90), (r, r, 180))
        for i in 0:n
            a = deg2rad(a0 + 90i / n); push!(pts, [cx + r * cos(a), cy + r * sin(a)])
        end
    end
    pts
end
rounded_square(d::NamedTuple) = iscard(d) ? rounded_square(CARD.radius, CARD.segments) : rounded_square()    # the sheet of a design

# A finished design (`finished`, square.jl) carries `warp`: w -> (outline, creases) for the sheet at weight w, and `warpt`: t -> w, the
# weights at fold time t. `faces` sets WT from it before it folds; the outline and the creases of everything else come through `geom`.
const WT = Ref{Any}(0.0)
geom(d) = hasproperty(d, :warp) ? d.warp(WT[]) : (rounded_square(d), d.creases)

function split(P, p, d)            # convex polygon by line p + s d → (left, right); empty if untouched
    L, R = similar(P, 0), similar(P, 0)
    for i in eachindex(P)
        a, b = P[i], P[mod1(i + 1, end)]
        sa, sb = cr(d, a - p), cr(d, b - p)
        abs(sa) < 1e-9 && (sa = 0.0); abs(sb) < 1e-9 && (sb = 0.0)    # on the line: no extra point
        sa >= 0 && push!(L, a); sa <= 0 && push!(R, a)
        if sa * sb < 0
            x = a + (b - a) * (sa / (sa - sb)); push!(L, x); push!(R, x)
        end
    end
    dedup(P) = [P[i] for i in eachindex(P) if norm(P[i] - P[mod1(i + 1, end)]) > 1e-9]
    dedup(L), dedup(R)
end

# cells of the crease arrangement (all convex, each planar on the surface)
# A crease is a segment: it splits only the cells it actually runs through, so it may end on
# another crease (the bar of the A with a bar ends on the legs) as well as on the sheet's edge.
inside_strict(P, x) = all(cr(P[mod1(i + 1, end)] - P[i], x - P[i]) > 1e-9 for i in eachindex(P))
# the outline of a finished design is a little non-convex: a point-in-polygon test that holds for it too
inpoly(P, x) = isodd(count(i -> ((a, b) = (P[i], P[mod1(i + 1, end)]); (a[2] > x[2]) != (b[2] > x[2]) &&
    x[1] < a[1] + (x[2] - a[2]) * (b[1] - a[1]) / (b[2] - a[2])), eachindex(P)))
inside_strict2(P, x) = inside_strict(P, x) || (inpoly(P, x) && minimum(i -> (a = P[i]; b = P[mod1(i + 1, end)]; e = b - a;
    h = clamp(sum((x - a) .* e) / sum(e .* e), 0, 1); norm(x - a - h * e)), eachindex(P)) > 1e-7)
runs_through(P, p, q) = any(s -> inside_strict2(P, p + (q - p) * s), range(0.01, 0.99, length = 99))
function cells(design)
    O, cs = geom(design)
    C = [O]
    for (p, q, _) in cs
        p, q = collect(p), collect(q)
        C = reduce(vcat, [runs_through(P, p, q) ? filter(P -> length(P) >= 3, collect(split(P, p, q - p))) : [P] for P in C])
    end
    C
end

smooth(t) = t * t * (3 - 2t)
rot(u, a) = (u = normalize(u); K = [0 -u[3] u[2]; u[3] 0 -u[1]; -u[2] u[1] 0]; I + sin(a)K + (1 - cos(a))K^2)
compose((A1, b1), (A2, b2)) = (A1 * A2, A1 * b2 + b1)
inside(P, x) = all(cr(P[mod1(i + 1, end)] - P[i], x - P[i]) >= -1e-9 for i in eachindex(P))

# Rigid folding: the cell holding ROOT never moves; every other cell rotates about the crease
# it shares with its parent (BFS tree). Where facets close a loop round a corner (the bar of the A with a bar, on its legs), the tree alone would tear,
# so corners shared by several cells are welded to their average: the sheet bends a hair, never cuts.
# At t=0 every flap is folded toward the viewer (+z, unfolds from the front) unless that makes
# layers pass through each other; then it folds from the back (see `plan`).
# Creases open in BFS order (outermost layer first), at most two at a time.
function tree(design)
    C = cells(design)
    lines = [(collect(p), normalize(collect(q) - collect(p)), α) for (p, q, α) in geom(design)[2]]
    on(v, (p, d, _)) = abs(cr(d, v - p)) < 1e-7
    shared(a, b) = [v for v in C[a] if any(w -> norm(v - w) < 1e-7, C[b])]
    root = findfirst(P -> inside(P, ROOT) || inpoly(P, ROOT), C)
    seen, edges, order, queue = Set([root]), [], Int[], [root]
    while !isempty(queue)
        a = popfirst!(queue)
        for b in eachindex(C)
            b in seen && continue
            sv = shared(a, b); length(sv) >= 2 || continue
            k = findfirst(L -> on(sv[1], L) && on(sv[2], L), lines); k === nothing && continue
            push!(edges, (a, b, k)); k in order || push!(order, k)
            push!(seen, b); push!(queue, b)
        end
    end
    C, lines, root, edges, order
end

# The angle of crease k at the eased progress u, from its parcel angle θ0 to its angle at rest θ1: a straight line, or, for a card stock
# design (`card.ease_on` lists the creases), a turn that is slowest where the flap is edge-on to the camera (speed ∝ 1/(ε + |sin θ|⁸)),
# so that a flap that passes upright, where one side of the paper gives way to the other, takes several frames. The same angles in the same order.
const EASED = Dict{Any,Any}()
function crease_angle(design, θ0, θ1, u, k = 0)
    (iscard(design) && k in design.card.ease_on) || return θ1 + (θ0 - θ1) * (1 - u)
    θs, ss = get!(EASED, (θ0, θ1, CARD.ease)) do
        θs = collect(range(θ0, θ1; length = 721)); ds = [CARD.ease + abs(sind((θs[i] + θs[i+1]) / 2))^8 for i in 1:720]
        ss = [0.0; cumsum(ds)]; (θs, ss ./ ss[end])
    end
    i = clamp(searchsortedlast(ss, u), 1, 720); f = (u - ss[i]) / max(ss[i+1] - ss[i], 1e-12)
    θs[i] + f * (θs[i+1] - θs[i])
end

function faces(design, t; p = plan(design))
    WT[] = hasproperty(design, :warpt) ? design.warpt(t) : 0.0
    C, lines, root, edges, _ = tree(design)
    s, order = p                                           # fold side per crease, unfold order
    S = length(order)                                      # stages: groups of 1–2 creases
    prog(k) = smooth(clamp(S * t - (findfirst(g -> k in g, order) - 1), 0, 1))
    deep = hasproperty(design, :folded) ? design.folded : FOLDED
    T = Dict(root => (Matrix(1.0I, 3, 3), zeros(3)))
    for (a, b, k) in edges
        p, d, α = lines[k]
        ang = deg2rad(crease_angle(design, s[k] * deep, α, prog(k), k))
        rs, cs = sign(cr(d, ROOT - p)), sign(cr(d, sum(C[b]) / length(C[b]) - p))
        β = ang * cs * (cs == rs ? -1 : 1)                 # away-from-root side lifts toward viewer
        A = rot([d; 0], β); q = [p; 0]
        T[b] = compose(T[a], (A, q - A * q))
    end
    pos = Dict{Vector{Float64},Vector{Vector{Float64}}}()
    for (i, P) in enumerate(C), v in P
        push!(get!(pos, round.(v, digits = 6), []), T[i][1] * [v; 0] + T[i][2])
    end
    [[sum(pos[round.(v, digits = 6)]) / length(pos[round.(v, digits = 6)]) for v in P] for P in C]
end

# ── front/back + order choice: try every fold side and unfold order, simulate the unfolding, keep
# the plan where no two facets pass through each other; among those, the most front folds.
function seg_tri(p, q, a, b, c)                         # does segment p→q pierce triangle abc?
    d = q - p; e1, e2 = b - a, c - a
    h = cross(d, e2); det = dot(e1, h); abs(det) < 1e-12 && return false
    f = 1 / det; w = p - a
    u = f * dot(w, h); (u < 1e-6 || u > 1 - 1e-6) && return false
    r = cross(w, e1); v = f * dot(d, r); (v < 1e-6 || u + v > 1 - 1e-6) && return false
    τ = f * dot(e2, r); 1e-6 < τ < 1 - 1e-6
end
fan(P) = [(P[1], P[i], P[i+1]) for i in 2:length(P)-1]
tri_hit(A, B) = any(seg_tri(A[i], A[mod1(i + 1, 3)], B...) for i in 1:3) || any(seg_tri(B[i], B[mod1(i + 1, 3)], A...) for i in 1:3)
function overlaps(design, t, p)
    C, F = cells(design), faces(design, t; p)
    touch(i, j) = count(v -> any(w -> norm(v - w) < 1e-7, C[j]), C[i]) >= 2   # share an edge
    count(1:length(F)) do i
        any(j -> !touch(i, j) && any(tri_hit(A, B) for A in fan(F[i]), B in fan(F[j])), i+1:length(F))
    end
end
function crossing(design, k)                             # crease k crosses another mid-sheet
    p, q = collect.(design.creases[k][1:2])
    any(j != k && begin
        a, b = collect.(design.creases[j][1:2]); d, e = q - p, b - a
        den = cr(d, e); abs(den) > 1e-12 && (u = cr(a - p, e) / den; v = cr(a - p, d) / den;
                                              1e-6 < u < 1 - 1e-6 && 1e-6 < v < 1 - 1e-6)
    end for j in eachindex(design.creases))
end
# unfold orders: every sequence of steps of one or two creases
chunks(v) = isempty(v) ? [Vector{Int}[]] : [[[v[1:k]]; c] for k in 1:min(2, length(v)) for c in chunks(v[k+1:end])]
groupings(v) = unique([sort.(c) for p in perms(v) for c in chunks(p)])
perms(v) = length(v) <= 1 ? [v] : [[x; q] for (i, x) in enumerate(v) for q in perms(deleteat!(copy(v), i))]
const PLANS = Dict{Any,Any}()                           # by design
# the design as it was before the card stock finish: its creases, colours and light, on today's sheet, with no fix and no eased turn
classic(d) = NamedTuple{filter(k -> k ∉ (:card, :warp, :warpt, :dev, :fixinfo), keys(d))}(d)
plan(design) = get!(PLANS, design) do                   # (sides, unfold order), searched once
    iscard(design) && return plan(classic(design))      # a card stock design folds by the plan found on today's sheet, not on its own
    n = length(design.creases); bfs = tree(design)[5]
    # A crease that crosses another inside the sheet may start unfolded (0): real paper can't hold
    # two crossing creases deeply folded at once. Then every crease not fully folded is pushed as
    # deep as it goes (10° steps, front first) while the paper still never passes through itself.
    pinned(k) = hasproperty(design, :front) && k in design.front       # must fold from the front
    opts = [pinned(k) ? (crossing(design, k) ? (1, 0) : (1,)) : crossing(design, k) ? (1, -1, 0) : (1, -1) for k in 1:n]
    steps = get(design, :steps, nothing)
    orders = steps !== nothing ? [steps] :                                  # order given by the design
             filter(o -> length(bfs) != 2 || length(o) == 2, groupings(bfs))   # two folds: one at a time
    cands = [(collect(s), o) for s in Iterators.product(opts...) for o in orders]
    bad(p) = sum(overlaps(design, t, p) for t in 0:0.05:0.95)
    s, o = argmin(cands) do (s, o)
        bad((s, o)) + 0.1count(==(0), s) + 0.01count(==(-1), s) + 0.001length(o)
    end
    s = Float64.(s)
    if bad((s, o)) > 0                 # still overlapping: back off the first-opened creases
        for k in reduce(vcat, o), m in 1-1/15:-1/15:1/15
            s2 = copy(s); s2[k] = sign(s[k]) * m
            bad((s2, o)) == 0 && (s = s2; @goto clean)
        end
    end
    @label clean
    for k in 1:n
        abs(s[k]) == 1 && continue
        for m in 1:-1/15:1/15
            x = findfirst(σ -> (s2 = copy(s); s2[k] = σ * m; bad((s2, o)) == 0), pinned(k) ? (1,) : (1, -1))
            x === nothing || (s[k] = (pinned(k) ? (1,) : (1, -1))[x] * m; break)
        end
    end
    (s, o)
end

# ── centring: while it unfolds, the folded piece stays centred in the tile. It is translated along
# one axis only (the one it drifts along most: the A vertically, the J horizontally), and gradually:
# the bounding-box offset smoothed over t (Gaussian, σ = 0.08), easing to 0 at t = 1.
const CENTRING = Dict{Any,Any}()
function centring(key, facesat; n = 201, σ = 0.08)
    get!(CENTRING, key) do
        ts = range(0, 1, length = n)
        raw = [[(vs = [v[ax] for f in facesat(t) for v in f]; 0.5 - (maximum(vs) + minimum(vs)) / 2) for t in ts] for ax in 1:2]
        ax = maximum(abs, raw[1]) >= maximum(abs, raw[2]) ? 1 : 2
        sm = [(w = exp.(-((ts .- t) ./ σ) .^ 2 ./ 2); sum(w .* raw[ax]) / sum(w)) for t in ts]
        sm .-= sm[end] .* ts
        (ax, t -> (i = clamp(t * (n - 1), 0, n - 1); k = min(floor(Int, i), n - 2); sm[k+1] + (sm[k+2] - sm[k+1]) * (i - k)))
    end
end
shift(F, ax, δ) = [[(w = copy(v); w[ax] += δ; w) for v in f] for f in F]
centred(key, facesat, t) = ((ax, off) = centring(key, facesat); shift(facesat(t), ax, off(t)))
cfaces(d, t) = centred(d, t -> faces(d, t), t)        # what every view and render uses

# ── the finished design: a card stock design whose cut edge is moved, flap by flap, so that the finished icon's outline is an exact
# rounded square (square.jl). The search takes about half a minute and is done once per design in a Julia session; `render` and `paper` call it.
include("square.jl")
const FINISHED = Dict{Any,Any}()
finished(d) = !iscard(d) || hasproperty(d, :warp) ? d : get!(FINISHED, d) do
    p = plan(d); d1 = squarefix(d, p)
    for _ in 1:2        # the piece is moved while it unfolds (`centring`): settle the outline on the square where it is seen
        PLANS[d1] = p; ax, off = centring(d1, t -> faces(d1, t)); memo = Dict{Float64,Any}(); w = d1.fixinfo.weights
        d1 = merge(d1, (; warpt = t -> get!(() -> w(t; sv = ax == 1 ? [off(t), 0.0] : [0.0, off(t)]), memo, Float64(t))))
    end
    PLANS[d1] = p; d1
end

# ── flat-shaded orthographic SVG, painter's algorithm ──
const LIGHT = normalize([-0.55, 0.72, 0.40])          # low raking light from top-left
const FLAT = LIGHT[3]
hexrgb(c) = [parse(Int, c[j:j+1], base = 16) for j in (2, 4, 6)]

const PAPER = [234, 232, 226]
mix(a, b, w) = a .+ (b .- a) .* w
rgbs(v) = "rgb(" * join(round.(Int, clamp.(v, 0, 255)), ",") * ")"

# White paper sheet (62% of the picture) on the app's gradient tile. The preview's shadows take the app hue; the render's are grey.
function svg(F, bg; yaw = 0.0, pitch = 0.0, size = 170, id = "g")
    V = rot([1, 0, 0], deg2rad(pitch)) * rot([0, 1, 0], deg2rad(yaw))
    proj = [[V * (v .- [0.5, 0.5, 0]) for v in f] for f in F]
    sc, cx, cy = 0.62size, 0.0, 0.0     # fixed frame: the centre facet never moves on screen
    P(v) = "$(round(size/2 + sc*(v[1]-cx), digits=2)),$(round(size/2 - sc*(v[2]-cy), digits=2))"
    shade = hexrgb(bg[2]) .* 0.55          # deepest shadow: dark app hue, never grey
    io = IOBuffer()
    print(io, """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 $size $size' width='$size' height='$size'>
      <defs><linearGradient id='b$id' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='$(bg[1])'/><stop offset='1' stop-color='$(bg[2])'/></linearGradient>
      <filter id='s$id' x='-30%' y='-30%' width='160%' height='160%'><feDropShadow dx='$(size/80)' dy='$(size/45)' stdDeviation='$(size/45)' flood-color='$(rgbs(shade))' flood-opacity='.45'/></filter></defs>
      <clipPath id='c$id'><rect x='$(size*.04)' y='$(size*.04)' width='$(size*.92)' height='$(size*.92)' rx='$(size*.22)'/></clipPath>
      <rect x='$(size*.04)' y='$(size*.04)' width='$(size*.92)' height='$(size*.92)' rx='$(size*.22)' fill='url(#b$id)'/>
      <g clip-path='url(#c$id)'><g filter='url(#s$id)'>""")    # paper past the tile is cut off
    for i in sortperm([sum(v[3] for v in f) / length(f) for f in proj])
        f = proj[i]
        n = sum(cross(f[j], f[mod1(j + 1, end)]) for j in eachindex(f))   # Newell normal
        norm(n) < 1e-9 && continue; n = normalize(n); n[3] < 0 && (n = -n)
        k = 1 + 1.6(clamp(dot(n, V * LIGHT) / FLAT, 0.0, 2.0) - 1)       # 1 = flat sheet
        rgb = k >= 1 ? mix(PAPER, [255, 255, 255], min(k - 1, 1)) : mix(PAPER, shade, min(1 - k, 0.8))
        col = rgbs(rgb)
        print(io, "<polygon points='", join(P.(f), " "), "' fill='$col' stroke='$col' stroke-width='0.5' stroke-linejoin='round'/>")
    end
    print(io, "</g></g></svg>"); String(take!(io))
end

# unfolding is shown straight-on: the centre facet (holding ROOT) stays facing the screen
const TS = [0.0, 0.25, 0.5, 0.75, 1.0]
function row(d, r)
    c = [svg(cfaces(d, t), d.bg; id = "$r$i") for (i, t) in enumerate(TS)]
    F = faces(d, 1.0)
    [c; svg(F, d.bg; yaw = -32, pitch = 28, id = "$(r)q"); svg(F, d.bg; size = 64, id = "$(r)m"); svg(F, d.bg; size = 32, id = "$(r)s")]
end
const HEAD = [["t=$t" for t in TS]; "t=1 · 3/4 check"; "64px"; "32px"]

function preview(out = joinpath(OUT, "preview.html"))
    io = IOBuffer()
    print(io, """<!DOCTYPE html><html><head><meta charset="utf-8"><title>paperboat-app-logo · folds</title>
    <style>body{font:13px/1.4 ui-monospace,monospace;background:#f1f0ed;color:#333;margin:24px}
    table{border-collapse:collapse}td{padding:4px;text-align:center;vertical-align:middle}th{font-weight:normal;color:#777;padding:4px;text-align:left}</style>
    </head><body><h3>paperboat-app-logo · folds and proportions</h3><table><tr><th></th>""")
    foreach(h -> print(io, "<th>$h</th>"), HEAD)
    print(io, "</tr>")
    for (r, d) in enumerate(DESIGNS)
        print(io, "<tr><th>$(d.name)</th>", join("<td>" .* row(d, r) .* "</td>"), "</tr>")
    end
    print(io, "</table></body></html>")
    mkpath(dirname(out)); write(out, String(take!(io))); println("wrote ", out)
end

if abspath(PROGRAM_FILE) == @__FILE__
    preview()
end
end
