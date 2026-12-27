-- Shared stand-ins for the parts of Darktide's UI that the marker templates draw with.
local mocks = { rects = {}, texts = {} }

math.clamp = math.clamp or function(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end
table.clear = table.clear or function(value) for key in pairs(value) do value[key] = nil end end

function mocks.deep_clone(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = mocks.deep_clone(item) end
    return copy
end

Camera = Camera or {}
Camera.vertical_fov = Camera.vertical_fov or function() return mocks.fov or 1 end
Vector2 = Vector2 or function(x, y) return { x = x, y = y } end

package.preload["scripts/managers/ui/ui_renderer"] = function()
    return {
        draw_rect = function(_, position, size, color)
            local x, y, z = Vector3.to_elements(position)
            mocks.rects[#mocks.rects + 1] = {
                x = x, y = y, layer = z, width = size.x, height = size.y, color = color,
            }
        end,
        script_draw_text = function(_, text, font_size, _, position, size, color, options)
            local x, y, z = Vector3.to_elements(position)
            mocks.texts[#mocks.texts + 1] = {
                text = text, x = x, y = y, layer = z, width = size.x, height = size.y,
                font_size = font_size, color = color, shadow = options.shadow,
            }
        end,
    }
end
package.preload["scripts/managers/ui/ui_fonts"] = function()
    return { get_font_options_by_style = function(style, options)
        options.shadow = style.drop_shadow
        return options
    end }
end

-- The game gives every widget its own copy of the pass styles.
function mocks.styles(definition)
    local styles = {}
    for _, pass in ipairs(definition) do
        if pass.style_id then styles[pass.style_id] = mocks.deep_clone(pass.style) end
    end
    return styles
end

function mocks.draw(widget, ui_renderer)
    mocks.rects, mocks.texts = {}, {}
    widget.content.ballhammer_draw(nil, ui_renderer or { scale = 1, inverse_scale = 1 },
        widget.style, widget.content, Vector3(widget.offset[1], widget.offset[2], 7), Vector3(0, 0, 0))
    return mocks.rects, mocks.texts
end

return mocks
