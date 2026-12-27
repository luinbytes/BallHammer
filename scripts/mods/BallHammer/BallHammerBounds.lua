local bounds = {}
bounds.OFFSCREEN_BUFFER = 128

local BONE_NODES = {
    "j_head", "j_jaw", "j_neck", "j_neck1", "j_spine", "j_spine1", "j_spine2", "j_hips",
    "j_leftshoulder", "j_leftarm", "j_leftforearm", "j_lefthand",
    "j_rightshoulder", "j_rightarm", "j_rightforearm", "j_righthand",
    "j_leftupleg", "j_leftleg", "j_leftfoot", "j_lefttoebase",
    "j_rightupleg", "j_rightleg", "j_rightfoot", "j_righttoebase",
}

local function screen_point(parent, camera, position, screen_x, screen_y, inverse_scale)
    local x, y = parent:_convert_world_to_screen_position(camera, position)
    if not x or not y then return nil end
    return (x - screen_x) * inverse_scale, (y - screen_y) * inverse_scale
end

function bounds.project(parent, ui_renderer, camera, unit, body, fallback_height, aim_node, nodes)
    local screen_x, screen_y = parent:_get_screen_offset(ui_renderer.scale)
    local inverse_scale = ui_renderer.inverse_scale
    local left, right, top, bottom, aim_x, aim_y
    local points = 0

    nodes = nodes or BONE_NODES
    for i = 1, #nodes do
        local node_name = nodes[i]
        if Unit.has_node(unit, node_name) then
            local x, y = screen_point(parent, camera, Unit.world_position(unit, Unit.node(unit, node_name)), screen_x, screen_y, inverse_scale)
            if x then
                left, right = left and math.min(left, x) or x, right and math.max(right, x) or x
                top, bottom = top and math.min(top, y) or y, bottom and math.max(bottom, y) or y
                points = points + 1
                if node_name == aim_node then aim_x, aim_y = x, y end
            end
        end
    end

    if points < 2 then
        body = body or Unit.world_position(unit, 1)
        if not body then return nil end
        local body_x, body_y = screen_point(parent, camera, body, screen_x, screen_y, inverse_scale)
        local world_x, world_y, world_z = Vector3.to_elements(body)
        local top_x, top_y = screen_point(parent, camera,
            Vector3(world_x, world_y, world_z + (fallback_height or 1.8)), screen_x, screen_y, inverse_scale)
        if not body_x or not top_x then return nil end
        left, right = math.min(body_x, top_x), math.max(body_x, top_x)
        top, bottom = math.min(body_y, top_y), math.max(body_y, top_y)
    end

    local padding = 3
    left, right, top, bottom = left - padding, right + padding, top - padding, bottom + padding
    return {
        left = left,
        right = right,
        top = top,
        bottom = bottom,
        aim_x = aim_x or (left + right) * 0.5,
        aim_y = aim_y or top + padding,
    }
end

local zoom, zoom_t

-- How large one metre at one metre away appears, so cached boxes follow zoom.
local function current_zoom(camera, t)
    if not t or zoom_t ~= t then
        zoom, zoom_t = 1 / math.tan(Camera.vertical_fov(camera) * 0.5), t
    end
    return zoom
end

local function refresh_interval(distance)
    return distance < 12 and 0.033 or distance < 30 and 0.066 or 0.125
end

-- Reading every bone each frame is the most expensive part of a box. The game already projects
-- the marker's anchor bone each frame, so keep the box relative to that and refresh its shape
-- a few times a second, spread across frames.
function bounds.track(parent, ui_renderer, camera, marker, height, aim_node, nodes, t)
    local anchor = marker.widget.offset
    local distance = marker.widget.content.distance
    local size = current_zoom(camera, t) / math.max(distance, 0.1)
    local box = marker.ballhammer_box
    if not box then
        box = {}
        marker.ballhammer_box = box
    end
    if not t or not box.next_t or t >= box.next_t or t < box.next_t - 1 or box.aim_node ~= aim_node then
        local shape = bounds.project(
            parent, ui_renderer, camera, marker.unit, nil, height, aim_node, nodes
        )
        if not shape then
            box.next_t = nil
            return nil
        end
        local interval = refresh_interval(distance)
        -- The first refresh lands at a different time for each marker.
        box.next_t = t and t + (box.next_t and interval or interval * ((marker.id or 0) % 8 + 1) / 8)
        box.aim_node = aim_node
        box.reference = size
        box.rel_left, box.rel_right = shape.left - anchor[1], shape.right - anchor[1]
        box.rel_top, box.rel_bottom = shape.top - anchor[2], shape.bottom - anchor[2]
        box.rel_aim_x, box.rel_aim_y = shape.aim_x - anchor[1], shape.aim_y - anchor[2]
    end
    local ratio = size / box.reference
    box.left, box.right = anchor[1] + box.rel_left * ratio, anchor[1] + box.rel_right * ratio
    box.top, box.bottom = anchor[2] + box.rel_top * ratio, anchor[2] + box.rel_bottom * ratio
    box.aim_x, box.aim_y = anchor[1] + box.rel_aim_x * ratio, anchor[2] + box.rel_aim_y * ratio
    return box
end

-- Positions behind the camera project to mirrored screen coordinates.
function bounds.behind(marker)
    local angle = marker.angle
    return angle ~= nil and math.abs(angle) > math.pi * 0.5
end

function bounds.in_screen_buffer(box, width, height, buffer)
    return box.right >= -buffer and box.left <= width + buffer and
        box.bottom >= -buffer and box.top <= height + buffer
end

function bounds.anchor_in_screen_buffer(ui_renderer, x, y, buffer)
    local width = RESOLUTION_LOOKUP.width * ui_renderer.inverse_scale
    local height = RESOLUTION_LOOKUP.height * ui_renderer.inverse_scale
    return x >= -buffer and x <= width + buffer and y >= -buffer and y <= height + buffer
end

return bounds
