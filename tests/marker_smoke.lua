local mocks = dofile("tests/ui_mocks.lua")
local live_data
local mod = {
    get_unit_data = function() return live_data end,
    get_enable_nameplates = function() return true end,
    get_max_distance = function() return 100 end,
    marker_refs = {},
    active_markers = {},
    enabled = true,
    io_dofile = function(_, path)
        return dofile("scripts/mods/BallHammer/" .. path:match("([^/]+)$") .. ".lua")
    end,
}
math.clamp = math.clamp or function(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end
table.clone = table.clone or function(value)
    local copy = {}
    for key, item in pairs(value) do copy[key] = item end
    return copy
end

get_mod = function() return mod end
package.preload["scripts/managers/ui/ui_widget"] = function()
    return { create_definition = function(passes) return passes end }
end
package.preload["scripts/managers/ui/ui_font_settings"] = function()
    return { nameplates = { font_type = "unused" } }
end

local template = dofile("scripts/mods/BallHammer/BallHammerMarker.lua")
assert(template.check_line_of_sight, "priority ESP should request Darktide's native visibility raycast")
assert(template.unit_node == "j_head", "priority visibility should raycast to the head instead of the floor")
local definition = template.create_widget_defintion(template, "pivot")
local styles = mocks.styles(definition)
assert(styles.top and styles.bottom and styles.left and styles.right, "Black Balls 3 style needs a four-line box")
assert(styles.health_bg and styles.health_fill, "priority ESP should include a health bar")
assert(styles.name.font_type == "mono_tide_regular", "Black Balls 3 style needs a compact monospace label")
assert(styles.name.font_size == 13 and styles.flag.font_size == 11,
    "names and flags should remain readable over the game")
assert(styles.name.drop_shadow and styles.flag.drop_shadow,
    "ESP text should keep its shadow without drawing a second text pass")
assert(styles.top.color[2] == 255 and styles.top.color[3] == 158 and styles.top.color[4] == 181,
    "Black Balls 3 accent should be #ff9eb5")

local unit = {}
local marker = {
    unit = unit,
    data = { name = "Ritualist", flag = "SPECIAL", color = { 255, 255, 80, 80 } },
    draw = true,
    base_height = 1.8,
}
local widget = {
    content = { name = "ESP", flag = "", distance = 90 },
    style = styles,
    offset = { 100, 200 },
}
marker.widget = widget

template.on_enter(widget, marker, template)

assert(widget.content.name == "Ritualist" and widget.content.flag == "SPECIAL",
    "name and category flag should render separately")
assert(widget.style.top.color[3] == 80 and widget.style.name.text_color[3] == 80,
    "priority markers should use their breed category color")
assert(mod.marker_refs[unit] == marker, "marker should register its unit reference")
local replacement = { unit = unit, data = marker.data, draw = true, base_height = 1.8, widget = widget }
mod.active_markers[unit] = true
template.on_enter(widget, replacement, template)
template.on_exit(nil, marker)
assert(mod.marker_refs[unit] == replacement and mod.active_markers[unit],
    "an old priority marker exit must not clear a newer replacement")
marker = replacement
live_data = { name = "Ritualist", flag = "SPECIAL", color = { 255, 255, 80, 80 } }

local vector = {}
vector.__index = vector
vector.__add = function(a, b)
    return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, vector)
end
Vector3 = setmetatable({
    to_elements = function(value) return value.x, value.y, value.z end,
}, {
    __call = function(_, x, y, z) return setmetatable({ x = x, y = y, z = z }, vector) end,
})
HEALTH_ALIVE = { [unit] = true }
local nodes = {
    j_head = Vector3(3, 0, 1),
    j_hips = Vector3(0, 0, 0.7),
    j_spine = Vector3(1, 0, 0.8),
    j_leftfoot = Vector3(-1, 0, 0),
    j_rightfoot = Vector3(1, 0, 0),
}
Unit = {
    has_node = function(_, name) return nodes[name] ~= nil end,
    node = function(_, name) return name end,
    world_position = function(_, node) return node == 1 and Vector3(0, 0, 0) or nodes[node] end,
}
ScriptUnit = {
    has_extension = function(_, system)
        if system == "health_system" then
            return { current_health_percent = function() return 0.5 end }
        end
        return nil
    end,
}
local projected_top_y = 200
local parent = {
    _get_camera = function() return {} end,
    _convert_world_to_screen_position = function(_, _, position)
        return 100 + position.x * 10, projected_top_y - position.z * 50
    end,
    _get_screen_offset = function() return 0, 0 end,
}
template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, marker)
assert(widget.content.name == "Ritualist 90m", "distance should stay with the name above the box")
live_data.threat_text = "DODGE 0.2"
template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, marker)
assert(widget.content.flag == "DODGE 0.2",
    "threat markers should use live unit data instead of the creation snapshot")
