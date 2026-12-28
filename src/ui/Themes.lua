-- The preview and live marks use the same art, sizes and colors.
local _, A = ...
A.IconSizes = { { "corner", "Small corner" }, { "medium", "Medium corner" }, { "full", "Full item icon" } }
A.iconSizeLabels = {}
for _, option in ipairs(A.IconSizes) do A.iconSizeLabels[option[1]] = option[2] end
-- Where small and medium marks sit on the item icon. Full-size marks cover it.
A.IconPositions = { { "TOPLEFT", "Top left" }, { "TOPRIGHT", "Top right" }, { "CENTER", "Center" },
    { "BOTTOMLEFT", "Bottom left" }, { "BOTTOMRIGHT", "Bottom right" } }
A.iconPositionLabels = {}
for _, option in ipairs(A.IconPositions) do A.iconPositionLabels[option[1]] = option[2] end

-- Anchor a mark at the chosen position, inset from the icon's edges.
function A.PlaceIcon(texture, host, inset)
    local position = A.db.iconPosition
    local x = position:find("LEFT") and inset or position:find("RIGHT") and -inset or 0
    local y = position:find("TOP") and -inset or position:find("BOTTOM") and inset or 0
    texture:SetPoint(position, host, position, x, y)
end

function A.MediumMarkSize(extent)
    return math.min(26, math.max(1, extent - 1), math.max(16, math.floor(extent * .65 + .5)))
end
local gold, red, blue, violet, green = { 1, .82, .22 }, { 1, .39, .32 }, { .33, .76, 1 }, { .82, .49, 1 }, { .38, .89, .44 }
-- Auction House is money green, or coin gold where green already means another mark.
-- Player Bank is teal, or orange where a theme already uses teal or green nearby.
-- Bank Character is pink, or white where a theme already uses pink or red nearby.
local coin, teal, orange = { 1, .8, .3 }, { .25, .88, .8 }, { 1, .6, .25 }
local pink, white = { 1, .56, .82 }, { .95, .95, .95 }
A.Themes = {
    Classic = { locked = { 1, .78, .25 }, junk = { .88, .53, .47 }, mail = { .93, .84, .65 }, disenchant = { .86, .71, .94 }, auction = { .6, .86, .55 }, bank = { .58, .84, .86 }, bankAlt = { 1, .7, .82 } },
    Minimal = { locked = { .95, .95, .95 }, junk = { .65, .65, .65 }, mail = { .8, .8, .8 }, disenchant = { .9, .9, .9 }, auction = { .75, .75, .75 }, bank = { .85, .85, .85 }, bankAlt = { .7, .7, .7 } },
    Colorful = { locked = gold, junk = red, mail = blue, disenchant = violet, auction = green, bank = teal, bankAlt = pink },
    Heraldry = { art = "Heraldry", locked = { 1, .83, .35 }, junk = { 1, .46, .39 }, mail = { .5, .74, 1 }, disenchant = violet, auction = green, bank = teal, bankAlt = pink },
    Runic = { art = "Runic", locked = { .76, .64, 1 }, junk = { 1, .46, .63 }, mail = { .45, .96, 1 }, disenchant = { 1, .84, .43 }, auction = { .5, 1, .55 }, bank = orange, bankAlt = white },
    Workshop = { art = "Workshop", locked = { 1, .78, .46 }, junk = { .95, .51, .31 }, mail = { .69, .89, .88 }, disenchant = violet, auction = green, bank = { .55, .7, 1 }, bankAlt = pink },
    Ledger = { art = "Ledger", locked = { .57, .96, .69 }, junk = { 1, .46, .4 }, mail = { .59, .81, 1 }, disenchant = violet, auction = coin, bank = orange, bankAlt = pink },
    Nautical = { art = "Nautical", locked = { .69, .93, 1 }, junk = { 1, .67, .45 }, mail = { .47, .95, .76 }, disenchant = violet, auction = coin, bank = { 1, .62, .85 }, bankAlt = white },
    Postage = { art = "Postage", locked = { 1, .85, .59 }, junk = { 1, .55, .56 }, mail = { .81, .76, 1 }, disenchant = { .55, .92, .77 }, auction = coin, bank = { .5, .78, 1 }, bankAlt = white },
    Border = { texture = "Border", fullSize = true, locked = gold, junk = red, mail = blue, disenchant = violet, auction = green, bank = teal, bankAlt = pink },
    Circles = { texture = "Circles", locked = gold, junk = red, mail = blue, disenchant = violet, auction = green, bank = teal, bankAlt = pink },
    Letters = { art = "Letters", locked = gold, junk = red, mail = blue, disenchant = violet, auction = green, bank = teal, bankAlt = pink },
}
A.themeOrder = { "Classic", "Minimal", "Colorful", "Heraldry", "Runic", "Workshop", "Ledger", "Nautical", "Postage", "Border", "Circles", "Letters" }
local paths = { locked = "Lock", junk = "Junk", mail = "Mail", disenchant = "Disenchant", auction = "Auction", bank = "Bank", bankAlt = "BankAlt" }

function A.MarkSize()
    return A.Themes[A.db.theme].fullSize and "full" or A.db.iconSize
end

function A.MarkAlpha(size, theme)
    return size == "full" and not A.Themes[theme].fullSize and .6 or 1
end

function A.PaintIcon(texture, state, theme, muted)
    -- An explicit theme paints settings previews without changing the selection.
    local palette = A.Themes[theme or A.db.theme]
    local r, g, b = unpack(palette[state])
    local file = palette.texture or (palette.art or "") .. paths[state]
    texture:SetTexture("Interface\\AddOns\\" .. A.name .. "\\Media\\" .. file .. ".tga")
    if muted then
        -- Keep a hint of the mark's hue, but grey and dim it so a stack the
        -- helpers are skipping does not look ready to sell or mail.
        local grey = r * .3 + g * .59 + b * .11
        r, g, b = (grey + (r - grey) * .3) * .8, (grey + (g - grey) * .3) * .8, (grey + (b - grey) * .3) * .8
    end
    texture:SetVertexColor(r, g, b, 1)
end

function A.CycleTheme()
    for i, name in ipairs(A.themeOrder) do
        if name == A.db.theme then A.SetOption("theme", A.themeOrder[i % #A.themeOrder + 1]); return end
    end
end
