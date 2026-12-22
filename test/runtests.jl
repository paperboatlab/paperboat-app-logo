# The checks the designs rely on. Run (from the repository's root): julia --project=. test/runtests.jl
# (or `julia --project=. -e 'using Pkg; Pkg.test()'`). A new design in DESIGNS is covered by every check.
using Test, LinearAlgebra
using PaperboatAppLogo
using PaperboatAppLogo.Pictures: libz
using PaperboatAppLogo.Render: pixels, curve15, tone_curve, frame_times, fold_start
using PaperboatAppLogo.Render: Fold
using PaperboatAppLogo.Render.Fold: PLANS, iscard, rounded_square, sdf_sq, CARD, EXAMPLES
const cards = filter(iscard, DESIGNS)                                       # the designs with the card stock finish (a `card` field)
const ABAR = appnamed("A with a bar")                                       # the old A: a crossbar, no `card`: a design as every design was before the finish
const every = [DESIGNS; EXAMPLES]

@testset "letters: unfold without the paper passing through itself" begin
    for d in every
        @test sum(overlaps(d, t, plan(d)) for t in 0:0.05:0.95) == 0
    end
end

# The finished design of a card stock icon: its outline at t = 1 and where the camera sees every outline point at any t.
function outline_screen(d, t)
    Fc = faces(d, t; p = PLANS[d]); C = cells(d); O = d.fixinfo.pos(d.warpt(t))
    map(O) do v
        hs = [Fc[c][j][1:2] for c in eachindex(C) for j in eachindex(C[c]) if norm(C[c][j] - v) < 1e-6]
        isempty(hs) ? [NaN, NaN] : sum(hs) / length(hs)
    end
end
function square_error(d)                                                    # the outline's largest distance from the rounded square: at its points, along its edges
    S = outline_screen(d, 1.0); n = length(S); R = CARD.radius
    all(s -> !any(isnan, s), S) || return (Inf, Inf)
    maximum(abs(sdf_sq(s, R)) for s in S), maximum(abs(sdf_sq(S[i] + f * (S[mod1(i + 1, n)] - S[i]), R)) for i in 1:n for f in 0:0.1:1)
end
function crossings_in_time(d; ts = 0:0.01:1)                                # outline points that pass to the other side of a crease on their way
    fi = d.fixinfo; O2, cs, n = fi.O2, fi.cs, fi.n; bad = 0
    function side(k, x)
        pp, qq = collect.(cs[k][1:2]); u = sum((x - pp) .* (qq - pp)) / sum((qq - pp) .^ 2)
        0 <= u <= 1 ? sign(round(Fold.cr(qq - pp, x - pp); digits = 9)) : 0.0
    end
    for t in ts
        O = fi.pos(d.warpt(t))
        bad += count(i -> fi.isend[i] == 0 && any(k -> side(k, O2[i]) * side(k, O[i]) < 0, eachindex(cs)), 1:n)
    end
    bad
end

@testset "centring: one axis, smooth, ends on the design" begin
    for d in every
        ax, off = centring(d.name, t -> faces(d, t))
        @test abs(off(1.0)) < 1e-12
        @test maximum(abs.(diff([off(t) for t in 0:0.01:1]))) < 0.02
    end
    @test centring("A with a bar", t -> faces(ABAR, t))[1] == 2           # the old A moves vertically
    @test centring("Julix", t -> faces(DESIGNS[2], t))[1] == 1            # the J horizontally
    @test abs(centring("Articula", t -> faces(DESIGNS[3], t))[2](0.0)) < 0.01   # the new A's parcel is centred already
end

@testset "ray tracer: a small render of every icon" begin
    for d in every
        img = render(d, 1.0; px = 32, spp = 4)
        @test size(img) == (iscard(d) ? 8 : 5, 32, 32)                      # card stock: paper and tile kept apart (channels 1-3 and 6-8)
        @test img[4, 1, 1] == 0                                           # beyond the tile's rounded corner
        @test img[4, 16, 16] == 1                                         # the tile's middle is covered
        @test any(>(0.5), img[5, :, :])                                   # paper lies on the tile
        @test all(0 .<= img[1:3, :, :] .<= 1.3)                           # linear light, within what the tone step clips
        @test img == render(d, 1.0; px = 32, spp = 4)                     # the same seed gives the same picture
        @test maximum(abs.(render(d, 0.0; px = 32, spp = 4) .- img)) > 0.05   # t = 0, the parcel, is another picture
    end
end