live_data.threat_text = nil
template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, marker)
assert(widget.content.flag == "SPECIAL", "category flag should return after a threat clears")
assert(widget.style.top.size[1] == 46,
    "priority boxes should use projected bone extents instead of inferred humanoid width")
assert(widget.style.health_bg.size[1] == 46 and widget.style.health_fill.size[1] == 23,
    "special health bar should track the bounded box width and current health")
assert(math.abs(widget.style.health_fill.offset[1] - widget.style.left.offset[1] - 11.5) < 0.001,
    "special health should drain from right to left")
assert(widget.style.top.offset[1] == (widget.style.left.offset[1] + widget.style.right.offset[1]) * 0.5 and
    widget.style.bottom.offset[1] == widget.style.top.offset[1],
    "horizontal box lines should span between the projected side lines")
local flag_left = widget.style.flag.offset[1] - widget.style.flag.size[1] * 0.5
assert(widget.style.name.offset[1] == widget.style.top.offset[1] and
    widget.style.name.offset[2] < widget.style.top.offset[2],
    "name should stay centered above the box")
assert(math.abs(flag_left - widget.style.right.offset[1] - 4) < 0.001 and
    math.abs(widget.style.flag.offset[2] - widget.style.top.offset[2] - 10) < 0.001,
    "flag should stay beside the box's upper-right edge")
do
    local rects, texts = mocks.draw(widget)
    assert(#rects == 6 and #texts == 2, "a priority box should draw six rects and two texts")
    assert(texts[1].text == "Ritualist 90m" and texts[1].shadow and texts[2].text == "SPECIAL",
        "the drawn texts should be the shadowed name and flag")
    local top, left = rects[1], rects[3]
    assert(math.abs(top.x - (100 + widget.style.left.offset[1])) < 0.001
        and top.width == 46 and top.height == 1
        and math.abs(left.y - (200 + widget.style.top.offset[2])) < 0.001,
        "the drawn box should start at the marker's screen position plus its styled offset")
    for i = 1, #rects do
        assert(rects[i].layer < texts[1].layer and rects[i].layer < 10,
            "every marker should share fixed layers instead of its distance-sorted one")
    end
    widget.content.flag = ""
    widget.style.health_fill.size[1] = 0
    rects, texts = mocks.draw(widget)
    assert(#rects == 5 and #texts == 1, "empty text and zero-sized bars should not be drawn")
    template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, marker)
end
marker.raycast_initialized = true
marker.raycast_result = false
template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, marker)
assert(widget.style.top.color[2] == 255 and widget.style.top.color[3] == 255 and
    widget.style.top.color[4] == 255 and widget.style.name.text_color[3] == 255 and
    widget.style.flag.text_color[4] == 255,
    "visible priority ESP should render white")
marker.raycast_result = true
projected_top_y = 220
template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, marker)
flag_left = widget.style.flag.offset[1] - widget.style.flag.size[1] * 0.5
assert(math.abs(flag_left - widget.style.right.offset[1] - 4) < 0.001 and
    widget.style.name.offset[1] == widget.style.top.offset[1],
    "walking around an enemy should not move labels away from their box anchors")
assert(widget.style.top.color[1] == 64 and widget.style.name.text_color[1] == 64
    and widget.style.flag.text_color[1] == 64,
    "all marker elements should fade with distance")
assert(widget.style.top.color[2] == 255 and widget.style.top.color[3] == 80 and
    widget.style.top.color[4] == 80,
    "occluded priority ESP should restore its category color")

live_data = nil
local invalid_marker = { unit = unit, widget = widget, data = nil, draw = true, base_height = 1.8 }
template.on_enter(widget, invalid_marker)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, invalid_marker)
assert(invalid_marker.remove and not widget.visible,
    "priority markers should remove themselves instead of rendering stale data")

HEALTH_ALIVE = nil
invalid_marker.remove = false
template.update_function(parent, { scale = 1, inverse_scale = 1 }, widget, invalid_marker)
assert(invalid_marker.remove,
    "priority markers should fail closed when the lifecycle table is unavailable")
print("BallHammer marker smoke: ok")
