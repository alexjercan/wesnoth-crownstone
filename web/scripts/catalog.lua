-- Print the shop catalog as JSON for the website build (src/site/data/catalog.ts).
-- Usage: lua web/scripts/catalog.lua lua/shop_catalog.lua
local catalog = dofile(arg[1])

local function quote(value)
    local text = tostring(value):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n")
    return '"' .. text .. '"'
end

local rows = {}
for _, entry in ipairs(catalog.items) do
    local ingredients = {}
    if entry.recipe then
        for _, part in ipairs(entry.recipe.ingredients) do
            ingredients[#ingredients + 1] = "[" .. quote(part.id) .. "," .. part.count .. "]"
        end
    end
    rows[#rows + 1] = "{" .. table.concat({
        '"id":' .. quote(entry.id),
        '"name":' .. quote(entry.name),
        '"category":' .. quote(entry.category),
        '"price":' .. (entry.purchase_gold or entry.recipe.total_gold),
        '"fee":' .. (entry.recipe and entry.recipe.fee_gold or "null"),
        '"ingredients":[' .. table.concat(ingredients, ",") .. "]",
        '"text":' .. quote(entry.effect_text),
        '"duplicate":' .. (entry.duplicate_note and quote(entry.duplicate_note) or "null"),
    }, ",") .. "}"
end
print("[" .. table.concat(rows, ",\n") .. "]")
