local UIWorkspaceSettings = require("scripts/settings/ui/ui_workspace_settings")
local UIWidget = require("scripts/managers/ui/ui_widget")
local ScriptCamera = require("scripts/foundation/utilities/script_camera")
local PlayerUnitVisualLoadout = require(
    "scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout"
)
local Ammo = require("scripts/utilities/ammo")
local mod = get_mod("BallHammer")

local MAX_THREATS = 4
local MAX_PLAYERS = 4
local COMPASS_WIDTH = 520
local COMPASS_HALF = COMPASS_WIDTH * 0.5 - 64
local THREAT_SCAN_INTERVAL = 0.1
local STATUS_INTERVAL = 0.1
local PLAYER_INTERVAL = 0.25
local COMPASS_MOTION_DURATION = 0.09
local COMPASS_REAR_THRESHOLD = 0.88
local TONE_COLORS = {
    idle = { 255, 128, 137, 148 },
    ready = { 255, 105, 220, 145 },
    active = { 255, 255, 194, 70 },
    danger = { 255, 255, 82, 82 },
}
local THREAT_TEXT_COLOR = { 255, 255, 225, 225 }
local THREAT_DISTANCE_COLOR = { 220, 170, 180, 190 }
local HEADER_NAMES = { "status_header", "player_header" }
local CLASS_NAMES = {
    veteran = "Veteran",
    zealot = "Zealot",
    psyker = "Psyker",
    ogryn = "Ogryn",
    adamant = "Arbites",
    broker = "Hive Scum",
    cryptic = "Skitarii",
    dauntless = "Novitiate",
}

local function visible(content)
    return content.visible
end

-- An empty cached text may never get an ID to update later, so hide it instead.
local function visible_text(value_id)
    return function(content)
        return content.visible and content[value_id] ~= ""
    end
end

local function rect(color, offset, size)
    return {
        color = color,
        offset = offset,
        size = size,
    }
end

local function text_style(size, alignment, color, offset)
    return {
        font_type = "mono_tide_regular",
        font_size = size,
        text_horizontal_alignment = alignment,
        text_vertical_alignment = "center",
        text_color = color,
        offset = offset,
    }
end

local scenegraph = {
    screen = UIWorkspaceSettings.screen,
    threat = {
        parent = "screen",
        size = { 108, 20 },
        vertical_alignment = "center",
        horizontal_alignment = "center",
        position = { 0, 52, 10 },
    },
    compass = {
        parent = "screen",
        size = { COMPASS_WIDTH, 42 },
        vertical_alignment = "top",
        horizontal_alignment = "center",
        position = { 0, 86, 5 },
    },
    status_header = {
        parent = "screen",
        size = { 260, 24 },
        vertical_alignment = "top",
        horizontal_alignment = "right",
        position = { -26, 176, 5 },
    },
    player_header = {
        parent = "screen",
        size = { 300, 24 },
        vertical_alignment = "top",
        horizontal_alignment = "right",
        position = { -26, 346, 5 },
    },
}

for i = 1, 5 do
    scenegraph["status_" .. i] = {
        parent = "status_header",
        size = { 260, 22 },
        vertical_alignment = "top",
        horizontal_alignment = "center",
        position = { 0, 24 + (i - 1) * 23, 1 },
    }
end
for i = 1, MAX_THREATS do
    scenegraph["compass_threat_" .. i] = {
        parent = "compass",
        size = { 108, 28 },
        vertical_alignment = "center",
        horizontal_alignment = "center",
        position = { 0, 0, 3 },
    }
end
for i = 1, MAX_PLAYERS do
    scenegraph["player_" .. i] = {
        parent = "player_header",
        size = { 300, 38 },
        vertical_alignment = "top",
        horizontal_alignment = "center",
        position = { 0, 24 + (i - 1) * 40, 1 },
    }
end

