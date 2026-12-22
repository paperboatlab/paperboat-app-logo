# The square finish of the card stock icons (included by fold.jl, in module Fold).
#
# The finished icon (t = 1) is seen from the camera with an outline that is an exact rounded square. Every flap keeps its rigid fold and
# the creases are the same lines; only where the sheet's cut edge lies on each flap moves out, by what folding takes away in the camera's view.
#
# Construction, the same for every design:
#   1. Fold the plain design at t = 1 with its plan. Each facet's fold is an affine map from the flat sheet to the screen.
#   2. Walk along the rounded square (the target). Each target point is covered on the screen by one facet: the one in whose own region
#      (between its creases, extended) the point pulled back through the facet's map lies. Where the covering facet changes lies where a
#      crease's hinge meets the square: a crease end, found by bisection. Crease ends slide along their own crease.
#   3. Every outline point is the target pulled back through its facet's map, so it lies in its facet's own convex region and nothing can
#      cross a crease. Four passes against the welded geometry that the animation really uses polish the points.
#   4. During the fold an outline point goes from its place on the flat sheet (weight 0: the nearest place of its facet's original edge) to
#      its final place (weight 1). The weight brings the point's screen position as near to its place on the square as the flap's current
#      fold allows ((1/cos θ - 1) / (1/cos α - 1) for a flap hinged on the centre facet: exactly what the fold hides in the projection). It is
#      0 while the flap is on the far side of flat, fades out while the flap is folded past upright (the parcel stays as it is), and a corner that
#      the fold itself swings past the square is put back on it.
#   5. The creases that meet the outline (and no other crease) are made 0.3 longer, so that they still cut the larger flaps.
#
# Two options, set in a design's `card` field (a design that does not set them is fixed as above):
#   farside = true   a flap that leans back (it folds behind and comes through flat late) is fixed too while it is within 90° of flat; without it
#                    the corner of such a flap swings past the square for a few frames;
#   keep = true      the trim of a corner that the fold swings past the square comes in smoothly as the flap leaves edge-on, and an outline point
#                    never ends on the other side of a crease from where it starts (the weights and the centring's drift can put it there for a few frames).
#
# `squarefix(d, plan)` takes a card stock design and its plan and returns the design with three more fields: `warp(w)` (outline and creases
# for the weights w), `warpt(t)` (the weights at fold time t) and `dev` (how far the flat sheet is from the square, in % of its side per side).
sdf_sq(x, R) = (q = abs.(x .- 0.5) .- (0.5 - R); hypot(max(q[1], 0), max(q[2], 0)) + min(max(q[1], q[2]), 0) - R)   # signed distance to the rounded square
function sdf_grad(x, R)                                  # outward direction of the square's distance at x
    e = 1e-6; [(sdf_sq(x + [e, 0], R) - sdf_sq(x - [e, 0], R)) / 2e, (sdf_sq(x + [0, e], R) - sdf_sq(x - [0, e], R)) / 2e]
end
function affine(P, Q)                                     # least-squares affine map P → Q (a facet's sheet → screen or 3D)
    X = hcat([[p[1], p[2], 1.0] for p in P]...)'; Y = hcat([q for q in Q]...)'
    W = X \ Y; W[1:2, :]', W[3, :]                         # (linear part, offset)
end

# the gate of a flap from the angle θ of its crease now, its final angle α and its parcel angle θ0
gate(θ, α, θ0) = sign(θ) != sign(α) ? 0.0 :                # still on the other side of flat: no fix yet
    abs(θ) >= 90 ? smoothstep(abs(θ0), 90.0, abs(θ)) : 1.0   # folded past upright (the parcel): fade out toward t = 0
gate_both(θ, α, θ0) = abs(θ) >= 90 ? smoothstep(abs(θ0), 90.0, abs(θ)) : 1.0     # the same for a flap on either side of flat (`farside`)
function crease_theta(d, p, k, t)                           # crease k's angle at fold progress t (the animation's own timing)
    sides, order = p; S = length(order); deep = hasproperty(d, :folded) ? d.folded : FOLDED
    prog = smooth(clamp(S * t - (findfirst(g -> k in g, order) - 1), 0, 1))
    α = d.creases[k][3]; θ0 = sides[k] * deep
    crease_angle(d, θ0, α, prog, k), α, θ0
end

