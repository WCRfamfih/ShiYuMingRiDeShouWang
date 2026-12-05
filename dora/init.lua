local Dora = require("Dora")

local reason = Dora.GodotNode.getUnsupportedReason()
assert(reason == "", reason)

local game = assert(Dora.GodotNode("game.pck", "", 1280, 800, 3),
    "无法打开游戏资源，请确认 game.pck 与 init.lua 位于同一目录。")
game:addTo(Dora.Director.ui)

-- v1.10.2 forwards SDL names unchanged. Godot accepts these keys by name.
local aliases = {
    Return = "Enter", PrintScreen = "Print", Application = "Menu",
    ["!"] = "Exclam", ['"'] = "QuoteDbl", ["#"] = "NumberSign",
    ["%"] = "Percent", ["$"] = "Dollar", ["&"] = "Ampersand", ["'"] = "Apostrophe",
    ["("] = "ParenLeft", [")"] = "ParenRight", ["*"] = "Asterisk", ["+"] = "Plus",
    [","] = "Comma", ["-"] = "Minus", ["."] = "Period", ["/"] = "Slash",
    [":"] = "Colon", [";"] = "Semicolon", ["<"] = "Less", ["="] = "Equal",
    [">"] = "Greater", ["?"] = "Question", ["@"] = "At", ["["] = "BracketLeft",
    ["\\"] = "BackSlash", ["]"] = "BracketRight", ["^"] = "AsciiCircum",
    ["_"] = "UnderScore", ["`"] = "QuoteLeft",
}
local function forwardAlias(key, pressed)
    if game.running and aliases[key] then game:sendKey(aliases[key], pressed) end
end
game:slot("KeyDown", function(key) forwardAlias(key, true) end)
game:slot("KeyUp", function(key) forwardAlias(key, false) end)

-- The bridge handles clicks but has no wheel hook. Preserve scrollable settings.
game:slot("MouseWheel", function(delta)
    if not game.running then return end
    local mouse, window = Dora.Mouse.position, Dora.App.visualSize
    local view, viewport = Dora.View.size, game.viewportSize
    local x = (mouse.x / window.width - 0.5) * view.width / game.scaleX + viewport.width / 2
    local y = (mouse.y / window.height - 0.5) * view.height / game.scaleY + viewport.height / 2
    local function scroll(steps, positive, negative)
        local button = steps > 0 and positive or negative
        for _ = 1, math.abs(steps) do
            game:sendPointer(x, y, button, true)
            game:sendPointer(x, y, button, false)
        end
    end
    scroll(delta.y, 4, 5)
    scroll(delta.x, 7, 6)
end)

-- GodotNode forwards pointer, keyboard and controller events in local coordinates.
-- Scale the sprite with the host window so Godot retains its game/UI coordinates.
local ready = false
game:schedule(function()
    if not game.running and game.lastError ~= "" then
        if game.lastError:find("Godot project requested quit", 1, true) then
            Dora.App:shutdown()
        else
            print("Dora / Godot: " .. game.lastError)
            game:removeFromParent()
        end
        return true
    end
    local view = Dora.View.size
    local viewport = game.viewportSize
    if viewport.width > 0 and viewport.height > 0 then
        local scale = math.min(view.width / viewport.width, view.height / viewport.height)
        game.scaleX, game.scaleY = scale, scale
    end
    if game.running and not ready then
        ready = true
        print("时与明日的守望 / Godot ready")
    end
    return false
end)
