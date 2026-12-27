local UIWidget = require("scripts/managers/ui/ui_widget")
local mod = get_mod("BallHammer")
local Bounds = mod:io_dofile("BallHammer/scripts/mods/BallHammer/BallHammerBounds")
local Draw = mod:io_dofile("BallHammer/scripts/mods/BallHammer/BallHammerDraw")
local template = {}

template.name = "ballhammer_pickup_marker"
template.unit_node = 1
template.size = { 220, 30 }
template.check_line_of_sight = false
template.max_distance = 999
template.screen_clamp = false
local STACK_GAP = 3
local STACK_SPEED = 14
local CARD_WIDTH = 156
local CARD_HEIGHT = 24
local DETACH_GAP = 6
local transition_states = {}
local layout_visible = {}
local visible_markers = {}
local next_order = 0

local function motion_enabled()
    local getter = mod.get_ui_motion_enabled
    return type(getter) ~= "function" or getter() ~= false
end

local function valid_data(data)
    return type(data) == "table" and type(data.name) == "string"
        and type(data.color) == "table"
end

local function rect_style(color, offset, size)
    return {
        horizontal_alignment = "center",
        vertical_alignment = "center",
        color = table.clone(color),
        offset = offset,
        size = size,
    }
end

local function text_style(font_size, alignment, color, offset, size)
    return {
        horizontal_alignment = "center",
        vertical_alignment = "center",
        text_horizontal_alignment = alignment,
        text_vertical_alignment = "center",
        font_type = "mono_tide_regular",
        font_size = font_size,
        drop_shadow = true,
        text_color = table.clone(color),
        offset = offset,
        size = size,
    }
end

local function apply_card_size(widget)
    local style = widget.style
    style.shadow.size[1], style.shadow.size[2] = CARD_WIDTH + 4, 28
    style.shadow.offset[2] = -1
    style.background.size[1], style.background.size[2] = CARD_WIDTH, CARD_HEIGHT
    style.glow.size[1], style.glow.offset[2] = CARD_WIDTH, 11
    style.accent.offset[1], style.accent.size[2] = -CARD_WIDTH * 0.5 + 2, 22
    style.name.font_size, style.name.size[1], style.name.size[2] = 10, CARD_WIDTH - 40, 22
    style.name.offset[1] = -14
    style.distance.font_size = 10
    style.distance.size[1], style.distance.size[2] = 26, 22
    style.distance.offset[1] = CARD_WIDTH * 0.5 - 17
end

local PASSES = {
        {
            pass_type = "rect",
            style_id = "shadow",
            style = rect_style({ 120, 0, 0, 0 }, { 2, -2, 0 }, { 216, 28 }),
        },
        {
            pass_type = "rect",
            style_id = "background",
            style = rect_style({ 205, 8, 12, 16 }, { 0, 0, 1 }, { 216, 28 }),
        },
        {
            pass_type = "rect",
            style_id = "glow",
            style = rect_style({ 70, 255, 255, 255 }, { 0, 13, 2 }, { 216, 1 }),
        },
        {
            pass_type = "rect",
            style_id = "accent",
            style = rect_style({ 255, 255, 255, 255 }, { -106, 0, 3 }, { 3, 24 }),
        },
        {
            pass_type = "text",
            style_id = "name",
            value_id = "name",
            value = "",
            style = text_style(11, "left", { 255, 255, 255, 255 }, { -18, 0, 4 }, { 164, 20 }),
        },
        {
            pass_type = "text",
            style_id = "distance",
            value_id = "distance_text",
            value = "",
            style = text_style(11, "right", { 255, 218, 222, 228 }, { 88, 0, 4 }, { 34, 20 }),
        },
}

template.create_widget_defintion = function(_, scenegraph_id)
    return UIWidget.create_definition(PASSES, scenegraph_id)
end

local last_layout_t

local function by_name(a, b)
    if a.name ~= b.name then return a.name < b.name end
    if a.distance ~= b.distance then return a.distance < b.distance end
    return a.order < b.order
end