crease_dist(c, v) = (pp = collect(c[1]); qq = collect(c[2]); abs(cr(normalize(qq - pp), v - pp)))   # distance from the crease's line
function distseg(x, a, b)
    e = b - a; h = clamp(dot(x - a, e) / dot(e, e), 0, 1); norm(x - a - h * e)
end
nearest_on(a, b, x) = (e = b - a; dot(e, e) < 1e-18 ? a : a + clamp(dot(x - a, e) / dot(e, e), 0, 1) * e)
polydist(P, v) = inside(P, v) ? 0.0 : minimum(i -> distseg(v, P[i], P[mod1(i + 1, end)]), eachindex(P))
centroid(P) = sum(P) / length(P)
function clamp_into(P, v)                                   # v, or the nearest point of the convex region P if v is outside
    inside(P, v) && return v
    best, bp = Inf, v
    for i in eachindex(P) x = nearest_on(P[i], P[mod1(i + 1, end)], v); dd = norm(x - v); dd < best && (best = dd; bp = x) end
    bp
end

# the creases, each end that meets the outline (and no other crease) made longer by `len`
function extended(d, R, len)
    map(enumerate(d.creases)) do (k, (pp, qq, α))
        pp, qq = collect(pp), collect(qq); dir = normalize(qq - pp)
        free(e) = sdf_sq(e, R) > -1e-6 && all(j -> j == k || distseg(e, collect(d.creases[j][1]), collect(d.creases[j][2])) > 1e-7, eachindex(d.creases))
        free(pp) && (pp = pp - len * dir); free(qq) && (qq = qq + len * dir)
        (Tuple(pp), Tuple(qq), α)
    end
end

# segment a→b properly crosses segment p→q
function seg_cross(a, b, p, q)
    d1, d2 = b .- a, q .- p; den = cr(d1, d2); abs(den) < 1e-14 && return false
    u = cr(p .- a, d2) / den; v = cr(p .- a, d1) / den
    1e-9 < u < 1 - 1e-9 && 1e-9 < v < 1 - 1e-9
end

# points that coincide are one (a zero-length edge breaks the cell tests)
function undup(P)
    n = length(P); keep = [norm(P[i] - P[mod1(i - 1, n)]) > 1e-7 for i in 1:n]; P[keep]
end

