-- Backups of account settings, item rules and mail recipients as text the
-- player can copy and paste. The text is "BagMarks:1:" and a table literal:
-- {key:value,...} with "strings", numbers, true and false. It is parsed here,
-- never run as code, and the result is checked like a save (Store:Import).
local _, A = ...
local Backup = { prefix = "BagMarks:", format = 1, maxDepth = 8, maxLength = 4000000 }
A.Backup = Backup

local function encodeString(text)
    -- Control characters and | would not survive an edit box.
    return '"' .. text:gsub('[%c|\\"]', function(char)
        if char == "\\" or char == '"' then return "\\" .. char end
        return string.format("\\%03d", char:byte())
    end) .. '"'
end

-- %.17g restores every number exactly and prints whole numbers plainly.
local function encodeNumber(number)
    return string.format("%.17g", number)
end

local function encode(value, out)
    local kind = type(value)
    if kind == "string" then out[#out + 1] = encodeString(value)
    elseif kind == "number" then out[#out + 1] = encodeNumber(value)
    elseif kind == "boolean" then out[#out + 1] = tostring(value)
    elseif kind == "table" then
        -- Sorted keys give the same text for the same settings.
        local keys = {}
        for key, entry in pairs(value) do
            local keyKind, entryKind = type(key), type(entry)
            if (keyKind == "string" or (keyKind == "number" and key == key and math.abs(key) < math.huge))
                and (entryKind == "string" or entryKind == "boolean" or entryKind == "table"
                    or (entryKind == "number" and entry == entry and math.abs(entry) < math.huge)) then
                keys[#keys + 1] = key
            end
        end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) == "number"
        end)
        out[#out + 1] = "{"
        for i, key in ipairs(keys) do
            if i > 1 then out[#out + 1] = "," end
            encode(key, out)
            out[#out + 1] = ":"
            encode(value[key], out)
        end
        out[#out + 1] = "}"
    end
end

-- The table in text, or nil when the text is not exactly one valid value.
local function decode(text)
    local pos, depth = 1, 0
    local function fail() error("invalid", 0) end
    local readValue
    local function readString()
        local parts = {}
        pos = pos + 1
        while true do
            local at = text:find('[\\"]', pos)
            if not at then fail() end
            parts[#parts + 1] = text:sub(pos, at - 1)
            if text:sub(at, at) == '"' then pos = at + 1; break end
            local escaped = text:sub(at + 1, at + 1)
            if escaped == "\\" or escaped == '"' then
                parts[#parts + 1] = escaped
                pos = at + 2
            else
                local code = tonumber(text:match("^%d%d%d", at + 1) or "")
                if not code or code > 255 then fail() end
                parts[#parts + 1] = string.char(code)
                pos = at + 4
            end
        end
        return table.concat(parts)
    end
    local function readTable()
        depth = depth + 1
        if depth > Backup.maxDepth then fail() end
        pos = pos + 1
        local result = {}
        if text:sub(pos, pos) == "}" then
            pos = pos + 1
        else
            while true do
                local key = readValue()
                if type(key) ~= "string" and type(key) ~= "number" then fail() end
                if text:sub(pos, pos) ~= ":" or result[key] ~= nil then fail() end
                pos = pos + 1
                result[key] = readValue()
                local separator = text:sub(pos, pos)
                pos = pos + 1
                if separator == "}" then break end
                if separator ~= "," then fail() end
            end
        end
        depth = depth - 1
        return result
    end
    function readValue()
        local char = text:sub(pos, pos)
        if char == "{" then return readTable() end
        if char == '"' then return readString() end
        if text:find("^true", pos) then pos = pos + 4; return true end
        if text:find("^false", pos) then pos = pos + 5; return false end
        local token = text:match("^%-?%d[%d%.]*[eE]?[%-+]?%d*", pos)
        local number = token and tonumber(token)
        if not number or number ~= number or math.abs(number) == math.huge then fail() end
        pos = pos + #token
        return number
    end
    -- Pasted text must never raise an error, whatever it holds.
    local ok, value = pcall(readValue)
    if ok and pos == #text + 1 then return value end
end
Backup.Decode = decode

function Backup.Encode(value)
    local out = {}
    encode(value, out)
    return table.concat(out)
end

-- Account settings and rules, and this character's mail preferences.
-- Item marks belong to item GUIDs on one character and are not included.
function Backup:Export()
    if A.readOnly then return end
    local guid = A.Rules:PlayerGUID()
    local data = { schema = A.schema, version = A.version, account = {} }
    -- Counts, professions and outstanding deliveries are live observations.
    for key, value in pairs(A.db) do
        if key ~= "roster" then data.account[key] = value end
    end
    if guid then
        data.character = { guid = guid, recipient = A.char.recipient ~= "" and A.char.recipient or nil,
            materialMarks = A.char.materialMarks, suggestRules = A.char.suggestRules,
            routeProfessions = A.char.routeProfessions, supplyStock = A.char.supplyStock, trackCleanup = A.char.trackCleanup }
    end
    return self.prefix .. self.format .. ":" .. self.Encode(data)
end

local damaged = "This backup is incomplete or damaged. Copy all of it again and paste it here."
local newer = "This backup comes from a newer version of BagMarks. Update BagMarks, then import it again."

-- The backup in text, checked like a save, or nil and a message for the player.
function Backup:Read(text)
    if type(text) ~= "string" or not A.Safe(text) then return nil, damaged end
    -- Line breaks from a text editor or chat are not part of the backup.
    text = text:gsub("[\r\n\t]", ""):match("^%s*(.-)%s*$")
    if text == "" then return nil, "Paste a BagMarks backup into the box first." end
    local format, body = text:match("^BagMarks:(%d+):(.*)$")
    if not format then return nil, "This text is not a BagMarks backup. Paste all of the text you copied, starting with BagMarks:" end
    if tonumber(format) > self.format then return nil, newer end
    local data = #body <= self.maxLength and decode(body)
    if tonumber(format) ~= self.format or type(data) ~= "table" or type(data.account) ~= "table"
        or type(data.schema) ~= "number" then
        return nil, damaged
    end
    if data.schema > A.schema then return nil, newer end
    if data.schema < A.schema then
        return nil, "This backup comes from an earlier version of BagMarks that this version cannot read."
    end
    local character = type(data.character) == "table" and data.character or nil
    return { account = A.Store:ReadAccount(data.account), character = character,
        hasTargets = type(data.account.targets) == "table", hasCrafters = type(data.account.crafters) == "table",
        version = type(data.version) == "string" and data.version:gsub("[%c|]", ""):sub(1, 20) or nil }
end

local function count(number, one, many)
    return number .. " " .. (number == 1 and one or many)
end

-- What an import replaces, for the confirmation.
function Backup:Describe(backup)
    local account, guid = backup.account, A.Rules:PlayerGUID()
    local function size(rules)
        local total = 0
        for _, bucket in pairs(A.Rules.buckets) do
            for _ in pairs(rules[bucket]) do total = total + 1 end
        end
        return total
    end
    local recipients, others = 0, 0
    for _ in pairs(account.mailRoutes) do recipients = recipients + 1 end
    local function addRecipients(rules)
        for _, bucket in pairs(A.Rules.buckets) do
            for _, rule in pairs(rules[bucket]) do if rule.to then recipients = recipients + 1 end end
        end
    end
    addRecipients(account.rules)
    for owner, rules in pairs(account.characterRules) do
        addRecipients(rules)
        if owner ~= guid then others = others + 1 end
    end
    local own = guid and account.characterRules[guid]
    local parts = { count(size(account.rules), "item rule", "item rules") .. " for all characters" }
    if own then parts[#parts + 1] = count(size(own), "rule", "rules") .. " for this character" end
    if others > 0 then parts[#parts + 1] = "rules for " .. count(others, "other character", "other characters") end
    parts[#parts + 1] = count(recipients, "mail recipient", "mail recipients")
    local list = #parts > 1 and table.concat(parts, ", ", 1, #parts - 1) .. " and " .. parts[#parts] or parts[1]
    local text = "This backup" .. (backup.version and (" from BagMarks " .. backup.version) or "") .. " has " .. list .. "."
        .. "\n\nImporting replaces the settings, item rules and mail recipients of every character on this account."
    if backup.hasTargets then
        local targets = 0
        for _, items in pairs(account.targets) do for _ in pairs(items) do targets = targets + 1 end end
        text = text .. "\n\nThis replaces all stock targets with " .. count(targets, "target", "targets")
            .. ". Bag counts and incoming deliveries are kept."
    else text = text .. "\n\nYour existing stock targets are kept." end
    if backup.hasCrafters then text = text .. " Preferred crafters are replaced." end
    if account.autoSellJunk then text = text .. "\n\nAutomatic selling will be on." end
    local character = backup.character
    if character and guid and character.guid ~= guid then
        text = text .. " This character keeps its own default recipient, because the backup was made on another character."
    end
    return text .. "\n\nYour marks and keybindings are kept. Imported rules mark only items you pick up afterward."
end
