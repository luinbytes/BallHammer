local mocks = dofile("tests/ui_mocks.lua")
math.clamp = math.clamp or function(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end
table.clear = table.clear or function(value) for key in pairs(value) do value[key] = nil end end
table.clone = table.clone or function(value)
    local copy = {}
    for key, item in pairs(value) do copy[key] = item end
    return copy
end

local vector = {}
vector.__index = vector
Vector3 = setmetatable({
    to_elements = function(value) return value.x, value.y, value.z end,
}, {
    __call = function(_, x, y, z) return setmetatable({ x = x, y = y, z = z }, vector) end,
})
RESOLUTION_LOOKUP = { width = 1000, height = 600 }

local horde_distance = 100
local ui_motion = true
local mod = {
    enabled = true,
    horde_marker_refs = {},
    horde_active_markers = {},
    horde_unit_data = {},
    get_enable_horde_esp = function() return true end,
    get_horde_distance = function() return horde_distance end,
    get_ui_motion_enabled = function() return ui_motion end,
    get_aim_location = function() return "head" end,
    io_dofile = function(_, path)
        local file = path:match("([^/]+)$")
        return dofile("scripts/mods/BallHammer/" .. file .. ".lua")
    end,
}
get_mod = function() return mod end
package.preload["scripts/managers/ui/ui_widget"] = function()
    return { create_definition = function(passes) return passes end }
end

local units = {}
local position_reads = 0
Unit = {
    has_node = function(unit, name) return units[unit].nodes[name] ~= nil end,
    node = function(_, name) return name end,
    world_position = function(unit, node)
        position_reads = position_reads + 1
        return node == 1 and units[unit].body or units[unit].nodes[node]
    end,
}
local parent = {
    _get_camera = function() return {} end,
    _get_screen_offset = function() return 0, 0 end,
    _convert_world_to_screen_position = function(_, _, position)
        return position.screen_x, 300 - position.z * 50
    end,
}

local template = dofile("scripts/mods/BallHammer/BallHammerHordeMarker.lua")
assert(not template.check_line_of_sight,
    "horde ESP should not spend one native visibility raycast per grunt")
local function widget_at(x)
    local definition = template.create_widget_defintion(template, "pivot")
    local styles = mocks.styles(definition)
    assert(not styles.health_bg and not styles.health_fill,
        "grunt horde ESP should not draw per-enemy health bars")
    return { content = { distance = 20 }, style = styles, offset = { x, 300 } }
end

-- The game projects the marker's own bone into the widget offset every frame.
local function move_on_screen(marker, screen_x)
    for _, position in pairs(units[marker.unit].nodes) do position.screen_x = screen_x end
    marker.widget.offset[1] = screen_x
end

local markers = {}
HEALTH_ALIVE = {}
for i = 1, 4 do
    local unit = {}
    local screen_x = i == 4 and -20 or 100 + i * 30
    units[unit] = {
        body = { x = i - 1, y = 0, z = 0, screen_x = screen_x },
        nodes = {
            j_head = { x = i - 1, y = 0, z = 1.8, screen_x = screen_x },
            j_spine = { x = i - 1, y = 0, z = 1, screen_x = screen_x },
            j_leftfoot = { x = i - 1, y = 0, z = 0, screen_x = screen_x - 8 },
            j_rightfoot = { x = i - 1, y = 0, z = 0, screen_x = screen_x + 8 },
            j_leftarm = { x = i - 1, y = 0, z = 1.4, screen_x = screen_x - 4 },
            j_leftforearm = { x = i - 1, y = 0, z = 1.2, screen_x = screen_x - 6 },
            j_rightarm = { x = i - 1, y = 0, z = 1.4, screen_x = screen_x + 4 },
            j_rightforearm = { x = i - 1, y = 0, z = 1.2, screen_x = screen_x + 6 },
        },
    }
    mod.horde_unit_data[unit] = {
        name = "Enemy",
        color = { 255, 255, 158, 181 },
        base_height = 1.8,
    }
    HEALTH_ALIVE[unit] = true
    local marker = { id = i, unit = unit, widget = widget_at(screen_x), draw = i ~= 4 }
    markers[i] = marker
    template.on_enter(marker.widget, marker)
end

local replacement = {
    id = markers[1].id,
    unit = markers[1].unit,
    widget = markers[1].widget,
    draw = true,
}
mod.horde_active_markers[replacement.unit] = true
template.on_enter(replacement.widget, replacement)
template.on_exit(nil, markers[1])
assert(mod.horde_marker_refs[replacement.unit] == replacement
    and mod.horde_active_markers[replacement.unit],
    "an old horde marker exit must not clear a newer replacement")
markers[1] = replacement

markers[4].widget.content.distance = 200
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 0.65)
assert(markers[1].widget.content.label == "Horde x3",
    "horde counts must exclude members outside the configured distance")
markers[4].widget.content.distance = 20
position_reads = 0
template.on_exit(nil, markers[1])
template.on_enter(markers[1].widget, markers[1])

template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 0.7)
assert(position_reads <= 24,
    "horde projection should inspect only the body-extents bones needed by the grouped ESP")