local widgets = {
    threat = UIWidget.create_definition({
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "background",
            style = rect({ 150, 8, 10, 12 }, { 0, 0, 1 }, { 108, 20 }),
        },
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "accent",
            style = rect({ 255, 255, 90, 90 }, { -53, 0, 2 }, { 2, 20 }),
        },
        {
            pass_type = "text",
            value_id = "text",
            value = "",
            visibility_function = visible_text("text"),
            style_id = "text",
            style = text_style(13, "center", { 255, 255, 225, 225 }, { 0, 0, 3 }),
        },
    }, "threat"),
    compass = UIWidget.create_definition({
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "background",
            style = rect({ 130, 6, 9, 13 }, { 0, 0, 0 }, { COMPASS_WIDTH, 42 }),
        },
        {
            pass_type = "text",
            value = "^",
            visibility_function = visible,
            style_id = "heading",
            style = text_style(11, "center", { 220, 235, 226, 168 }, { 0, 14, 2 }),
        },
        {
            pass_type = "text",
            value_id = "summary",
            value = "",
            visibility_function = visible_text("summary"),
            style_id = "summary",
            style = text_style(9, "left", { 190, 170, 180, 190 }, { 10, -13, 2 }),
        },
    }, "compass"),
    status_header = UIWidget.create_definition({
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "background",
            style = rect({ 190, 6, 9, 13 }, { 0, 0, 0 }, { 260, 24 }),
        },
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "accent",
            style = rect({ 255, 235, 226, 168 }, { 0, 0, 1 }, { 3, 22 }),
        },
        {
            pass_type = "text",
            value = "BALLHAMMER",
            visibility_function = visible,
            style_id = "text",
            style = text_style(12, "left", { 255, 235, 226, 168 }, { 9, 0, 2 }),
        },
    }, "status_header"),
    player_header = UIWidget.create_definition({
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "background",
            style = rect({ 190, 6, 9, 13 }, { 0, 0, 0 }, { 300, 24 }),
        },
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "accent",
            style = rect({ 255, 235, 226, 168 }, { 0, 0, 1 }, { 3, 22 }),
        },
        {
            pass_type = "text",
            value = "SQUAD",
            visibility_function = visible,
            style_id = "text",
            style = text_style(12, "left", { 255, 235, 226, 168 }, { 9, 0, 2 }),
        },
    }, "player_header"),
}

for i = 1, 5 do
    widgets["status_" .. i] = UIWidget.create_definition({
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "background",
            style = rect({ 150, 7, 10, 14 }, { 0, 0, 0 }, { 260, 22 }),
        },
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "accent",
            style = rect({ 255, 128, 137, 148 }, { 0, 0, 1 }, { 3, 20 }),
        },
        {
            pass_type = "text",
            value_id = "label",
            value = "",
            visibility_function = visible_text("label"),
            style_id = "label",
            style = text_style(11, "left", { 255, 223, 226, 230 }, { 9, 0, 2 }),
        },
        {
            pass_type = "text",
            value_id = "key",
            value = "",
            visibility_function = visible_text("key"),
            style_id = "key",
            style = text_style(10, "center", { 255, 152, 161, 171 }, { 0, 0, 2 }),
        },
        {
            pass_type = "text",
            value_id = "state",
            value = "",
            visibility_function = visible_text("state"),
            style_id = "state",
            style = text_style(10, "right", { 255, 128, 137, 148 }, { -9, 0, 2 }),
        },
    }, "status_" .. i)
end

for i = 1, MAX_THREATS do
    widgets["compass_threat_" .. i] = UIWidget.create_definition({
        {
            pass_type = "text",
            value = "|",
            visibility_function = visible,
            style_id = "pip",
            style = text_style(12, "center", { 255, 255, 82, 82 }, { 0, 10, 1 }),
        },
        {
            pass_type = "text",
            value_id = "text",
            value = "",
            visibility_function = visible_text("text"),
            style_id = "text",
            style = text_style(10, "center", { 255, 255, 225, 225 }, { 0, -5, 2 }),
        },
        {
            pass_type = "text",
            value_id = "distance",
            value = "",
            visibility_function = visible_text("distance"),
            style_id = "distance",
            style = text_style(8, "center", { 220, 170, 180, 190 }, { 0, 6, 2 }),
        },
    }, "compass_threat_" .. i)
end

