# Every picture in the notes, made again by the code they describe. Nothing is drawn by hand.
# Run (from the repository's root): julia -t auto scripts/figures.jl → images/   (needs `magick`)
# icons.png, unfolding.png and sizes.png are the pictures of out/png put side by side, so render those first
# (src/render.jl) when a design or a setting has changed.
include(joinpath(@__DIR__, "..", "src", "PaperboatAppLogo.jl"))
using .PaperboatAppLogo
using .PaperboatAppLogo.Render: AMB_CARD, GRAIN, REACH, ROLL, PNG, save, tone
using .PaperboatAppLogo.Render.Fold: EXAMPLES, PLANS

const IMAGES = normpath(joinpath(@__DIR__, "..", "images"))
const J = appnamed("Julix")
const V = (name = "V", bg = ("#e9c46a", "#b5832a"), creases = [
    ((0.12, 1.0), (0.5, 0.0), 34),
    ((0.5, 0.0), (0.88, 1.0), 34)])

# ── drawings ──
row(file, drawings...) = (write(joinpath(IMAGES, file), hcat(drawings...).svg * "\n"); println("wrote images/", file))
tilted = (yaw = -32, pitch = 28)                              # the preview's three-quarter view

# ── rendered pictures side by side ──
joined(file, args...) = (run(`magick $(reduce(vcat, args)) -strip $(joinpath(IMAGES, file))`); println("wrote images/", file))
function rendered(f, n)                                            # n pictures made by f(k, path) in a temporary folder
    dir = mktempdir(); paths = [joinpath(dir, "$k.png") for k in 1:n]
    foreach(k -> f(k, paths[k]), 1:n); paths
end
apart(gap) = ["-background", "none", "-gravity", "center", "-bordercolor", "none", "-border", "$(gap)x$gap"]

function drawings()
    row("geometry.svg", sheet(J; creases = false), sheet(J), sheet(J; facets = true, creases = false))
    row("creases.svg", sheet.([DESIGNS; EXAMPLES])...)
    row("facets.svg", sheet(appnamed("A with a bar"); facets = true))
    bent(a, b) = merge(J, (creases = [(J.creases[1][1:2]..., a), (J.creases[2][1:2]..., b)],))     # J, at other angles
    row("folding.svg", [draw(faces(bent(a, b), 1.0; p = plan(J)), J; tilted...) for (a, b) in ((0, 0), (-26, 0), (-26, 26))]...)
    row("flat.svg", draw.(DESIGNS, 1.0)...)
end

const PX, SPP = 384, 96
off = (amb = 0.0, reach = 0.0, roll = 0.0, shadows = false)          # every part of the light off but the direct one
function light()
    steps = [merge(off, (lrad = 0.0,)), merge(off, (lrad = 0.0, shadows = true)), merge(off, (shadows = true,)),
             merge(off, (shadows = true, amb = AMB_CARD)), merge(off, (shadows = true, amb = AMB_CARD, reach = REACH)), (;)]
    S = appnamed("Simplicial")
    for (file, d, t) in (("light.png", J, 1.0), ("shadows.png", S, 0.5))
        p = rendered((k, path) -> save(render(d, t; px = PX, spp = SPP, steps[k]...), path; grain = 0, curve = tone(d)), length(steps))
        joined(file, "(", p[1:3], "+append", ")", "(", p[4:6], "+append", ")", "-append")
    end
    every = merge(S, (name = "every crease to the front",)); PLANS[every] = ([1.0, 1.0, 1.0], plan(S)[2])
    p = rendered((k, path) -> save(render((every, S)[k], 0.2; px = PX, spp = SPP), path; curve = tone(S)), 2)
    joined("sides.png", p, "+append")
    p = rendered((k, path) -> save(render(J, 1.0; px = 1024, spp = 64, roll = (0.0, ROLL)[k]), path; grain = 0, curve = tone(J)), 2)
    joined("roll.png", p, "-crop", "384x384+480+320", "+repage", apart(4), "+append")
end
function output()
    p = rendered((k, path) -> save(render(J, 1.0; px = 128, spp = (1, 4, 16, 96)[k]), path; grain = 0, curve = tone(J)), 4)
    joined("samples.png", p, "-filter", "point", "-resize", "256x256", "+append")
    img = render(J, 1.0; px = 512, spp = SPP)
    p = rendered((k, path) -> save(img, path; grain = (0.0, GRAIN)[k], curve = tone(J)), 2)
    joined("grain.png", p, "-crop", "192x192+226+160", "+repage", "-filter", "point", "-resize", "384x384", apart(4), "+append")
end

png(name) = joinpath(PNG, lowercase(name) * ".png")
function sets()                                                     # from out/png: every app together
    joined("icons.png", [png(d.name) for d in DESIGNS], "-resize", "256x256", "+append")
    strip(files) = ["(", files..., "+append", ")"]
    joined("unfolding.png", reduce(vcat, [strip([png("$(d.name)-0$k") for k in 1:9]) for d in DESIGNS]), "-append", "-resize", "1152x")
    joined("julix-unfolding.png", [png("julix-0$k") for k in 1:9], "-resize", "128x128", "+append")
    sizes = reduce(vcat, [["(", png("Julix"), "-resize", "$(s)x$s", ")"] for s in (256, 128, 64, 32, 16)])
    band(colour) = ["(", sizes..., "-background", colour, "-gravity", "center", "-bordercolor", colour, "-border", "12x12", "-alpha", "remove", "+append", ")"]
    joined("sizes.png", band("#f1f0ed"), band("#1c1c1e"), "+append")
end
function example()                                                  # the V of the last chapter
    save(render(V, 1.0; px = 512, spp = SPP), joinpath(IMAGES, "v.png")); println("wrote images/v.png")
    p = rendered((k, path) -> save(render(V, (k - 1) / 8; px = 384, spp = 32), path), 9)
    joined("v-unfolding.png", p, "-resize", "128x128", "+append")
end

if abspath(PROGRAM_FILE) == @__FILE__
    mkpath(IMAGES)
    drawings(); light(); output(); sets(); example()
end
