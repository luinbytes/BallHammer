local UIWidget = require("scripts/managers/ui/ui_widget")
local mod = get_mod("BallHammer")
local Horde = mod:io_dofile("BallHammer/scripts/mods/BallHammer/BallHammerHorde")
local Bounds = mod:io_dofile("BallHammer/scripts/mods/BallHammer/BallHammerBounds")
local Draw = mod:io_dofile("BallHammer/scripts/mods/BallHammer/BallHammerDraw")

local template = {}
local CLUSTER_INTERVAL = 0.1
local cached_time = nil
local members = {}
local clusters = {}
local next_cluster_t = nil
local transition_states = {}
local TRANSITION_DURATION = 0.28
local TRANSITION_SPEED = 14
local BOX_STYLE_IDS = { "top", "bottom", "left", "right" }
local HORDE_BONE_NODES = {
    "j_head", "j_spine", "j_hips",
    "j_leftshoulder", "j_rightshoulder",
    "j_lefthand", "j_righthand",
    "j_leftfoot", "j_rightfoot",
}

template.name = "ballhammer_horde_marker"
template.unit_node = "j_head"
template.size = { 1, 1 }
template.check_line_of_sight = false
template.max_distance = 999
template.screen_clamp = false

local function box_visible(content)
    return content.draw_box
end

local function motion_enabled()
    local getter = mod.get_ui_motion_enabled
    return type(getter) ~= "function" or getter() ~= false
end

local function line_style(color)
    return {
        horizontal_alignment = "center",
        vertical_alignment = "center",
        offset = { 0, 0, 1 },
        size = { 1, 1 },
        color = color,
    }
end

local ACCENT = { 255, 255, 158, 181 }
local PASSES = {
    { pass_type = "rect", style_id = "top", style = line_style(table.clone(ACCENT)), visibility_function = box_visible },
    { pass_type = "rect", style_id = "bottom", style = line_style(table.clone(ACCENT)), visibility_function = box_visible },
    { pass_type = "rect", style_id = "left", style = line_style(table.clone(ACCENT)), visibility_function = box_visible },
    { pass_type = "rect", style_id = "right", style = line_style(table.clone(ACCENT)), visibility_function = box_visible },
    {
        pass_type = "rect",
        style_id = "dot",
        style = {
            horizontal_alignment = "center",
            vertical_alignment = "center",
            offset = { 0, 0, 2 },
            size = { 3, 3 },
            color = table.clone(ACCENT),
        },
        visibility_function = function(content) return content.draw_dot end,
    },
    {
        pass_type = "text",
        style_id = "label",
        value_id = "label",
        value = "",
        style = {
            horizontal_alignment = "center",
            vertical_alignment = "center",
            text_horizontal_alignment = "center",
            text_vertical_alignment = "center",
            font_type = "mono_tide_regular",
            font_size = 11,
            text_color = table.clone(ACCENT),
            offset = { -80, -20, 2 },
            size = { 160, 20 },
        },
    },
}

template.create_widget_defintion = function(_, scenegraph_id)
    return UIWidget.create_definition(PASSES, scenegraph_id)
end

-- One table per marker, reused every frame.
local function member_for(marker, data)
    local member = marker.ballhammer_member
    if not member then
        member = { id = marker.id, marker = marker, unit = marker.unit, world = {} }
        marker.ballhammer_member = member
    end
    member.name = data.name or "Enemy"
    member.force_horde_merge = data.force_horde_merge == true
    return member
end

local function project_member(parent, ui_renderer, camera, marker, data, member, max_distance, aim_node, t)
    member.in_buffer = false
    local distance = marker.widget.content.distance
    if type(distance) ~= "number" or distance > max_distance or Bounds.behind(marker) then return end
    local offset = marker.widget.offset
    -- Before the first box exists, allow for one that reaches in from outside the buffer.
    local box = marker.ballhammer_box
    local reach = box and box.rel_left and 0 or 256
    if reach > 0 and not Bounds.anchor_in_screen_buffer(
        ui_renderer, offset[1], offset[2], Bounds.OFFSCREEN_BUFFER + reach
    ) then return end
    box = Bounds.track(
        parent, ui_renderer, camera, marker, data.base_height, aim_node, HORDE_BONE_NODES, t
    )
    if not box then return end
    member.in_buffer = Bounds.in_screen_buffer(
        box, RESOLUTION_LOOKUP.width * ui_renderer.inverse_scale,
        RESOLUTION_LOOKUP.height * ui_renderer.inverse_scale, Bounds.OFFSCREEN_BUFFER
    )
    member.box = box
end

local function rebuild_clusters(t)
    next_cluster_t = t and t + CLUSTER_INTERVAL
    for i = 1, #members do
        local member = members[i]
        local body = Unit.world_position(member.unit, 1)
        member.world.x, member.world.y, member.world.z = Vector3.to_elements(body)
    end
    clusters = Horde.build_clusters(members)
    for i = 1, #clusters do
        local cluster = clusters[i]
        for j = 1, #cluster.members do cluster.members[j].cluster = cluster end
    end