function squarefix(d, p; R = CARD.radius, iters = 4, quiet = true)
    PLANS[d] = p
    O = rounded_square(R, CARD.segments); nc = length(d.creases)
    C0 = cells(d); nC = length(C0)                           # the flat sheet's facets (no fix)
    _, _, root, edges, _ = tree(d)
    parent_crease = Dict(b => k for (a, b, k) in edges)       # the crease that folds each facet (its tree edge to the centre facet)
    # each facet's fold at fold time t: the affine map sheet → screen (linear part, offset)
    facemaps(t) = (Fb = faces(d, t; p); [affine(C0[c], [q[1:2] for q in Fb[c]]) for c in 1:nC])
    M = facemaps(1.0)
    Minv(c, s) = M[c][1] \ (s - M[c][2])
    # each facet's own region, extended far past the sheet: the same creases, a big box instead of the outline
    BOX = [[-2.0, -2.0], [3.0, -2.0], [3.0, 3.0], [-2.0, 3.0]]
    csbig = extended(d, R, 4.0)
    Cb = cells(merge(d, (; warp = w -> (BOX, csbig), warpt = t -> 0.0)))
    length(Cb) >= nC || error("the extended regions have $(length(Cb)) facets, the sheet $nC")   # (more: where two extended creases cross far outside)
    bigC = [Cb[findfirst(P -> inside(P, centroid(C0[c])), Cb)] for c in 1:nC]
    # where each crease meets the outline (flat): its crease ends
    cends = [Vector{Float64}[] for _ in 1:nc]; ends = Tuple{Int,Vector{Float64},Vector{Float64}}[]
    for (k, (pp, qq, _)) in enumerate(d.creases)
        pp, qq = collect(pp), collect(qq); dir = normalize(qq - pp)
        for i in eachindex(O)
            a, b = O[i], O[mod1(i + 1, end)]; e = b - a; den = cr(qq - pp, e); abs(den) < 1e-14 && continue
            u = cr(a - pp, e) / den; v = cr(a - pp, qq - pp) / den
            (-1e-9 <= u <= 1 + 1e-9 && -1e-9 <= v < 1 - 1e-12) || continue
            x = pp + u * (qq - pp)
            any(e -> norm(e - x) < 1e-7, cends[k]) || push!(cends[k], x)
            any(e -> norm(e[2] - x) < 1e-7, ends) || push!(ends, (k, x, dot(dir, x .- 0.5) > 0 ? dir : -dir))
        end
    end
    # the original outline with its crease ends in it (the sheet's flat outline, as the animation starts)
    O2 = Vector{Float64}[]
    for i in eachindex(O)
        a, b = O[i], O[mod1(i + 1, end)]; push!(O2, a)
        on = [(j, sum((e[2] - a) .* (b - a)) / sum((b - a) .^ 2)) for (j, e) in enumerate(ends)
              if abs(cr(b - a, e[2] - a)) < 1e-9 && 1e-7 < sum((e[2] - a) .* (b - a)) / sum((b - a) .^ 2) < 1 - 1e-7]
        for (j, _) in sort(on; by = last) push!(O2, ends[j][2]) end
    end
    n0 = length(O2)
    onoutline(x) = minimum(i -> distseg(x, O2[i], O2[mod1(i + 1, n0)]), 1:n0) < 1e-6
    # each facet's own place on the sheet's outline: its edges on it, and its corners on it (a facet may only touch the outline in a point)
    runs = [vcat([(C0[c][j], C0[c][mod1(j + 1, end)]) for j in eachindex(C0[c]) if onoutline((C0[c][j] + C0[c][mod1(j + 1, end)]) / 2)],
                 [(v, v) for v in C0[c] if onoutline(v)]) for c in 1:nC]
    function owner(s)                                        # the facet that covers the target point s on the screen
        best, bc = Inf, 0
        for c in 1:nC
            dd = polydist(bigC[c], Minv(c, s)); dd < best - 1e-12 && (best = dd; bc = c)
        end
        bc
    end
    # ── the outline points: targets on the square, each with its facet; crease ends where the covering facet changes ──
    recs = NamedTuple[]                                      # (s target, o2 start on the flat sheet, v final, c facet, k crease or 0)
    own = [owner(O2[i]) for i in 1:n0]
    for i in 1:n0
        a, b = O2[i], O2[mod1(i + 1, n0)]
        push!(recs, (; s = a, o2 = a, v = clamp_into(bigC[own[i]], Minv(own[i], a)), c = own[i], k = 0))
        m = max(1, ceil(Int, norm(b - a) / 0.01)); prev = own[i]; ulast = 0.0
        for j in 1:m                                          # scan the segment for changes of the covering facet
            u = j / m; cj = j == m ? own[mod1(i + 1, n0)] : owner(a + u * (b - a))
            cj == prev && continue
            lo, hi = ulast, u                                 # bisect where the facet changes
            for _ in 1:40 mid = (lo + hi) / 2; owner(a + mid * (b - a)) == prev ? (lo = mid) : (hi = mid) end
            sx = a + (lo + hi) / 2 * (b - a); vv = Minv(prev, sx)
            k = argmin(k -> crease_dist(d.creases[k], vv), 1:nc)
            pp, qq = collect.(d.creases[k][1:2]); dir = normalize(qq - pp)
            vc = pp + dot(vv - pp, dir) * dir               # on the crease
            e0 = cends[k][argmin([norm(e - sx) for e in cends[k]])]
            child = get(parent_crease, prev, 0) == k ? prev : cj    # the facet the crease folds
            push!(recs, (; s = sx, o2 = e0, v = vc, c = child, k))
            prev = cj; ulast = (lo + hi) / 2
        end
    end
    # the places on the flat sheet: a point whose facet is not the one its target lies on starts at the nearest place of its
    # facet's own original edge (the crease end beside it), so that it never crosses a crease on its way out
    recs = map(recs) do r
        r.k > 0 && return r
        best = Inf; o2 = r.o2
        for (a, b) in runs[r.c] x = nearest_on(a, b, r.s); dd = norm(x - r.s); dd < best && (best = dd; o2 = x) end
        merge(r, (; o2))
    end
    # A point right next to a crease end (the original crease end, or a rounded corner point) would be moved by a different
    # facet than the end itself and could be pushed across the crease: drop those, the end holds that stretch of the outline.
    xs = [r.s for r in recs if r.k > 0]
    recs = [r for r in recs if r.k > 0 || isempty(xs) || minimum(norm(r.s - x) for x in xs) > 0.015]
    n = length(recs); S = [r.s for r in recs]; cur = [r.v for r in recs]; O2s = [r.o2 for r in recs]
    cdir = [r.k > 0 ? (pp = collect(d.creases[r.k][1]); normalize(collect(d.creases[r.k][2]) - pp)) : [0.0, 0.0] for r in recs]
    cs = extended(d, R, 0.3)                                   # creases reaching the outline get longer, so they still cut the larger flaps
    # ── polish: fold the current sheet (with the corners welded, as the animation does), see where each outline point lands,
    # and move it in its own facet's frame by what is missing to land on the rounded square ──
    where(dk) = (C = cells(dk); Fc = faces(dk, 1.0; p); (C, Fc))
    worst = 0.0
    for it in 1:iters
        dk = merge(d, (; warp = w -> (undup(cur), cs), warpt = t -> 1.0)); PLANS[dk] = p
        C, Fc = where(dk)
        maps = [affine(C[c], [q[1:2] for q in Fc[c]]) for c in eachindex(C)]
        cmap = [findfirst(P -> inside(P, centroid(C0[c])) || inpoly(P, centroid(C0[c])), C) for c in 1:nC]    # this pass's cell of each facet
        err = 0.0
        cur = map(1:n) do i
            v = cur[i]; hits = [(c, j) for c in eachindex(C) for j in eachindex(C[c]) if norm(C[c][j] - v) < 1e-6]
            isempty(hits) && return v
            s = Fc[hits[1][1]][hits[1][2]][1:2]
            if recs[i].k > 0       # a crease end slides along its crease to where the crease's hinge meets the square
                err = max(err, abs(sdf_sq(s, R)))
                Lm = sum(maps[c][1] for (c, _) in hits) / length(hits); g = sdf_grad(s, R); gl = dot(g, Lm * cdir[i])
                abs(gl) < 1e-3 ? v : v + clamp(-sdf_sq(s, R) / gl, -0.05, 0.05) * cdir[i]
            else                   # any other point moves in its own facet's frame and stays in its facet's region
                err = max(err, norm(S[i] - s))
                c = cmap[recs[i].c]; c === nothing && return v
                clamp_into(bigC[recs[i].c], v + maps[c][1] \ (S[i] - s))
            end
        end
        worst = err
        quiet || (println("square fix, pass ", it, ": largest outline error before the pass ", round(err * 1000; digits = 2), " thousandths of the sheet"); flush(stdout))
    end
    # where the points land now: the crease ends' places on the square are where their hinges meet it
    dk = merge(d, (; warp = w -> (undup(cur), cs), warpt = t -> 1.0)); PLANS[dk] = p
    C, Fc = where(dk); lasterr = Tuple{Float64,Int}[]
    for i in 1:n
        hits = [(c, j) for c in eachindex(C) for j in eachindex(C[c]) if norm(C[c][j] - cur[i]) < 1e-6]
        isempty(hits) && (push!(lasterr, (Inf, i)); continue)
        s = Fc[hits[1][1]][hits[1][2]][1:2]
        recs[i].k > 0 && (S[i] = s)
        push!(lasterr, (recs[i].k > 0 ? abs(sdf_sq(s, R)) : norm(S[i] - s), i))
    end
    worst = maximum(first.(lasterr))
    # check: no outline point ends on the other side of a crease along its path (the creases extended)
    crossings = count(1:n) do i
        recs[i].k == 0 && any(k -> seg_cross(O2s[i], cur[i], collect.(cs[k][1:2])...), 1:nc)
    end
    quiet || (println("square fix: outline points crossing a crease ", crossings, "; outline points ", n, " (", count(r -> r.k > 0, recs), " crease ends)"); flush(stdout))
    # ── weights during the fold ──
    δ = [cur[i] - O2s[i] for i in 1:n]
    gk = [get(parent_crease, r.c, 0) for r in recs]                    # the crease that folds each point's flap (0: the centre facet)
    M1 = facemaps(1.0)                                         # where the base fold puts each point's final place: its place to settle on
    Sfin = [M1[recs[i].c][1] * cur[i] + M1[recs[i].c][2] for i in 1:n]
    sfloor = [max(1e-9, sdf_sq(Sfin[i], R)) for i in 1:n]
    treecr = vcat(p[2]...)
    farside = get(d.card, :farside, false); keep = get(d.card, :keep, false)
    function stay(x, x0)                                       # x0: the outline point on the flat sheet; x: where the weights put it. On the other side of a crease from x0 → onto the crease (within the crease's length, as the crossing check)
        for k in 1:nc
            pp, qq = collect.(cs[k][1:2]); e = qq - pp; L2 = dot(e, e)
            u0 = dot(x0 - pp, e) / L2; 0 <= u0 <= 1 || continue
            c0 = round(cr(e, x0 - pp); digits = 9); c0 == 0 && continue
            u = dot(x - pp, e) / L2; 0 <= u <= 1 || continue
            sign(round(cr(e, x - pp); digits = 9)) * sign(c0) < 0 && (x = pp + u * e)
        end
        x
    end
    function weights(t; sv = [0.0, 0.0])                       # sv: how far the centring has moved the piece at t (the square is where it is seen)
        th = [k in treecr ? crease_theta(d, p, k, t) : nothing for k in 1:nc]
        gt = [th[k] === nothing ? 1.0 : (farside ? gate_both(th[k]...) : gate(th[k]...)) for k in 1:nc]
        FM = facemaps(t)
        map(1:n) do i
            gk[i] == 0 && return (0.0, 0.0)
            g = gt[gk[i]]; norm(δ[i]) < 1e-9 && return (g, g)
            L, b = FM[recs[i].c]; Lδ = L * δ[i]; base = L * O2s[i] + b + sv
            w = 0.0
            if g > 0
                e = clamp(dot(Sfin[i] - base, Lδ) / dot(Lδ, Lδ), 0, 1)     # as near to its place on the square as the fold allows
                e = e + (1 - e) * smoothstep(0.25, 0.02, det(L))            # a flap that is edge-on (or folded over): full
                w = g * e
            end
            out(x) = sdf_sq(base + x * Lδ, R) > sfloor[i]                   # past the square
            if out(w) && !out(0.0)                                           # the extension is too much: as much as fits
                lo, hi = 0.0, w
                for _ in 1:30 mid = (lo + hi) / 2; out(mid) ? (hi = mid) : (lo = mid) end
                w = lo
            end
            ex = (0.0, 0.0)
            if out(w) && det(L) > (keep ? 0.0 : 0.05)                         # the fold itself swings the point past the square: put it on the square, wherever that is
                θg = th[gk[i]] === nothing ? 0.0 : abs(th[gk[i]][1])         # (less and less the more the flap is folded over: the parcel stays as it is)
                sg = smoothstep(120.0, 85.0, θg)
                keep && (sg *= smoothstep(0.05, 0.15, det(L)))               # keep: the trim comes in smoothly as the flap leaves edge-on (a hard switch moved a corner by 0.03 in one frame)
                if sg > 0
                    q = base + w * Lδ; q2 = q - (sdf_sq(q, R) - sfloor[i]) * sdf_grad(q, R)
                    v2 = L \ (q2 - sv - b); ex = Tuple(sg * (v2 - (O2s[i] + w * δ[i])))
                end
            end
            if keep && gk[i] != 0           # keep the point on its own side of every crease (the creases extended), as the outline starts
                x0 = O2s[i] .+ w .* δ[i]; x = stay(x0 .+ collect(ex), O2s[i]); ex = Tuple(x .- x0)
            end
            (w, w, ex[1], ex[2])
        end
    end
    function pos(w)                                          # every outline point at weights w (a number, or one tuple per point)
        ws = w isa Number ? fill((Float64(w), Float64(w), 0.0, 0.0), n) : w
        [O2s[i] .+ [ws[i][1] * δ[i][1] + (length(ws[i]) > 2 ? ws[i][3] : 0.0), ws[i][2] * δ[i][2] + (length(ws[i]) > 2 ? ws[i][4] : 0.0)] for i in 1:n]
    end
    warp(w) = (undup(pos(w)), cs)
    memo = Dict{Float64,Any}()
    warpt(t) = get!(() -> weights(t), memo, Float64(t))
    # how far the flat sheet is from the square: per side, the largest step outward, in % of the side
    dev = (left = -minimum(v[1] for v in cur) * 100, right = (maximum(v[1] for v in cur) - 1) * 100,
           bottom = -minimum(v[2] for v in cur) * 100, top = (maximum(v[2] for v in cur) - 1) * 100)
    merge(d, (; warp, warpt, dev, fixinfo = (; weights, lasterr, pos, O2 = O2s, cur, cs, recs, crossings, worst, n, isend = [r.k for r in recs])))
end
