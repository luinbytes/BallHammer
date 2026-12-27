local UIRenderer = require("scripts/managers/ui/ui_renderer")
local UIFonts = require("scripts/managers/ui/ui_fonts")

local draw = {}
local text_options = {}

-- Darktide spends more time setting up each widget pass than drawing it, and gives every
-- marker its own layer, which stops the GPU from batching. One logic pass draws them all
-- on shared layers instead. `passes` must use centered rect and text styles.
function draw.collapse(widget, passes, base_layer)
    widget.content.ballhammer_draw = function(_, ui_renderer, style, content, position, size)
        local x, y = Vector3.to_elements(position)
        local width, height = Vector3.to_elements(size)
        x, y = x + width * 0.5, y + height * 0.5
        local scale = ui_renderer.scale
        for i = 1, #passes do
            local pass = passes[i]
            local visibility = pass.visibility_function
            if not visibility or visibility(content) then
                local pass_style = style[pass.style_id]
                local offset, pass_size = pass_style.offset, pass_style.size
                local w, h = pass_size[1], pass_size[2]
                local left, top = x + offset[1] - w * 0.5, y + offset[2] - h * 0.5
                local layer = base_layer + offset[3]
                if pass.pass_type == "rect" then
                    if pass_style.color[1] > 0 and w > 0 and h > 0 then
                        UIRenderer.draw_rect(
                            ui_renderer, Vector3(left, top, layer), Vector2(w, h), pass_style.color
                        )
                    end
                else
                    local text = content[pass.value_id]
                    if text ~= "" and pass_style.text_color[1] > 0 then
                        table.clear(text_options)
                        UIFonts.get_font_options_by_style(pass_style, text_options)
                        UIRenderer.script_draw_text(
                            ui_renderer, text, math.max(pass_style.font_size * scale, 1),
                            pass_style.font_type, Vector3(left * scale, top * scale, layer),
                            Vector2(w * scale, h * scale), pass_style.text_color, text_options
                        )
                    end
                end
            end
        end
    end
    widget.passes = { { pass_type = "logic", value_id = "ballhammer_draw", data = {} } }
end

return draw
