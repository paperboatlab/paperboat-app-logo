# Pictures a note shows under a cell and Julix as a figure, without ImageMagick: `sheet` and `draw` make an SVG drawing,
# `picture` a PNG of what `render` returns. `write(path, picture(img))` saves one as a file.
module Pictures
using ..Render: GRAIN, pixels
using ..Render.Fold: PAPER, cfaces, cr, geom, rgbs, svg, tree
using Zlib_jll: libz

struct Drawing; svg::String; width::Int; end
Base.show(io::IO, ::MIME"image/svg+xml", d::Drawing) = print(io, d.svg)
Base.show(io::IO, ::Drawing) = print(io, "a drawing")

struct Picture; png::Vector{UInt8}; end
Base.show(io::IO, ::MIME"image/png", p::Picture) = write(io, p.png)
Base.show(io::IO, ::Picture) = print(io, "a picture")
Base.write(path::AbstractString, p::Picture) = write(path, p.png)

# ── drawings: the same tile and the same scale as `svg` in fold.jl ──
const SIDE = 260
at(v) = (SIDE / 2 + 0.62SIDE * (v[1] - 0.5), SIDE / 2 - 0.62SIDE * (v[2] - 0.5))
xy(v) = join(round.(at(v), digits = 2), ",")
centre(P) = (w = [cr(P[i], P[mod1(i + 1, end)]) for i in eachindex(P)];              # a polygon's centre of area
    sum(w[i] * (P[i] + P[mod1(i + 1, end)]) for i in eachindex(P)) / 3sum(w))
label(v, s) = ((x, y) = at(v); "<circle cx='$x' cy='$y' r='9' fill='#fff' stroke='#555' stroke-width='0.8'/>" *
    "<text x='$x' y='$(y + 4)' text-anchor='middle' font-family='system-ui,sans-serif' font-size='11' fill='#333'>$s</text>")
colours(d) = replace(join(d.bg), "#" => "")                     # names the gradient: two tiles in one file keep their own

"""The folded paper at the moment `t`, or with its facets' corners `F`, one tone per facet. `yaw` and `pitch` turn it."""
draw(d, t::Real; o...) = draw(cfaces(d, t), d; o...)
draw(F, d; yaw = 0, pitch = 0) = Drawing(svg(F, d.bg; yaw, pitch, size = SIDE, id = colours(d)), SIDE)

"""The flat sheet: its creases with their numbers (lifting ones solid, dropping ones dashed), its facets with
theirs. The centre facet is white."""
function sheet(d; creases = true, facets = false)
    io = IOBuffer(); s = SIDE; id = colours(d)
    print(io, """<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 $s $s' width='$s' height='$s'>
    <defs><linearGradient id='b$id' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='$(d.bg[1])'/><stop offset='1' stop-color='$(d.bg[2])'/></linearGradient></defs>
    <rect x='$(s * .04)' y='$(s * .04)' width='$(s * .92)' height='$(s * .92)' rx='$(s * .22)' fill='url(#b$id)'/>
    """)
    C, _, root = tree(d)
    for (i, P) in enumerate(facets ? C : [geom(d)[1]])
        fill = !facets || i == root ? "#ffffff" : rgbs(PAPER .- 14 * mod(i, 3))
        print(io, "<polygon points='", join(xy.(P), " "), "' fill='$fill' stroke='#8a8a8a' stroke-width='$(facets ? 1 : 0.6)'/>\n")
    end
    if creases
        for (p, q, α) in d.creases
            (x1, y1), (x2, y2) = at(p), at(q)
            print(io, "<line x1='$x1' y1='$y1' x2='$x2' y2='$y2' stroke='$(d.bg[2])' stroke-width='2.4'$(α < 0 ? " stroke-dasharray='7 4'" : "")/>\n")
        end
        foreach(k -> print(io, label((collect(d.creases[k][1]) + collect(d.creases[k][2])) / 2, k)), eachindex(d.creases))
    end
    facets && for (i, P) in enumerate(C)
        (x, y) = at(centre(P))
        print(io, "<text x='$x' y='$(y + 5)' text-anchor='middle' font-family='system-ui,sans-serif' font-size='15' font-weight='600' fill='#333'>$i</text>\n")
    end
    print(io, "</svg>"); Drawing(String(take!(io)), s)
end

# side by side: [a b]
function Base.hcat(ds::Drawing...)
    gap = 12; w = sum(d.width for d in ds) + gap * (length(ds) - 1); x = 0
    io = IOBuffer(); print(io, "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 $w $SIDE' width='$w' height='$SIDE'>\n")
    for d in ds
        println(io, replace(d.svg, "<svg " => "<svg x='$x' y='0' "; count = 1)); x += d.width + gap
    end
    print(io, "</svg>"); Drawing(String(take!(io)), w)
end

# ── PNG: a signature and three chunks, the rows packed by zlib, which comes with Julia ──
"""The array `render` returns as a picture, with the grain of the icons and, for a card stock icon, `curve`: its tone (`tone(design)`)."""
picture(img; grain = GRAIN, o...) = Picture(png(pixels(img; grain, o...), size(img, 2)))
function png(rgba, w)
    rows = reduce(vcat, [[0x00; r] for r in Iterators.partition(rgba, 4w)])              # 0: the row is not filtered
    packed = Vector{UInt8}(undef, length(rows) + length(rows) ÷ 1000 + 64); n = Ref{Culong}(length(packed))
    status = ccall((:compress, libz), Cint, (Ptr{UInt8}, Ref{Culong}, Ptr{UInt8}, Culong), packed, n, rows, length(rows))
    status == 0 || error("zlib could not pack the picture ($status)")
    be(x) = reinterpret(UInt8, [hton(UInt32(x))])
    function chunk(name, data)
        body = [codeunits(name); data]
        [be(length(data)); body; be(ccall((:crc32, libz), Culong, (Culong, Ptr{UInt8}, Cuint), 0, body, length(body)))]
    end
    h = length(rgba) ÷ 4w
    [b"\x89PNG\r\n\x1a\n"; chunk("IHDR", [be(w); be(h); 0x08; 0x06; 0x00; 0x00; 0x00]); chunk("IDAT", packed[1:n[]]); chunk("IEND", UInt8[])]   # 8 bits, RGBA
end
end