local function layout_markers(ui_renderer, t)
    if t ~= nil and last_layout_t == t then return end
    last_layout_t = t
    table.clear(layout_visible)
    table.clear(visible_markers)
    local markers = visible_markers
    local max_distance = mod.get_pickup_distance()
    if type(max_distance) ~= "number" then return end
    for unit, marker in pairs(mod.pickup_marker_refs) do
        local widget = marker.widget
        local distance = widget and widget.content.distance
        if distance and distance <= max_distance and ALIVE and ALIVE[unit]
            and not Bounds.behind(marker) then
            local data = marker.data or mod.get_pickup_data(unit)
            -- The game has just projected this pickup into the widget's offset.
            local x, y = widget.offset[1], widget.offset[2]
            if (not ui_renderer or Bounds.anchor_in_screen_buffer(
                    ui_renderer, x, y, Bounds.OFFSCREEN_BUFFER))
                and valid_data(data) and mod.get_pickup_visible(data) then
                layout_visible[unit] = true
                local item = marker.ballhammer_item
                if not item then
                    next_order = next_order + 1
                    item = { marker = marker, order = next_order }
                    marker.ballhammer_item = item
                end
                item.x, item.y, item.distance, item.name = x, y, distance, data.name
                markers[#markers + 1] = item
            end
        end
    end
    table.sort(markers, by_name)

    -- ponytail: pickup counts are tiny; add a spatial index when scan cost becomes measurable.
    local assigned = {}
    for i = 1, #markers do
        if not assigned[i] then
            local cluster, queue = { markers[i] }, { i }
            assigned[i] = true
            local queue_index = 1
            while queue_index <= #queue do
                local source = markers[queue[queue_index]]
                queue_index = queue_index + 1
                for j = 1, #markers do
                    local candidate = markers[j]
                    if not assigned[j]
                        and math.abs(source.x - candidate.x) < CARD_WIDTH + DETACH_GAP
                        and math.abs(source.y - candidate.y) < CARD_HEIGHT + DETACH_GAP then
                        assigned[j] = true
                        cluster[#cluster + 1] = candidate
                        queue[#queue + 1] = j
                    end
                end
            end

            if #cluster > 2 then table.sort(cluster, by_name) end
            local anchor_x, anchor_y = 0, 0
            for j = 1, #cluster do
                anchor_x = anchor_x + cluster[j].x
                anchor_y = anchor_y + cluster[j].y
            end
            anchor_x, anchor_y = anchor_x / #cluster, anchor_y / #cluster
            local row_step = CARD_HEIGHT + STACK_GAP
            local first_y = anchor_y + (#cluster - 1) * row_step * 0.5
            for j = 1, #cluster do
                local item = cluster[j]
                local target_x = #cluster > 1 and anchor_x or item.x
                local target_y = #cluster > 1
                    and first_y - (j - 1) * row_step or item.y
                local state = transition_states[item.marker.unit]
                if not state then
                    state = { x = 0, y = 0, last_t = t }
                    transition_states[item.marker.unit] = state
                end
                local dt = math.max(0, (t or state.last_t or 0) - (state.last_t or t or 0))
                state.last_t = t or state.last_t
                local alpha = motion_enabled() and 1 - math.exp(-STACK_SPEED * dt) or 1
                state.x = state.x + (target_x - item.x - state.x) * alpha
                state.y = state.y + (target_y - item.y - state.y) * alpha
                item.marker.widget.offset[1] = item.x + state.x
                item.marker.widget.offset[2] = item.y + state.y
            end
        end
    end
end

template.on_enter = function(widget, marker)
    marker.widget = widget
    Draw.collapse(widget, PASSES, 10)
    widget.offset = widget.offset or { 0, 0, 0 }
    apply_card_size(widget)
    local data = marker.data or mod.get_pickup_data(marker.unit)
    if valid_data(data) then
        widget.content.name = data.name
        widget.style.name.text_color = table.clone(data.color)
        widget.style.accent.color = table.clone(data.color)
        widget.style.glow.color = table.clone(data.color)
    end
    mod.pickup_marker_refs[marker.unit] = marker
end

template.on_exit = function(_, marker)
    local current = mod.pickup_marker_refs[marker.unit]
    if current == marker then
        mod.pickup_marker_refs[marker.unit] = nil
        mod.pickup_active_markers[marker.unit] = nil
    end
    -- The ref is already nil when the mod removed the marker itself.
    if current == nil or current == marker then
        transition_states[marker.unit] = nil
    end
end

template.update_function = function(_, ui_renderer, widget, marker, _, _, t)
    if not (ALIVE and ALIVE[marker.unit]) then
        marker.remove = true
        widget.visible = false
        return
    end
    local distance = widget.content.distance
    local max_distance = mod.get_pickup_distance()
    if not mod.enabled or mod.esp_enabled == false or not mod.get_enable_pickup_esp()
        or type(max_distance) ~= "number" or type(distance) ~= "number"
        or distance > max_distance then
        widget.visible = false
        return
    end

    local data = marker.data or mod.get_pickup_data(marker.unit)
    if not valid_data(data) then
        marker.remove = true
        widget.visible = false
        return
    end
    if not mod.get_pickup_visible(data) then
        widget.visible = false
        return
    end
    layout_markers(ui_renderer, t)
    if not layout_visible[marker.unit] then
        widget.visible = false
        return
    end
    local fade_start = max_distance * 0.6
    local fade = distance <= fade_start and 1
        or math.max(0, (max_distance - distance) / (max_distance - fade_start))
    local alpha = math.floor(data.color[1] * fade + 0.5)
    local name_color = widget.style.name.text_color
    name_color[1], name_color[2], name_color[3], name_color[4] =
        alpha, data.color[2], data.color[3], data.color[4]
    local accent_color = widget.style.accent.color
    accent_color[1], accent_color[2], accent_color[3], accent_color[4] =
        alpha, data.color[2], data.color[3], data.color[4]
    local glow_color = widget.style.glow.color
    glow_color[1], glow_color[2], glow_color[3], glow_color[4] =
        math.floor(45 * fade + 0.5),
        data.color[2], data.color[3], data.color[4]
    widget.style.distance.text_color[1] = math.floor(255 * fade + 0.5)
    widget.style.background.color[1] = math.floor(125 * fade + 0.5)
    widget.style.shadow.color[1] = math.floor(55 * fade + 0.5)
    local floor_distance = math.floor(distance)
    if floor_distance ~= marker.last_dist then
        marker.last_dist = floor_distance
        widget.content.distance_text = floor_distance .. "m"
    end
    widget.visible = true
end

return template