for i = 1, MAX_PLAYERS do
    widgets["player_" .. i] = UIWidget.create_definition({
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "background",
            style = rect({ 155, 7, 10, 14 }, { 0, 0, 0 }, { 300, 38 }),
        },
        {
            pass_type = "rect",
            visibility_function = visible,
            style_id = "accent",
            style = rect({ 255, 105, 220, 145 }, { 0, 0, 1 }, { 3, 36 }),
        },
        {
            pass_type = "text",
            value_id = "name",
            value = "",
            visibility_function = visible_text("name"),
            style_id = "name",
            style = text_style(12, "left", { 255, 255, 255, 255 }, { 9, -8, 2 }),
        },
        {
            pass_type = "text",
            value_id = "class",
            value = "",
            visibility_function = visible_text("class"),
            style_id = "class",
            style = text_style(10, "right", { 255, 215, 225, 235 }, { -9, -8, 2 }),
        },
        {
            pass_type = "text",
            value_id = "stats",
            value = "",
            visibility_function = visible_text("stats"),
            style_id = "stats",
            style = text_style(10, "left", { 255, 245, 245, 245 }, { 9, 8, 2 }),
        },
        {
            pass_type = "text",
            value_id = "state",
            value = "",
            visibility_function = visible_text("state"),
            style_id = "state",
            style = text_style(10, "right", { 255, 105, 220, 145 }, { -9, 8, 2 }),
        },
    }, "player_" .. i)
end

local Definitions = {
    scenegraph_definition = scenegraph,
    widget_definitions = widgets,
}

-- The game keeps this element's drawing until a widget is marked dirty, so every change
-- must go through these.
local function set_content(widget, key, value)
    if widget.content[key] ~= value then
        widget.content[key] = value
        widget.dirty = true
    end
end

local function set_color(widget, color, source, alpha)
    local value = math.floor(source[1] * alpha + 0.5)
    if color[1] ~= value or color[2] ~= source[2] or color[3] ~= source[3] or color[4] ~= source[4] then
        color[1], color[2], color[3], color[4] = value, source[2], source[3], source[4]
        widget.dirty = true
    end
end

local function alive(unit)
    return unit and ALIVE and ALIVE[unit]
end

local function unit_position(unit)
    return alive(unit) and Unit.world_position(unit, 1) or nil
end

local function boxed_position(box)
    if not box then return nil end
    local ok, position = pcall(box.unbox, box)
    return ok and position or nil
end

local function extension(unit, name)
    return alive(unit) and ScriptUnit and ScriptUnit.has_extension
        and ScriptUnit.has_extension(unit, name) or nil
end

local function motion_enabled()
    local getter = mod.get_ui_motion_enabled
    return type(getter) ~= "function" or getter() ~= false
end

local function in_mission()
    local manager = Managers and Managers.state and Managers.state.game_mode
    local get_name = manager and manager.game_mode_name
    if type(get_name) ~= "function" then return false end
    local ok, name = pcall(get_name, manager)
    return ok and type(name) == "string" and name ~= "hub"
end

local function percent(value)
    return math.floor(math.max(0, math.min(1, value or 0)) * 100 + 0.5)
end

BallHammerThreatHud = class("BallHammerThreatHud", "HudElementBase")

function BallHammerThreatHud:init(parent, draw_layer, start_scale)
    BallHammerThreatHud.super.init(self, parent, draw_layer, start_scale, Definitions)
    self._next_status_t = 0
    self._next_threat_scan_t = 0
    self._next_player_t = 0
    self._threat_candidates = {}
    self._selected_threats = {}
    self._display_threats = {}
    self._player_candidates = {}
    self._threat_count = 0
    self._compass_motion = setmetatable({}, { __mode = "k" })
    self._last_opacity = nil
end

function BallHammerThreatHud:set_visible(is_visible, ui_renderer, use_retained_mode)
    if not use_retained_mode then return end
    if is_visible then
        self:set_dirty()
    else
        for i = 1, #self._widgets do UIWidget.destroy(ui_renderer, self._widgets[i]) end
    end
end

-- The game only frees a cached pass it has seen visible on an earlier frame, so one shown for a
-- single frame would stay on screen. Anything holding an ID after drawing is visible: say so.
function BallHammerThreatHud:_draw_widgets(dt, t, input_service, ui_renderer, render_settings)
    BallHammerThreatHud.super._draw_widgets(self, dt, t, input_service, ui_renderer, render_settings)
    for i = 1, #self._widgets do
        local passes = self._widgets[i].passes
        for j = 1, #passes do
            local data = passes[j].data
            if data and (data.retained_id or data.retained_ids) then data.visible = true end
        end
    end