end

-- Finds where every horde enemy is this frame. Groups change slowly, so they are rebuilt
-- only every CLUSTER_INTERVAL, or at once when an ungrouped enemy comes into view.
local function rebuild_cache(parent, ui_renderer, t)
    if cached_time == t then return end
    cached_time = t
    table.clear(members)
    local max_distance = mod.get_horde_distance()
    local camera = parent and parent._get_camera and parent:_get_camera()
    local aim_node = mod.get_aim_location() == "torso" and "j_spine" or "j_head"
    local due = not t or not next_cluster_t or t >= next_cluster_t or t < next_cluster_t - 1
    for unit, marker in pairs(mod.horde_marker_refs) do
        local data = marker.data or mod.horde_unit_data[unit]
        local member = type(data) == "table" and member_for(marker, data)
        if member then
            member.in_buffer = false
            if camera and type(max_distance) == "number" and HEALTH_ALIVE and HEALTH_ALIVE[unit] then
                project_member(
                    parent, ui_renderer, camera, marker, data, member, max_distance, aim_node, t
                )
                if member.in_buffer then
                    members[#members + 1] = member
                    due = due or not member.cluster
                else
                    member.cluster = nil
                end
            end
        end
    end
    if due then rebuild_clusters(t) end

    for i = 1, #clusters do
        local cluster = clusters[i]
        cluster.count, cluster.leader = 0, nil
        for j = 1, #cluster.members do
            local member = cluster.members[j]
            -- A killed enemy's marker is dropped at once, before the next rebuild.
            if member.in_buffer and member.cluster == cluster
                and mod.horde_marker_refs[member.unit] == member.marker then
                local box = member.box
                if cluster.count == 0 then
                    cluster.leader = member
                    cluster.left, cluster.right = box.left, box.right
                    cluster.top, cluster.bottom = box.top, box.bottom
                else
                    cluster.left = math.min(cluster.left, box.left)
                    cluster.right = math.max(cluster.right, box.right)
                    cluster.top = math.min(cluster.top, box.top)
                    cluster.bottom = math.max(cluster.bottom, box.bottom)
                end
                cluster.count = cluster.count + 1
            end
        end
        for j = 1, #cluster.members do
            local member = cluster.members[j]
            member.grouped = cluster.count >= 3
            member.leader = member.grouped and cluster.leader == member
        end
    end
end

local function set_line(style, x, y, width, height)
    style.offset[1] = x
    style.offset[2] = y
    style.size[1] = width
    style.size[2] = height
end

local function animate_membership(unit, member, t)
    local box, cluster = member.box, member.cluster
    local target = member.grouped and 1 or 0
    local state = transition_states[unit]
    if not state then
        state = { progress = member.grouped and 0 or target, last_t = t }
        transition_states[unit] = state
    end

    local dt = math.max(0, (t or state.last_t or 0) - (state.last_t or t or 0))
    state.last_t = t or state.last_t
    if not motion_enabled() then
        state.progress = target
        if not member.grouped then state.leader = false end
    else
        local step = dt / TRANSITION_DURATION
        if state.progress < target then
            state.progress = math.min(target, state.progress + step)
        elseif state.progress > target then
            state.progress = math.max(target, state.progress - step)
        end
    end

    if member.grouped and member.leader then
        local target_left = cluster.left - 4 - box.left
        local target_right = cluster.right + 4 - box.right
        local target_top = cluster.top - 4 - box.top
        local target_bottom = cluster.bottom + 4 - box.bottom
        if state.left_offset == nil then
            state.left_offset, state.right_offset = target_left, target_right
            state.top_offset, state.bottom_offset = target_top, target_bottom
        else
            local alpha = motion_enabled() and 1 - math.exp(-TRANSITION_SPEED * dt) or 1
            state.left_offset = state.left_offset + (target_left - state.left_offset) * alpha
            state.right_offset = state.right_offset + (target_right - state.right_offset) * alpha
            state.top_offset = state.top_offset + (target_top - state.top_offset) * alpha
            state.bottom_offset = state.bottom_offset + (target_bottom - state.bottom_offset) * alpha
        end
        state.leader = true
    elseif member.grouped then
        state.leader = false
    end

    local progress = state.progress
    local eased = progress * progress * (3 - 2 * progress)
    local leader = member.leader or not member.grouped and state.leader
    local target_left, target_right, target_top, target_bottom
    if leader and state.left_offset then
        target_left = box.left + state.left_offset
        target_right = box.right + state.right_offset
        target_top = box.top + state.top_offset
        target_bottom = box.bottom + state.bottom_offset
    else
        target_left, target_right = box.aim_x, box.aim_x
        target_top, target_bottom = box.aim_y, box.aim_y
    end

    state.left = box.left + (target_left - box.left) * eased
    state.right = box.right + (target_right - box.right) * eased
    state.top = box.top + (target_top - box.top) * eased
    state.bottom = box.bottom + (target_bottom - box.bottom) * eased
    state.box_alpha = leader and 1 or 1 - eased
    state.dot_alpha = eased
    if progress == 0 then state.leader = false end
    return state
end

local function apply_distance_alpha(widget, data, distance)
    local max_distance = mod.get_horde_distance()
    local fade_start = max_distance * 0.6
    local fade = distance <= fade_start and 1 or math.max(0, (max_distance - distance) / (max_distance - fade_start))
    local alpha = math.floor(data.color[1] * fade + 0.5)
    local red, green, blue = data.color[2], data.color[3], data.color[4]
    for i = 1, #BOX_STYLE_IDS do
        local color = widget.style[BOX_STYLE_IDS[i]].color
        color[1], color[2], color[3], color[4] = alpha, red, green, blue
    end
    local dot_color = widget.style.dot.color
    local label_color = widget.style.label.text_color
    dot_color[1], dot_color[2], dot_color[3], dot_color[4] = alpha, red, green, blue
    label_color[1], label_color[2], label_color[3], label_color[4] = alpha, red, green, blue
end

local function apply_motion_alpha(widget, motion)
    for i = 1, #BOX_STYLE_IDS do
        local color = widget.style[BOX_STYLE_IDS[i]].color
        color[1] = math.floor(color[1] * motion.box_alpha + 0.5)
    end
    widget.style.label.text_color[1] = math.floor(
        widget.style.label.text_color[1] * motion.box_alpha + 0.5
    )
    widget.style.dot.color[1] = math.floor(widget.style.dot.color[1] * motion.dot_alpha + 0.5)
end

template.on_enter = function(widget, marker)
    marker.widget = widget
    Draw.collapse(widget, PASSES, 0)
    mod.horde_marker_refs[marker.unit] = marker
    local data = marker.data or mod.horde_unit_data[marker.unit]
    if type(data) == "table" and type(data.color) == "table" then
        for _, style_id in ipairs(BOX_STYLE_IDS) do
            widget.style[style_id].color = table.clone(data.color)
        end
        widget.style.dot.color = table.clone(data.color)
        widget.style.label.text_color = table.clone(data.color)
    end
end

template.on_exit = function(_, marker)
    local current = mod.horde_marker_refs[marker.unit]
    if current == marker then
        mod.horde_marker_refs[marker.unit] = nil
        mod.horde_active_markers[marker.unit] = nil
    end
    -- The ref is already nil when the mod removed the marker itself.
    if current == nil or current == marker then
        transition_states[marker.unit] = nil
    end
end

template.update_function = function(parent, ui_renderer, widget, marker, _, _, t)
    if not (HEALTH_ALIVE and HEALTH_ALIVE[marker.unit]) then
        marker.remove = true
        widget.visible = false
        return
    end
    if not mod.enabled or mod.esp_enabled == false or not mod.get_enable_horde_esp() then
        widget.visible = false
        return
    end

    local data = marker.data or mod.horde_unit_data[marker.unit]
    if type(data) ~= "table" or type(data.color) ~= "table" then
        marker.remove = true
        widget.visible = false
        return
    end

    rebuild_cache(parent, ui_renderer, t)
    local member = marker.ballhammer_member
    if not member or not member.in_buffer then
        widget.visible = false
        return
    end
    apply_distance_alpha(widget, data, widget.content.distance)

    local box, anchor = member.box, widget.offset
    local motion = animate_membership(marker.unit, member, t)
    apply_motion_alpha(widget, motion)
    widget.content.draw_box = motion.box_alpha > 0.001
    widget.content.draw_dot = motion.dot_alpha > 0.001
    if widget.content.draw_dot then
        widget.style.dot.offset[1] = box.aim_x - anchor[1]
        widget.style.dot.offset[2] = box.aim_y - anchor[2]
    end
    if widget.content.draw_box then
        local width = motion.right - motion.left
        local height = motion.bottom - motion.top
        local left = motion.left - anchor[1]
        local right = motion.right - anchor[1]
        local top = motion.top - anchor[2]
        local bottom = motion.bottom - anchor[2]
        local center_x = (left + right) * 0.5
        local center_y = (top + bottom) * 0.5

        set_line(widget.style.top, center_x, top, width, 1)
        set_line(widget.style.bottom, center_x, bottom, width, 1)
        set_line(widget.style.left, left, center_y, 1, height)
        set_line(widget.style.right, right, center_y, 1, height)

        if member.leader then
            local count = member.cluster.count
            if marker.last_count ~= count then
                marker.last_count, marker.count_label = count, "Horde x" .. count
            end
            widget.content.label = marker.count_label
        else
            widget.content.label = member.name
        end
        widget.style.label.offset[1] = center_x
        widget.style.label.offset[2] = top - 12
    else
        widget.content.label = ""
    end
    widget.visible = true
end

return template
