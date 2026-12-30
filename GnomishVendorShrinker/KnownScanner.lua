
local tip = CreateFrame("GameTooltip")
tip:SetOwner(WorldFrame, "ANCHOR_NONE")

local lcache = {}
for i=1,40 do
	lcache[i] = tip:CreateFontString()
	-- lcache[i]:SetFontObject(GameFontNormal)
	tip:AddFontStrings(lcache[i], tip:CreateFontString())
end

local knowns = setmetatable({}, {__index = function(t, i)
	tip:ClearLines()
	if not tip:IsOwned(WorldFrame) then tip:SetOwner(WorldFrame, "ANCHOR_NONE") end
	tip:SetHyperlink(i)
	for line=1,math.min(tip:NumLines(), #lcache) do
		if lcache[line]:GetText() == ITEM_SPELL_KNOWN then
			t[i] = true
			return true
		end
	end
end})

GVS_SCANNER = knowns