end

function BallHammerThreatHud:_apply_opacity(opacity)
    if opacity == self._last_opacity then return end
    for _, widget in pairs(self._widgets_by_name) do widget.dirty = true end
    self._last_opacity = opacity
    local alpha = math.max(0.2, math.min(1, opacity / 100))
    self._opacity_alpha = alpha
    local threat = self._widgets_by_name.threat.style
    threat.background.color[1] = math.floor(150 * alpha)
    threat.accent.color[1] = math.floor(255 * alpha)
    threat.text.text_color[1] = math.floor(255 * alpha)
    local compass = self._widgets_by_name.compass.style
    compass.background.color[1] = math.floor(130 * alpha)
    compass.heading.text_color[1] = math.floor(220 * alpha)
    compass.summary.text_color[1] = math.floor(190 * alpha)
    for i = 1, MAX_THREATS do
        local style = self._widgets_by_name["compass_threat_" .. i].style
        style.pip.text_color[1] = math.floor(255 * alpha)
        style.text.text_color[1] = math.floor(255 * alpha)
        style.distance.text_color[1] = math.floor(220 * alpha)
    end
    for i = 1, #HEADER_NAMES do
        local style = self._widgets_by_name[HEADER_NAMES[i]].style
        style.background.color[1] = math.floor(190 * alpha)
        if style.accent then style.accent.color[1] = math.floor(255 * alpha) end
        style.text.text_color[1] = math.floor(255 * alpha)
    end
    for i = 1, 5 do
        local style = self._widgets_by_name["status_" .. i].style
        style.background.color[1] = math.floor(150 * alpha)
        style.accent.color[1] = math.floor(255 * alpha)
        style.label.text_color[1] = math.floor(255 * alpha)
        style.key.text_color[1] = math.floor(255 * alpha)
        style.state.text_color[1] = math.floor(255 * alpha)
    end
    for i = 1, MAX_PLAYERS do
        local style = self._widgets_by_name["player_" .. i].style
        style.background.color[1] = math.floor(155 * alpha)
        style.accent.color[1] = math.floor(255 * alpha)
        style.name.text_color[1] = math.floor(255 * alpha)
        style.class.text_color[1] = math.floor(245 * alpha)
        style.stats.text_color[1] = math.floor(245 * alpha)
        style.state.text_color[1] = math.floor(255 * alpha)
    end
end

function BallHammerThreatHud:_refresh_status(visible_status)
    local header = self._widgets_by_name.status_header
    set_content(header, "visible", visible_status)
    if not visible_status then
        for i = 1, 5 do set_content(self._widgets_by_name["status_" .. i], "visible", false) end
        return
    end
    local rows = mod.get_hud_status_rows()
    for i = 1, 5 do
        local widget = self._widgets_by_name["status_" .. i]
        local row = rows[i]
        set_content(widget, "visible", visible_status)
        set_content(widget, "label", row.label)
        set_content(widget, "key", row.key)
        set_content(widget, "state", row.state)
        local color = TONE_COLORS[row.tone] or TONE_COLORS.idle
        set_color(widget, widget.style.accent.color, color, self._opacity_alpha or 1)
        set_color(widget, widget.style.state.text_color, color, self._opacity_alpha or 1)
    end
end

