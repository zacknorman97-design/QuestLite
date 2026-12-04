-- /ql tipdebug: for the next 30 seconds, prints what happens to the tooltip
-- you hover (meant for the game's minimap quest giver blips), so tooltip
-- problems can be tracked down.

local ADDON, ns = ...
local untilTime = 0
local function On() return GetTime() < untilTime end
local function S(v)
    if v == nil then return "nil" end
    if ns.IsSecret and ns.IsSecret(v) then return "<secret>" end
    return (tostring(v):gsub("|T.-|t", "[i]"):gsub("|A.-|a", "[a]"))
end
local function Lines(tt)
    local name = tt:GetName()
    local out = {}
    for i = 1, math.min(tt:NumLines(), 6) do
        local fs = name and _G[name .. "TextLeft" .. i]
        out[#out + 1] = i .. "=" .. S(fs and fs:GetText()):sub(1, 40)
    end
    return table.concat(out, " / ")
end
local function Owner(tt)
    local o = tt:GetOwner()
    if not o then return "none" end
    local p = o.GetParent and o:GetParent()
    local function N(f) return f and S(f.GetName and f:GetName() or (f.GetDebugName and f:GetDebugName()) or "?") or "nil" end
    return ("%s < %s%s"):format(N(o), N(p), (o == Minimap or p == Minimap) and " [minimap]" or "")
end
local last
local function Note(what, tt)
    if not On() then return end
    local line = ("%s | owner %s | %d lines | %s"):format(what, Owner(tt), tt:NumLines(), Lines(tt))
    if line == last then return end
    last = line
    ns.Print("|cffffff00tip|r " .. line)
end

function ns.StartTipDebug()
    untilTime, last = GetTime() + 30, nil
    ns.Print("tooltip logging on for 30 seconds: hover a quest giver \"!\" on your minimap.")
end

for _, m in ipairs({ "SetText", "AddLine", "SetOwner", "SetUnit", "SetMinimapMouseover", "ProcessInfo", "SetTooltipData" }) do
    if type(GameTooltip[m]) == "function" then
        hooksecurefunc(GameTooltip, m, function(tt, a) Note(m .. "(" .. S(a):sub(1, 30) .. ")", tt) end)
    end
end
GameTooltip:HookScript("OnShow", function(tt) Note("OnShow", tt) end)
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    for kind, id in pairs(Enum.TooltipDataType) do
        if type(id) == "number" then
            pcall(TooltipDataProcessor.AddTooltipPostCall, id, function(tt, data)
                if tt == GameTooltip then Note("data:" .. kind, tt) end
            end)
        end
    end
end