assert(markers[1].widget.content.draw_box and not markers[1].widget.content.draw_dot,
    "a first-time horde join should begin from the member box")
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[2].widget, markers[2], nil, nil, 0.7)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[4].widget, markers[4], nil, nil, 0.7)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 1)
assert(markers[1].widget.content.label == "Horde x4",
    "a member just outside the screen should remain in the buffered horde count")
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[2].widget, markers[2], nil, nil, 1)
assert(markers[2].widget.style.dot.offset[2] == -90,
    "horde dots should use the configured head bone instead of the root below the feet")
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[4].widget, markers[4], nil, nil, 1)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 1.5)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[4].widget, markers[4], nil, nil, 1.5)

units[markers[4].unit].body.x = 20
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 1.516)
assert(markers[1].widget.content.label == "Horde x4",
    "groups should be kept between rebuilds instead of recomputed every frame")
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 1.61)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[4].widget, markers[4], nil, nil, 1.61)
assert(markers[1].widget.content.label == "Horde x3",
    "horde count should decrease after a member leaves the world-space group")
assert(markers[4].widget.content.draw_box and markers[4].widget.content.draw_dot,
    "a splitting member should expand its box while its horde dot fades")
local splitting_alpha = markers[4].widget.style.top.color[1]

units[markers[4].unit].body.x = 3
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 1.72)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[4].widget, markers[4], nil, nil, 1.72)
assert(markers[4].widget.style.top.color[1] < splitting_alpha,
    "a mid-animation rejoin should reverse the existing transition without racing it")
assert(markers[1].widget.content.label == "Horde x4",
    "rejoining the world-space group should restore the horde count")

do
    -- Marker 1 leads. Its enemy dies and the mod drops the marker between two rebuilds.
    local leader = markers[1]
    local renderer = { scale = 1, inverse_scale = 1 }
    template.update_function(parent, renderer, leader.widget, leader, nil, nil, 1.73)
    mod.horde_marker_refs[leader.unit] = nil
    template.update_function(parent, renderer, markers[2].widget, markers[2], nil, nil, 1.74)
    assert(markers[2].widget.content.draw_box and markers[2].widget.content.label == "Horde x3",
        "another member should lead the group in the same frame its leader dies")
    mod.horde_marker_refs[leader.unit] = leader
    template.update_function(parent, renderer, leader.widget, leader, nil, nil, 1.75)
end
move_on_screen(markers[4], -100)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 2)
assert(markers[1].widget.content.label == "Horde x4",
    "horde members should remain counted inside the expanded edge buffer")
move_on_screen(markers[4], -180)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 2.1)
assert(markers[1].widget.content.label == "Horde x3",
    "horde count should still decrease after a member leaves the edge buffer")
ui_motion = false
units[markers[4].unit].body.x = 20
move_on_screen(markers[4], 400)
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[4].widget, markers[4], nil, nil, 2.15)
assert(markers[4].widget.content.draw_box and not markers[4].widget.content.draw_dot,
    "disabling HUD motion should snap a split horde member to its box state")
ui_motion = true

horde_distance = nil
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 2.2)
assert(not markers[1].widget.visible,
    "horde markers should hide safely when their distance setting is unavailable")

horde_distance = 100
HEALTH_ALIVE = nil
markers[1].remove = false
template.update_function(parent, { scale = 1, inverse_scale = 1 }, markers[1].widget, markers[1], nil, nil, 2.3)
assert(markers[1].remove,
    "horde markers should fail closed when the lifecycle table is unavailable")
do
    -- Between shape refreshes a box must keep following its enemy without reading bones.
    HEALTH_ALIVE = { [markers[2].unit] = true }
    local marker, renderer = markers[2], { scale = 1, inverse_scale = 1 }
    template.update_function(parent, renderer, marker.widget, marker, nil, nil, 5)
    local left = marker.widget.offset[1] + marker.widget.style.left.offset[1]
    position_reads = 0
    marker.widget.offset[1] = marker.widget.offset[1] + 25
    template.update_function(parent, renderer, marker.widget, marker, nil, nil, 5.001)
    assert(position_reads == 0, "a box should not read any bones between refreshes")
    assert(math.abs(marker.widget.offset[1] + marker.widget.style.left.offset[1] - left - 25) < 0.001,
        "a box should follow its enemy every frame between refreshes")
    marker.angle = math.pi
    template.update_function(parent, renderer, marker.widget, marker, nil, nil, 6)
    assert(position_reads == 0 and not marker.widget.visible,
        "enemies behind the camera should cost no bone reads and stay hidden")
    marker.angle = 0
    template.update_function(parent, renderer, marker.widget, marker, nil, nil, 7)
    assert(marker.widget.visible and position_reads > 0,
        "enemies should return as soon as they are back in view")
end
do
    local states
    for i = 1, 20 do
        local name, value = debug.getupvalue(template.on_exit, i)
        if name == "transition_states" then states = value end
    end
    local removed_unit = {}
    local removed, newer = { unit = removed_unit }, { unit = removed_unit }
    states[removed_unit] = {}
    mod.horde_marker_refs[removed_unit] = newer
    template.on_exit(nil, removed)
    assert(states[removed_unit],
        "an old horde marker exit must keep a newer replacement's animation state")
    -- _remove_world_marker clears the ref before the game calls on_exit.
    mod.horde_marker_refs[removed_unit] = nil
    mod.horde_active_markers[removed_unit] = true
    template.on_exit(nil, removed)
    assert(states[removed_unit] == nil,
        "removing a horde marker must release its animation state")
    assert(mod.horde_active_markers[removed_unit],
        "an old horde marker exit must not cancel a pending replacement")
    mod.horde_active_markers[removed_unit] = nil
end
print("BallHammer horde marker smoke: ok")