function BallHammerThreatHud:_refresh_threats(range)
    local camera = self._parent and self._parent.player_camera and self._parent:player_camera()
    local camera_position = camera and ScriptCamera.position(camera)
    local threats, active_threat = mod.get_hud_threats()
    local candidates = self._threat_candidates
    local selected = self._selected_threats
    for i = #candidates, 1, -1 do candidates[i] = nil end
    for i = #selected, 1, -1 do selected[i] = nil end
    self._threat_count = 0
    if not camera_position or type(range) ~= "number" then return end

    local active_source = active_threat and active_threat.source
    local has_active_source = false
    for unit, data in pairs(threats or {}) do
        if type(data) == "table" and (data.flag == "SPECIAL" or data.flag == "BOSS")
            and HEALTH_ALIVE and HEALTH_ALIVE[unit] then
            local position = unit_position(unit)
            local distance = position and Vector3.length(position - camera_position)
            if distance and distance <= range then
                has_active_source = has_active_source or active_source == unit
                candidates[#candidates + 1] = {
                    active = active_source == unit,
                    distance = distance,
                    label = string.format("%s %dm", tostring(data.name):upper(), math.floor(distance + 0.5)),
                    unit = unit,
                }
            end
        end
    end

    if active_source and not has_active_source and HEALTH_ALIVE and HEALTH_ALIVE[active_source] then
        local position = unit_position(active_source)
        local distance = position and Vector3.length(position - camera_position)
        if distance and distance <= range then
            candidates[#candidates + 1] = {
                active = true,
                distance = distance,
                label = string.format("%s %dm", tostring(active_threat.kind or "THREAT"):gsub("_", " "):upper(),
                    math.floor(distance + 0.5)),
                unit = active_source,
            }
        end
    elseif active_threat and not active_source and active_threat.danger_position then
        local position = boxed_position(active_threat.danger_position)
        local distance = position and Vector3.length(position - camera_position)
        if distance and distance <= range then
            candidates[#candidates + 1] = {
                active = true,
                distance = distance,
                label = string.format("%s %dm", tostring(active_threat.kind or "THREAT"):gsub("_", " "):upper(),
                    math.floor(distance + 0.5)),
                position_box = active_threat.danger_position,
            }
        end
    end

    table.sort(candidates, function(a, b)
        if a.active ~= b.active then return a.active end
        return a.distance < b.distance
    end)
    self._threat_count = #candidates
    for i = 1, math.min(#candidates, MAX_THREATS) do selected[i] = candidates[i] end
end

function BallHammerThreatHud:_clear_compass()
    local background = self._widgets_by_name.compass
    set_content(background, "summary", "")
    for i = 1, MAX_THREATS do
        local widget = self._widgets_by_name["compass_threat_" .. i]
        set_content(widget, "visible", false)
        set_content(widget, "text", "")
        set_content(widget, "distance", "")
    end
end

function BallHammerThreatHud:_update_compass(visible_compass, dt)
    local background = self._widgets_by_name.compass
    set_content(background, "visible", visible_compass)
    if not visible_compass then
        self:_clear_compass()
        return
    end

    local camera = self._parent and self._parent.player_camera and self._parent:player_camera()
    if not camera then
        self:_clear_compass()
        return
    end
    local camera_position = ScriptCamera.position(camera)
    if not camera_position then
        self:_clear_compass()
        return
    end
    local rotation = Camera.local_rotation(camera)
    local forward = Quaternion.forward(rotation)
    forward.z = 0
    forward = Vector3.normalize(forward)
    local right = Vector3.cross(forward, Vector3.up())
    local display = self._display_threats
    local count = 0
    for i = 1, #self._selected_threats do
        local candidate = self._selected_threats[i]
        local position = candidate.position_box and boxed_position(candidate.position_box)
            or unit_position(candidate.unit)
        if position then
            local delta = position - camera_position
            local height = delta.z
            delta.z = 0
            delta = Vector3.normalize(delta)
            local angle = math.atan2(Vector3.dot(right, delta), Vector3.dot(forward, delta))
            local raw_x = angle / math.pi * COMPASS_HALF
            local key = candidate.unit or candidate.position_box
            local motion = self._compass_motion[key]
            if not motion then
                motion = { x = raw_x }
                self._compass_motion[key] = motion
            end
            local rear = math.abs(raw_x) >= COMPASS_HALF * COMPASS_REAR_THRESHOLD
            if rear then
                motion.rear_side = motion.rear_side or (raw_x < 0 and -1 or 1)
            else
                motion.rear_side = raw_x < 0 and -1 or 1
            end
            local target_x = rear and motion.rear_side * COMPASS_HALF or raw_x
            if motion_enabled() then
                local alpha = 1 - math.exp(-math.max(0, dt or 0) / COMPASS_MOTION_DURATION)
                motion.x = motion.x + (target_x - motion.x) * alpha
            else
                motion.x = target_x
            end
            count = count + 1
            local item = display[count]
            if not item then
                item = {}
                display[count] = item
            end
            item.candidate = candidate
            item.x = motion.x
            item.focused = candidate == self._selected_threats[1]
            item.height = height
        end
    end
    for i = count + 1, #display do display[i] = nil end
    table.sort(display, function(a, b) return a.x < b.x end)
    local threat_count = self._threat_count or count
    set_content(background, "summary", string.format("%d THREAT%s", threat_count,
        threat_count == 1 and "" or "S"))

    for i = 1, count do
        local item = display[i]
        local candidate = item.candidate
        local widget = self._widgets_by_name["compass_threat_" .. i]
        local arrow = item.height > 2 and "^" or item.height < -2 and "v" or ""
        if widget.content.base_label ~= candidate.label or widget.content.arrow ~= arrow then
            set_content(widget, "base_label", candidate.label)
            set_content(widget, "arrow", arrow)
            local name, distance = candidate.label:match("^(.*) (%d+m)$")
            set_content(widget, "name", (name or candidate.label) .. arrow)
            set_content(widget, "range", distance or "")
        end
        set_content(widget, "text", item.focused and widget.content.name or "")
        set_content(widget, "distance", item.focused and widget.content.range or "")
        set_content(widget, "visible", true)
        -- A sub-pixel shift is not worth redrawing the cached text for.
        if math.abs(widget.offset[1] - item.x) > 0.25 then
            widget.offset[1] = item.x
            widget.dirty = true
        end
        widget.offset[2] = 0
        widget.style.text.offset[1] = 0
        widget.style.distance.offset[1] = 0
        local source = candidate.active and TONE_COLORS.active or TONE_COLORS.danger
        local center_fade = math.abs(item.x) < COMPASS_HALF * 0.25 and 0.72 or 1
        local edge_fade = 1 - math.max(0, math.abs(item.x) / COMPASS_HALF - 0.8) * 2.5
        local alpha = math.max(0.35, center_fade * edge_fade)
            * (self._opacity_alpha or 1)
        set_color(widget, widget.style.pip.text_color, source, alpha)
        set_color(widget, widget.style.text.text_color,
            THREAT_TEXT_COLOR, alpha)
        set_color(widget, widget.style.distance.text_color, THREAT_DISTANCE_COLOR, alpha)
    end
    for i = count + 1, MAX_THREATS do
        set_content(self._widgets_by_name["compass_threat_" .. i], "visible", false)
    end
end

local function player_sort(a, b)
    if a.local_player ~= b.local_player then return a.local_player end
    return a.name < b.name
end

local function player_state(player, unit, unit_data, visual_loadout)
    if not alive(unit) or player.unit_is_alive and not player:unit_is_alive() then
        return "DEAD", "danger"
    end
    local disabled = unit_data and unit_data:read_component("disabled_character_state")
    if disabled and disabled.is_disabled then
        local kind = disabled.disabling_type
        return kind and tostring(kind):gsub("_", " "):upper() or "DISABLED", "danger"
    end
    local inventory = unit_data and unit_data:read_component("inventory")
    if inventory and visual_loadout
        and PlayerUnitVisualLoadout.slot_equipped(inventory, visual_loadout, "slot_luggable") then
        return "OBJECTIVE", "active"
    end
    return "READY", "ready"
end

function BallHammerThreatHud:_refresh_players(visible_players)
    set_content(self._widgets_by_name.player_header, "visible", visible_players)
    if not visible_players then
        for i = 1, MAX_PLAYERS do
            set_content(self._widgets_by_name["player_" .. i], "visible", false)
        end
        return
    end
    local manager = Managers.player
    local players = manager and manager:players()
    local local_player = manager and manager:local_player(1)
    local camera = self._parent and self._parent.player_camera and self._parent:player_camera()
    local camera_position = camera and ScriptCamera.position(camera)
    local candidates = self._player_candidates
    local count = 0
    for _, player in pairs(players or {}) do
        count = count + 1
        local item = candidates[count]
        if not item then
            item = {}
            candidates[count] = item
        end
        item.player = player
        item.name = player.name and player:name() or "Player"
        item.local_player = player == local_player
    end
    for i = count + 1, #candidates do candidates[i] = nil end
    table.sort(candidates, player_sort)

    local shown = math.min(count, MAX_PLAYERS)
    for i = 1, shown do
        local item = candidates[i]
        local player = item.player
        local unit = player.player_unit
        local health = extension(unit, "health_system")
        local toughness = extension(unit, "toughness_system")
        local unit_data = extension(unit, "unit_data_system")
        local visual_loadout = extension(unit, "visual_loadout_system")
        local ability = extension(unit, "ability_system")
        local health_value = health and health.current_health_percent
            and percent(health:current_health_percent()) or 0
        local toughness_value = toughness and toughness.current_toughness_percent
            and percent(toughness:current_toughness_percent()) or 0
        local ammo_value = 100
        if unit_data and unit_data.has_component and unit_data:has_component("slot_secondary") then
            local slot = unit_data:read_component("slot_secondary")
            local current = (slot.current_ammunition_reserve or 0)
                + (Ammo.current_ammo_in_clips(slot) or 0)
            local maximum = (slot.max_ammunition_reserve or 0)
                + (Ammo.max_ammo_in_clips(slot) or 0)
            ammo_value = maximum > 0 and percent(current / maximum) or 100
        end
        local grenades = 0
        if ability and ability.remaining_ability_charges then
            grenades = ability:remaining_ability_charges("grenade_ability") or 0
        end
        local state, tone = player_state(player, unit, unit_data, visual_loadout)
        local profile = player.profile and player:profile()
        local archetype = profile and profile.archetype and profile.archetype.name or ""
        local class_name = CLASS_NAMES[archetype] or tostring(archetype):gsub("^%l", string.upper)
        local distance = 0
        local position = unit_position(unit)
        if camera_position and position then distance = Vector3.length(position - camera_position) end
        local widget = self._widgets_by_name["player_" .. i]
        set_content(widget, "visible", true)
        set_content(widget, "name", item.name)
        set_content(widget, "class", class_name)
        set_content(widget, "stats", string.format("HP %d  T %d  AMMO %d%%  G %d",
            health_value, toughness_value, ammo_value, grenades))
        set_content(widget, "state", item.local_player
            and (state == "READY" and "YOU" or state)
            or string.format("%s  %dm", state, math.floor(distance + 0.5)))
        local color = TONE_COLORS[tone] or TONE_COLORS.ready
        set_color(widget, widget.style.accent.color, color, self._opacity_alpha or 1)
        set_color(widget, widget.style.state.text_color, color, self._opacity_alpha or 1)
    end
    for i = shown + 1, MAX_PLAYERS do
        set_content(self._widgets_by_name["player_" .. i], "visible", false)
    end
end

function BallHammerThreatHud:update(dt, t, ui_renderer, render_settings, input_service)
    BallHammerThreatHud.super.update(self, dt, t, ui_renderer, render_settings, input_service)
    local enabled = mod.enabled == true and in_mission()
    local show_status, show_compass, compass_range, show_players, opacity = mod.get_hud_settings()
    show_status, show_compass, show_players = enabled and show_status,
        enabled and show_compass, enabled and show_players
    self:_apply_opacity(opacity)

    local threat = self._widgets_by_name.threat
    local threat_text = enabled and mod.get_threat_indicator() or nil
    set_content(threat, "text", threat_text or "")
    set_content(threat, "visible", threat_text ~= nil)

    if not enabled then
        self:_refresh_status(false)
        self:_update_compass(false)
        self:_refresh_players(false)
        return
    end

    if t < self._next_status_t - 1 then self._next_status_t = 0 end
    if t >= self._next_status_t then
        self._next_status_t = t + STATUS_INTERVAL
        self:_refresh_status(show_status)
    end

    if t < self._next_threat_scan_t - 1 then self._next_threat_scan_t = 0 end
    if t >= self._next_threat_scan_t then
        self._next_threat_scan_t = t + THREAT_SCAN_INTERVAL
        self:_refresh_threats(compass_range)
    end
    self:_update_compass(show_compass, dt)

    if t < self._next_player_t - 1 then self._next_player_t = 0 end
    if t >= self._next_player_t then
        self._next_player_t = t + PLAYER_INTERVAL
        self:_refresh_players(show_players)
    end
end

return BallHammerThreatHud
