-- DaylightUI replaces the bag, bank, vendor and mail windows. Its bags answer
-- Baganator's corner widget calls through a stand-in Baganator table, so the
-- Baganator adapter draws marks there. Blizzard's merchant window stays shown
-- out of sight while DaylightUI's NPC window shows the vendor, and Blizzard's
-- bank waits under a hidden frame while DaylightUI's bank shows the live one.
-- DaylightUI's Send page has its own To field, so BagMarks can't prepare
-- letters there. Its swap icon switches to Blizzard's mailbox.
local _, A = ...
local Daylight = {}
A.DaylightUI = Daylight

-- Whether Baganator's API belongs to DaylightUI's stand-in, not Baganator.
function Daylight:Shim()
    local stand = _G.Baganator
    return type(stand) == "table" and stand.DaylightUI == true
end

local function visible(name)
    local view = _G[name]
    if type(view) == "table" and type(view.IsVisible) == "function" and A.API:WindowVisible(view) then return view end
end

function Daylight:BankWindow()
    return visible("DaylightUIBank")
end

-- The NPC window shows the vendor page while a merchant is open.
function Daylight:VendorWindow()
    return visible("DaylightUINpc")
end