@testset "card stock: the sheet, the tile, the tone" begin
    @test length(cards) == 4 && !iscard(ABAR)                               # the four icons have it; a design without `card` is folded and drawn as before
    @test length(rounded_square(ABAR)) == 44                                # radius 0.2, 10 segments a corner, as before
    @test all(length(rounded_square(d)) == 100 for d in cards)              # radius 0.15, 24 segments a corner
    @test size(render(ABAR, 1.0; px = 16, spp = 1)) == (5, 16, 16)          # and the five-channel picture, ambient 0.30, no tooth
    @test fold_start(ABAR) == 0 && frame_times(ABAR, 9) == collect(range(0, 1; length = 9))
    A = appnamed("Articula")                                                # its unfolding pictures start at t = 2/48, evenly to the icon
    @test fold_start(A) == 2 / 48 && frame_times(A, 9)[[1, 9]] == [2 / 48, 1.0] && all(≈(frame_times(A, 9)[k], 2 / 48 + (k - 1) * (1 - 2 / 48) / 8) for k in 1:9)
    @test all(fold_start(d) == 0 for d in cards if d.name != "Articula")
    for d in cards
        img = render(d, 1.0; px = 64, spp = 4)
        @test img[4, 2, 2] == 0 && img[4, 32, 6] == 1                       # the squircle's corner is empty, a point on its side is not
        @test all(img[6:8, 4, 32] .> 0) && all(img[6:8, 32, 32] .== 0)      # the tile's colour is kept apart: there is some beside the paper, none under it
        @test all(0 .<= [tone(d)(x) for x in 0:0.05:1] .<= 1)               # a tone curve maps display luminance to display luminance
    end
    @test tone(ABAR) === nothing && tone(A) === curve15                     # the A has no tone of its own: the +15 curve
    @test tone_curve()(0.37) ≈ curve15(0.37)                                # no argument: the +15 curve itself
end

@testset "card stock: the finished icon is an exact rounded square" begin
    for d in cards
        f = finished(d)
        @test finished(f) === f && finished(d) === f
        @test f.fixinfo.crossings == 0                                      # no outline point is put on the other side of a crease
        @test f.fixinfo.worst < 0.002
        @test all(<(0.002), square_error(f))                                # the outline at t = 1 is within 0.002 of the rounded square
        @test crossings_in_time(f) == 0
        @test sum(overlaps(f, t, plan(f)) for t in 0:0.05:0.95) == 0        # still no paper through paper, with the new outline and the eased turn
        @test plan(f) == plan(d) == plan(Fold.classic(d))                   # the plan is today's, found on today's sheet
    end
end

@testset "pictures: a PNG that holds the render's pixels" begin
    img = render(DESIGNS[2], 1.0; px = 24, spp = 2)
    png = repr(MIME"image/png"(), picture([img img]; grain = 0))
    @test png[1:8] == b"\x89PNG\r\n\x1a\n"
    number(i) = Int(ntoh(reinterpret(UInt32, png[i:i+3])[1]))
    chunks, i = Dict{String,Vector{UInt8}}(), 9
    while i < length(png)                                                 # length, name, data, checksum
        n = number(i); body = png[i+4:i+7+n]
        @test ccall((:crc32, libz), Culong, (Culong, Ptr{UInt8}, Cuint), 0, body, length(body)) == number(i + 8 + n)
        chunks[String(body[1:4])] = body[5:end]; i += 12 + n
    end
    @test (number(17), number(21)) == (48, 24)                            # two pictures side by side
    rows = zeros(UInt8, 24 * (1 + 4 * 48)); n = Ref{Culong}(length(rows))
    @test ccall((:uncompress, libz), Cint, (Ptr{UInt8}, Ref{Culong}, Ptr{UInt8}, Culong), rows, n, chunks["IDAT"], length(chunks["IDAT"])) == 0
    @test vec(reshape(rows, :, 24)[2:end, :]) == pixels([img img]; grain = 0)
    both = [sheet(DESIGNS[1]) draw(DESIGNS[2], 1.0)]
    @test startswith(repr(MIME"image/svg+xml"(), both), "<svg ") && both.width == 532
end

@testset "main.jl: from the creases to the files, small" begin
    root = normpath(joinpath(@__DIR__, "..")); folder = mktempdir()
    code = read(joinpath(root, "main.jl"), String)
    for (setting, value) in ("px" => "48", "spp" => "2", "frames" => "3", "folder" => repr(folder))
        @test count(Regex("^$setting *=", "m"), code) == 1
        code = replace(code, Regex("^$setting *=.*\$", "m") => "$setting = $value")
    end
    include_string(Module(), code, joinpath(root, "main.jl"))
    @test sort(readdir(folder)) == ["v-01.png", "v-02.png", "v-03.png", "v.html", "v.png"]
end

# Malachite runs a note's cells from top to bottom in the note's folder; a new Julia per note finds a cell that needs another note's
@testset "notes: every cell runs" begin
    root = normpath(joinpath(@__DIR__, ".."))
    notes = [joinpath(dir, f) for (dir, _, files) in walkdir(root) for f in files if endswith(f, ".md")]
    @test length(notes) >= 13
    for note in notes
        @test !occursin(r"^```\.?jl\b"m, read(note, String))                # a Julia block is fenced as julia: only then it is a cell
        cmd = `$(Base.julia_cmd()) --startup-file=no --project=$root $(joinpath(@__DIR__, "cells.jl")) $note`
        @test success(pipeline(addenv(cmd, "JULIA_LOAD_PATH" => "@:@stdlib"); stdout, stderr))
    end
end
