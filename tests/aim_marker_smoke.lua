local preview = {}
local preview_radius = 42
local marker_enabled = true
local mod = {
    get_aim_preview = function() return preview, {}, preview_radius end,
    get_aim_marker_style = function() return marker_enabled, 40, 12, 34, 56 end,
}

get_mod = function() return mod end
package.preload["scripts/managers/ui/ui_widget"] = function()
    return { create_definition = function(passes) return passes end }
end
Vector3 = setmetatable({
    to_elements = function(value) return value[1], value[2], value[3] end,
}, { __call = function(_, x, y, z) return { x, y, z } end })
Color = function(alpha, red, green, blue) return { alpha, red, green, blue } end
local triangles = {}
Gui = { triangle = function(_, a, b, c, layer, color)
    triangles[#triangles + 1] = { points = { a, b, c }, layer = layer, color = color }
end }

local template = dofile("scripts/mods/BallHammer/BallHammerAimMarker.lua")
local definition = template.create_widget_defintion(template, "pivot")
assert(#definition == 1 and definition[1].pass_type == "logic",
    "the aim circle should draw in one pass")

local marker = { draw = true }
local widget = { style = {}, content = {} }
template.on_enter(widget, marker)
template.update_function(nil, { scale = 2 }, widget, marker)
assert(widget.visible and mod.aim_marker_ref == marker,
    "aim preview should render while a candidate exists")
assert(widget.content.diameter == preview_radius,
    "the ring diameter should be the acquisition diameter in unscaled units")

local renderer = { scale = 2, gui = {}, render_settings = { start_layer = 5, alpha_multiplier = 0.5 } }
definition[1].value(nil, renderer, nil, widget.content, Vector3(100, 50, 0), Vector3(1, 1, 0))
local ring_radius, farthest = false, 0
for _, triangle in ipairs(triangles) do
    for _, point in ipairs(triangle.points) do
        local radius = math.sqrt((point[1] - 200) ^ 2 + (point[3] - 100) ^ 2)
        if math.abs(radius - preview_radius) < 0.001 then ring_radius = true end
        farthest = math.max(farthest, radius)
    end
end
assert(ring_radius and math.abs(farthest - preview_radius - 10) < 0.001,
    "the ring should sit exactly on the acquisition radius with its glow just outside")
local fill, glow = triangles[1], triangles[#triangles - 32]
assert(glow.color[1] == 10 and glow.color[2] == 12 and glow.color[3] == 34 and glow.color[4] == 56,
    "the FOV circle should apply its opacity, RGB colour and the HUD fade")
assert(fill.layer == 6 and triangles[#triangles].layer == 7,
    "the centre point should draw over the filled circle")

marker_enabled = false
template.update_function(nil, nil, widget, marker)
assert(not widget.visible, "the FOV display master switch should hide only the marker")
marker_enabled = true
preview = nil
template.update_function(nil, nil, widget, marker)
assert(not widget.visible, "aim preview should hide when no candidate exists")
template.on_exit(widget, marker)
assert(mod.aim_marker_ref == nil, "aim preview should release stale HUD marker references")

print("BallHammer aim marker smoke: ok")
