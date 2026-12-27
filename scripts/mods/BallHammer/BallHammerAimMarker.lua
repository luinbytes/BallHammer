local UIWidget = require("scripts/managers/ui/ui_widget")
local mod = get_mod("BallHammer")
local template = {}

template.name = "ballhammer_aim_marker"
template.size = { 1, 1 }
template.max_distance = 200
template.screen_clamp = false

local SEGMENTS = 32
local LAYER = 1
local COS, SIN = {}, {}
for i = 1, SEGMENTS + 1 do
    local angle = (i - 1) / SEGMENTS * math.pi * 2
    COS[i], SIN[i] = math.cos(angle), math.sin(angle)
end

-- Colour of `top` drawn over `bottom`, so stacked discs can be drawn as one layer.
local function blend(bottom, top)
    local a, b = top[1] / 255, bottom[1] / 255
    local alpha = a + b * (1 - a)
    if alpha <= 0 then return { 0, 0, 0, 0 } end
    local result = { alpha * 255 }
    for i = 2, 4 do result[i] = (top[i] * a + bottom[i] * b * (1 - a)) / alpha end
    return result
end

local function ring(gui, x, y, inner, outer, layer, color)
    local inner_from, outer_from
    for i = 1, SEGMENTS + 1 do
        local inner_to = Vector3(x + COS[i] * inner, 0, y + SIN[i] * inner)
        local outer_to = Vector3(x + COS[i] * outer, 0, y + SIN[i] * outer)
        if i > 1 then
            Gui.triangle(gui, inner_from, outer_from, outer_to, layer, color)
            Gui.triangle(gui, inner_from, outer_to, inner_to, layer, color)
        end
        inner_from, outer_from = inner_to, outer_to
    end
end

local function disc(gui, x, y, radius, layer, color)
    local center = Vector3(x, 0, y)
    local from = Vector3(x + radius, 0, y)
    for i = 2, SEGMENTS + 1 do
        local to = Vector3(x + COS[i] * radius, 0, y + SIN[i] * radius)
        Gui.triangle(gui, center, from, to, layer, color)
        from = to
    end
end

local function draw_circle(_, ui_renderer, _, content, position)
    local settings = ui_renderer.render_settings
    local fade = settings and settings.alpha_multiplier or 1
    local layer = (settings and settings.start_layer or 0) + LAYER
    local scale, gui = ui_renderer.scale, ui_renderer.gui
    local x, y = Vector3.to_elements(position)
    x, y = x * scale, y * scale
    local radius = content.diameter * 0.5 * scale
    local colors = content.colors
    local function color(value) return Color(value[1] * fade, value[2], value[3], value[4]) end
    local fill_radius = math.max(radius - 3 * scale, 2 * scale)
    disc(gui, x, y, fill_radius, layer, color(colors.fill))
    ring(gui, x, y, fill_radius, radius, layer, color(colors.ring))
    ring(gui, x, y, radius, radius + 5 * scale, layer, color(colors.glow))
    disc(gui, x, y, 2 * scale, layer + 1, color(colors.point))
end

template.create_widget_defintion = function(_, scenegraph_id)
    return UIWidget.create_definition({
        { pass_type = "logic", value_id = "draw", value = draw_circle },
    }, scenegraph_id)
end

template.on_enter = function(_, marker)
    mod.aim_marker_ref = marker
end

template.on_exit = function(_, marker)
    if mod.aim_marker_ref == marker then mod.aim_marker_ref = nil end
end

local function circle_colors(opacity, red, green, blue)
    local alpha = math.floor(255 * opacity / 100 + 0.5)
    local glow = { math.floor(alpha * 0.2), red, green, blue }
    local ring_color = blend(glow, { alpha, red, green, blue })
    return {
        opacity = opacity, red = red, green = green, blue = blue,
        glow = glow,
        ring = ring_color,
        fill = blend(ring_color, { math.floor(alpha * 0.25), 8, 10, 12 }),
        point = { alpha, 255, 255, 255 },
    }
end

template.update_function = function(_, ui_renderer, widget, marker)
    local target, _, radius = mod.get_aim_preview()
    local enabled, opacity, red, green, blue = mod.get_aim_marker_style()
    widget.visible = enabled and marker.draw and target ~= nil and radius ~= nil
    if not widget.visible then return end
    local content = widget.content
    content.diameter = math.max(radius * 2 / (ui_renderer and ui_renderer.scale or 1), 8)
    local colors = content.colors
    if not colors or colors.opacity ~= opacity or colors.red ~= red
        or colors.green ~= green or colors.blue ~= blue then
        content.colors = circle_colors(opacity, red, green, blue)
    end
end

return template
