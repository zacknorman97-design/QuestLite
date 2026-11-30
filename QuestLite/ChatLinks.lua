-- Readable quest links from Questie users.
-- Players running Questie send quest links that show up for everyone else as
-- plain text like "[[11] Making Repairs (91316)]". This turns them back into
-- real, clickable quest links: "[Making Repairs]" in the quest's difficulty
-- color, with the level and quest shown when you hover or click.

local ADDON, ns = ...
local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if not AddFilter then return end

-- "[[" level "] " title " (" questID ")]"; the level can carry a marker (11+, 60D, ...)
local PATTERN = "%[%[([^%]]-)%] (.-) %((%d+)%)%]"

local function Link(levelText, title, id)
    local level = tonumber(levelText:match("%d+")) or 0
    local c = ns.DifficultyColor and ns.DifficultyColor({ questID = tonumber(id), level = level }) or { r = 1, g = 0.82, b = 0 }
    return ("|cff%02x%02x%02x|Hquest:%s:%d|h[%s]|h|r"):format(
        math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255), id, level, title)
end

local function Filter(_, _, msg, ...)
    if not (ns.db and ns.db.chatLinks) or type(msg) ~= "string" then return false end
    if ns.IsSecret and ns.IsSecret(msg) then return false end
    if not msg:find("[[", 1, true) then return false end
    local ok, out = pcall(string.gsub, msg, PATTERN, Link)
    if ok and out ~= msg then return false, out, ... end
    return false
end

for _, event in ipairs({
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
}) do
    pcall(AddFilter, event, Filter)
end
