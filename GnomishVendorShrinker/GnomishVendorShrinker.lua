
local NUMROWS, ICONSIZE, GAP, SCROLLSTEP = 14, 17, 4, 5
local knowns = GVS_SCANNER
GVS_SCANNER = nil


local GVS = CreateFrame("frame", "GVSFrame", MerchantFrame)
GVS:SetWidth(315)
GVS:SetHeight(294)
GVS:SetPoint("TOPLEFT", 10, -66)
GVS:SetScript("OnEvent", function(self, event, ...)
	if self[event] then
		return self[event](self, event, ...)
	end
end)
GVS:Hide()


local function OnDrop(self)
	MerchantItemButton_OnClick(self, "LeftButton")
end


local function OnClick(self, button)
	if CursorHasItem() then return OnDrop(self) end
	if IsAltKeyDown() and not self.extendedCost then self:BuyItem(true)
	elseif IsModifiedClick() then HandleModifiedItemClick(GetMerchantItemLink(self:GetID()))
	else self:BuyItem() end
end

local function GetLink(index)
	local link = GetMerchantItemLink(index)
	if link then return link end
	local id = GetMerchantItemID(index)
	if id then return C_Item.GetItemLinkCache(id) end
end

local function GetCosts(index)
	local honor, conquest = 0, 0
	local costs = {}
	local complete = true
	for i=1,GetMerchantItemCostInfo(index) or 0 do
		local texture, amount, link, name = GetMerchantItemCostItem(index, i)
		if not texture or not amount or amount < 1 or not (link or name) then complete = false end
		local currency = link and tonumber(link:match("currency:(%d+)"))
		if currency == HONOR_CURRENCY or (name and name == GetCurrencyInfo(HONOR_CURRENCY)) then
			honor = honor + (amount or 0)
		elseif currency == CONQUEST_CURRENCY or (name and name == GetCurrencyInfo(CONQUEST_CURRENCY)) then
			conquest = conquest + (amount or 0)
		end
		costs[i] = tostring(link or name or texture)..":"..tostring(amount)
	end
	return honor, conquest, complete and table.concat(costs, "|") or ""
end

local function CanPurchase(link, allowed, honor, conquest)
	if allowed ~= false then return true end
	if not link then return false end
	local requirementType, requiredRating = C_Item.GetRequiredPVPRating(link, honor, conquest)
	if requirementType == nil then return false end
	if requirementType == Enum.ItemRequirementType.Removed then return true end
	if type(requiredRating) ~= "number" then return false end
	if requirementType == Enum.ItemRequirementType.Battleground then
		return (C_PvP.GetRatedBattlegroundRating() or 0) >= requiredRating
	elseif requirementType == Enum.ItemRequirementType.Arena then
		return math.max(C_PvP.GetArenaRating(1) or 0, C_PvP.GetArenaRating(2) or 0) >= requiredRating
	end
	return false
end

local function GetOffer(row)
	if not row:IsVisible() or MerchantFrame.selectedTab ~= 1 then return end
	local id = row:GetID()
	if id < 1 or id > GetMerchantNumItems() then return end
	local link = GetLink(id)
	if not link or link ~= row.link then return end
	local _, _, price, count, available, _, extended = GetMerchantItemInfo(id)
	if not price or price ~= (row.price or 0) or not count or count < 1 or count ~= row.count then return end
	if not available or available == 0 or (not not extended) ~= (not not row.extendedCost) then return end
	local _, allowed = GetMerchantItemInfoEx(id)
	local honor, conquest, costs = 0, 0
	if extended then
		honor, conquest, costs = GetCosts(id)
		if costs == "" or costs ~= row.costs then return end
	end
	if not CanPurchase(link, allowed, honor, conquest) then return end
	local unitsPerPurchase = not extended and price > 0 and count or 1
	local maxPurchase = math.floor((GetMerchantItemMaxStack(id) or 0) / unitsPerPurchase)
	if maxPurchase < 1 then return end
	local limit = math.max(1, math.floor(250 / count))
	if available > 0 then limit = math.min(limit, available) end
	if price > 0 then limit = math.min(limit, math.floor(GetMoney() / price)) end
	if extended or (GnomishVendorShrinkerDB and GnomishVendorShrinkerDB.confirm and price * limit >= MERCHANT_HIGH_PRICE_COST) then
		limit = math.min(limit, maxPurchase)
	end
	return id, count, maxPurchase, limit, unitsPerPurchase
end

local function PopoutOnClick(self)
	local row = self:GetParent()
	local id, count, _, limit = GetOffer(row)
	if not id or limit < 1 then return end
	self.offerID, self.offerLink, self.offerPrice, self.offerCount, self.offerCosts = id, row.link, row.price, count, row.costs
	OpenStackSplitFrame(limit, self, "LEFT", "RIGHT")
end

local pending

local function CancelOffer(row)
	if pending and (not row or row == pending.row) then
		local data = pending
		pending = nil
		StaticPopup_Hide(data.dialog, data)
	end
end

local function AcceptOffer(frame)
	local data = frame.data
	if not data or data ~= pending or frame.which ~= data.dialog or not frame:IsShown() then return end
	if data.exchange and not frame.button1:IsEnabled() then return end
	pending = nil
	local row = data.row
	local id, count, maxPurchase, limit, unitsPerPurchase = GetOffer(row)
	if not id or id ~= data.index or data.link ~= row.link or data.pack ~= count or data.price ~= row.price
		or data.costs ~= row.costs or data.quantity > limit or data.quantity > maxPurchase
		or data.merchant ~= UnitGUID("npc") or CursorHasItem() then return end
	BuyMerchantItem(id, data.quantity * unitsPerPurchase)
end

local function MakeDialog(key)
	local original = StaticPopupDialogs[key]
	local dialog = {}
	for k, v in pairs(original) do dialog[k] = v end
	dialog.OnAccept = AcceptOffer
	dialog.OnHide = function(frame, ...)
		if pending == frame.data then pending = nil end
		if original.OnHide then original.OnHide(frame, ...) end
	end
	if dialog.hasMoneyFrame then
		dialog.OnShow = function(frame)
			MoneyFrame_Update(frame.moneyFrame, frame.data.total)
		end
	elseif dialog.hasEditBox then
		dialog.EditBoxOnEnterPressed = function(box)
			local frame = box:GetParent()
			if frame.button1:IsEnabled() then
				AcceptOffer(frame)
				frame:Hide()
			end
		end
	end
	local name = "GVS_"..key
	StaticPopupDialogs[name] = dialog
	return name
end

local highCost = MakeDialog("CONFIRM_HIGH_COST_ITEM")
local tokenCost = MakeDialog("CONFIRM_PURCHASE_TOKEN_ITEM")
local exchange = MakeDialog("CONFIRM_EXCHANGE_LEGENDARY_ITEM")

local function ConfirmOffer(row, quantity, confirm)
	local index = row:GetID()
	local data = {row = row, index = index, link = row.link, price = row.price, pack = row.count, costs = row.costs,
		quantity = quantity, count = row.count * quantity, merchant = UnitGUID("npc"), total = (row.price or 0) * quantity}
	local text = data.count > 1 and string.format(ITEM_QUANTITY_TEMPLATE, data.count, row.link) or row.link
	data.dialog = highCost
	if row.extendedCost then
		data.exchange = tonumber(row.link:match("item:(%d+)")) == 104020
		local needsPrompt = confirm or data.exchange
		local parts = {}
		for i=1,GetMerchantItemCostInfo(index) or 0 do
			local texture, amount, link, name = GetMerchantItemCostItem(index, i)
			if not amount or amount < 1 then return end
			if link and link:find("item:", 1, true) then
				local quality = select(3, GetItemInfo(link))
				if not quality or quality < 0 then return end
				if quality > ITEM_QUALITY_UNCOMMON then needsPrompt = true end
				parts[i] = string.format(ITEM_QUANTITY_TEMPLATE, amount * quantity, link)
			elseif name or (link and link:find("currency:", 1, true)) then
				needsPrompt = true
				local icon = texture and ("|T"..texture..":0:0:0:-1|t ") or ""
				parts[i] = icon..string.format(CURRENCY_QUANTITY_TEMPLATE, amount * quantity, name or link)
			else
				return
			end
		end
		if #parts == 0 then return end
		if not needsPrompt then return BuyMerchantItem(index, quantity) end
		if data.total > 0 then parts[#parts+1] = GetMoneyString(data.total) end
		text = table.concat(parts, LIST_DELIMITER)
		local name, _, quality = GetItemInfo(row.link)
		if not name or not quality or quality < 0 then return end
		local r, g, b = GetItemQualityColor(quality)
		data.texture, data.name, data.color = row.texture, name, {r, g, b, 1}
		data.dialog = data.exchange and exchange or tokenCost
	end
	pending = data
	if not StaticPopup_Show(data.dialog, text, "", data) then pending = nil end
end

local function Purchase(row, quantity)
	local id, count, maxPurchase, limit, unitsPerPurchase = GetOffer(row)
	if not id or not quantity or quantity < 1 or quantity > limit or quantity ~= math.floor(quantity) or CursorHasItem() then return end
	CancelOffer()
	local confirm = GnomishVendorShrinkerDB and GnomishVendorShrinkerDB.confirm
	if row.extendedCost or (confirm and (row.price or 0) * quantity >= MERCHANT_HIGH_PRICE_COST) then
		return ConfirmOffer(row, quantity, confirm)
	end
	local link, price = row.link, row.price
	while quantity > 0 do
		local batch = math.min(maxPurchase, quantity)
		BuyMerchantItem(id, batch * unitsPerPurchase)
		quantity = quantity - batch
		if quantity > 0 then
			local nextID, _, nextBatch, nextLimit = GetOffer(row)
			if id ~= nextID or row.link ~= link or row.price ~= price or row.count ~= count or row.extendedCost or quantity > nextLimit then return end
			maxPurchase = nextBatch
		end
	end
end

local function BuyItem(self, fullstack)
	if not fullstack then return Purchase(self, 1) end
	local id, count, _, limit = GetOffer(self)
	if not id or limit < 1 then return end
	local stack = select(8, GetItemInfo(self.link))
	if stack then Purchase(self, math.min(limit, math.max(1, math.floor(stack / count)))) end
end

local function PopoutSplitStack(self, qty)
	local row = self:GetParent()
	if self.offerID ~= row:GetID() or self.offerLink ~= row.link or self.offerPrice ~= row.price or self.offerCount ~= row.count or self.offerCosts ~= row.costs then return end
	self.offerID = nil
	Purchase(row, qty)
end


local function OnEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetMerchantCostItem(self.index, self.itemIndex)
end


local function OnLeave()
	GameTooltip:Hide()
	ResetCursor()
end


local function GSC(cash)
	if not cash then return end
	local g, s, c = floor(cash/10000), floor((cash/100)%100), cash%100
	if g > 0 and s == 0 and c == 0 then return string.format(" |cffffd700%d", g)
	elseif g > 0 and c == 0 then return string.format(" |cffffd700%d.|cffc7c7cf%02d", g, s)
	elseif g > 0 then return string.format(" |cffffd700%d.|cffc7c7cf%02d.|cffeda55f%02d", g, s, c)
	elseif s > 0 and c == 0 then return string.format(" |cffc7c7cf%d", s)
	elseif s > 0 then return string.format(" |cffc7c7cf%d.|cffeda55f%02d", s, c)
	else return string.format(" |cffeda55f%02d", c) end
end


local function SetValue(self, text, icon)
	self.text:SetText(text)
	self.icon:SetTexture(icon)
	self.icon:SetPoint("RIGHT")
	self.text:SetPoint("RIGHT", self.icon, "LEFT", -GAP/2, 0)
	self:Show()
end


local function GetAltCurrencyFrame(frame)
	for i,v in ipairs(frame.altframes) do if not v:IsShown() then return v end end

	local anchor = #frame.altframes > 0 and frame.altframes[#frame.altframes].text
	local f = CreateFrame('Frame', nil, frame)
	f:SetWidth(ICONSIZE) f:SetHeight(ICONSIZE)
	f:SetPoint("RIGHT", anchor or frame.ItemPrice, "LEFT")

	f.icon = f:CreateTexture()
	f.icon:SetWidth(ICONSIZE) f.icon:SetHeight(ICONSIZE)

	f.text = f:CreateFontString(nil, nil, "NumberFontNormalSmall")

	f.SetValue = SetValue

	f:EnableMouse(true)
	f:SetScript("OnEnter", OnEnter)
	f:SetScript("OnLeave", OnLeave)

	table.insert(frame.altframes, f)
	return f
end


local function AddAltCurrency(frame, i)
	local width = 0
	local itemCount = GetMerchantItemCostInfo(i) or 0
	for j=itemCount,1,-1 do
		local texture, price = GetMerchantItemCostItem(i, j)
		if price then
			local f = frame:GetAltCurrencyFrame()
			f:SetValue(price, texture or "Interface\\Icons\\INV_Misc_QuestionMark")
			f.index, f.itemIndex = i, j
			width = width + ICONSIZE + GAP/2 + f.text:GetStringWidth()
		end
	end
	return width
end


local ROWHEIGHT = 21
local rows = {}
local function CreateRow(i)
	local row = CreateFrame('Button', nil, GVS) -- base frame
	row:SetHeight(ROWHEIGHT)
	row:SetPoint("TOP", i == 1 and GVS or rows[i-1], i == 1 and "TOP" or "BOTTOM")
	row:SetPoint("LEFT")
	row:SetPoint("RIGHT", -19, 0)

	row.BuyItem = BuyItem

	row:SetHighlightTexture("Interface\\HelpFrame\\HelpFrameButton-Highlight")
	row:GetHighlightTexture():SetTexCoord(0, 1, 0, 0.578125)

	row:RegisterForClicks("AnyUp")
	row:SetScript('OnClick', OnClick)
	row:SetScript('OnReceiveDrag', OnDrop)
	row:SetScript('OnDragStart', OnDrop)

	local backdrop = row:CreateTexture(nil, "BACKGROUND")
	backdrop:SetAllPoints()
	backdrop:SetTexture("Interface\\Tooltips\\UI-Tooltip-Background")
	row.backdrop = backdrop

	local icon = CreateFrame('Frame', nil, row)
	icon:SetHeight(ICONSIZE)
	icon:SetWidth(ICONSIZE)
	icon:SetPoint('LEFT', 2, 0)

	row.icon = icon:CreateTexture(nil, "BORDER")
	row.icon:SetAllPoints()

	local ItemName = row:CreateFontString(nil, nil, "GameFontNormalSmall")
	ItemName:SetPoint('LEFT', icon, "RIGHT", GAP, 0)
	ItemName:SetJustifyH('LEFT')
	ItemName:SetMaxLines(2)
	ItemName:SetHeight(ROWHEIGHT - 1)
	ItemName:SetWordWrap(true)
	row.ItemName = ItemName

	local popout = CreateFrame("Button", nil, row)
	popout:SetPoint("RIGHT")
	popout:SetWidth(ROWHEIGHT/2) popout:SetHeight(ROWHEIGHT)
	popout:SetNormalTexture("Interface\\PaperDollInfoFrame\\UI-GearManager-FlyoutButton")
	popout:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-GearManager-FlyoutButton")
	popout:GetNormalTexture():SetTexCoord(0.15625, 0.5, 0.84375, 0.5, 0.15625, 0, 0.84375, 0)
	popout:GetHighlightTexture():SetTexCoord(0.15625, 1, 0.84375, 1, 0.15625, 0.5, 0.84375, 0.5)
	popout:SetScript("OnClick", PopoutOnClick)
	popout.SplitStack = PopoutSplitStack
	popout:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local label = GetLocale() == "ruRU" and "Количество покупок" or "Number of purchases"
		GameTooltip:SetText(label .. " (×" .. (row.count or 1) .. ")")
		GameTooltip:Show()
	end)
	popout:SetScript("OnLeave", OnLeave)
	row.popout = popout

	local ItemPrice = row:CreateFontString(nil, nil, "NumberFontNormalSmall")
	ItemPrice:SetPoint('RIGHT', popout, "LEFT", -2, 0)
	row.ItemPrice = ItemPrice

	row.altframes = {}
	row.AddAltCurrency, row.GetAltCurrencyFrame = AddAltCurrency, GetAltCurrencyFrame

	row:SetScript('OnEnter', function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip.merchantSlotIndex = self:GetID()
		GameTooltip:SetMerchantItem(self:GetID())
		GameTooltip_ShowCompareItem(GameTooltip)
		MerchantFrame.itemHover = self:GetID()
		if IsModifiedClick("DRESSUP") then ShowInspectCursor() else ResetCursor() end
	end)
	row:SetScript('OnLeave', function()
		GameTooltip:Hide()
		ResetCursor()
		MerchantFrame.itemHover = nil
	end)

	rows[i] = row
	return row
end
for i=1,NUMROWS do CreateRow(i) end


local default_grad = {0,1,0,0.75, 0,1,0,0} -- green
local grads = setmetatable({
	red = {1,0,0,0.75, 1,0,0,0},
	[1] = {1,1,1,0.75, 1,1,1,0}, -- white
	[2] = default_grad, -- green
	[3] = {0.5,0.5,1,1, 0,0,1,0}, -- blue
	[4] = {1,0,1,0.75, 1,0,1,0}, -- purple
	[7] = {1,.75,.5,0.75, 1,.75,.5,0}, -- heirloom
}, {__index = function(t,i) t[i] = default_grad return default_grad end})
local RECIPE = LE_ITEM_CLASS_RECIPE or 9
local quality_colors = setmetatable({}, {__index = function() return "|cffffffff" end})
for i=0,7 do
	local color = select(4, GetItemQualityColor(i))
	if color then quality_colors[i] = color:sub(1, 2) == "|c" and color or "|c"..color end
end
local visibleRows = NUMROWS
local offset = 0
local function Refresh()
	local n = GetMerchantNumItems()
	for i,row in pairs(rows) do
		local j = i + offset
		if j > n or i > visibleRows then
			CancelOffer(row)
			if StackSplitFrame.owner == row.popout and StackSplitFrame:IsShown() then StackSplitFrame:Hide() end
			row.popout.offerID = nil
			row:Hide()
		else
			row.backdrop:Hide()

			local color = quality_colors.default
			local name, itemTexture, itemPrice, itemStackCount, numAvailable, isUsable, extendedCost = GetMerchantItemInfo(j)
			local canUseItem, canPurchase, isAlreadyKnown = GetMerchantItemInfoEx(j)
			itemPrice, itemStackCount, numAvailable = itemPrice or 0, itemStackCount or 1, numAvailable or -1
			local link = GetLink(j)
			local honor, conquest, costs = 0, 0
			if extendedCost then honor, conquest, costs = GetCosts(j) end
			canPurchase = (not extendedCost or costs ~= "") and CanPurchase(link, canPurchase, honor, conquest)
			if not canPurchase or numAvailable == 0 or row.available ~= numAvailable or row:GetID() ~= j or row.link ~= link
				or (row.price or 0) ~= itemPrice or row.count ~= itemStackCount or row.extendedCost ~= extendedCost or row.costs ~= costs then
				CancelOffer(row)
				if StackSplitFrame.owner == row.popout and StackSplitFrame:IsShown() then StackSplitFrame:Hide() end
				row.popout.offerID = nil
			end
			if link then
				local itemName, _, quality = GetItemInfo(link)
				name = name or itemName
				color = quality_colors[quality]

				local recipe = select(6, GetItemInfoInstant(link)) == RECIPE
				if recipe and isAlreadyKnown == nil and itemName and knowns then isAlreadyKnown = knowns[link] end
				if recipe and not isAlreadyKnown then
					row.backdrop:SetGradientAlpha("HORIZONTAL", unpack(grads[quality or 1]))
					row.backdrop:Show()
				end
			end

			if canUseItem == nil then canUseItem = isUsable end
			isUsable = canUseItem and canPurchase and numAvailable ~= 0
			if not isUsable then
				row.backdrop:SetGradientAlpha("HORIZONTAL", unpack(grads.red))
				row.backdrop:Show()
			end

			row.icon:SetTexture(itemTexture)

			for i,v in pairs(row.altframes) do v:Hide() end
			row.link, row.texture, row.extendedCost, row.costs = link, itemTexture, extendedCost, costs
			row.count, row.available = itemStackCount, numAvailable
			if itemPrice > 0 then
				row.ItemPrice:SetText(GSC(itemPrice))
				row.price = itemPrice
			else
				row.ItemPrice:SetText()
				row.price = nil
			end
			local priceWidth = itemPrice > 0 and row.ItemPrice:GetStringWidth() or 1
			if extendedCost then priceWidth = priceWidth + row:AddAltCurrency(j) end
			local left, right = row.ItemName:GetLeft(), row.popout:GetLeft()
			if left and right then
				row.ItemName:SetWidth(math.max(1, floor(right - left - priceWidth) - GAP - 4))
			end
			row.ItemName:SetText((numAvailable > -1 and ("["..numAvailable.."] ") or "").. color.. (name or RETRIEVING_ITEM_INFO).. "|r".. (itemStackCount > 1 and (" x"..itemStackCount) or ""))

			if isUsable then row.icon:SetVertexColor(1, 1, 1) else row.icon:SetVertexColor(.9, 0, 0) end
			row:SetID(j)
			row:Show()
		end
	end
end


local scrollbar = LibStub("tekKonfig-Scroll").new(GVS, 0, SCROLLSTEP)
local f = scrollbar:GetScript("OnValueChanged")
scrollbar:SetScript("OnValueChanged", function(self, value, ...)
	offset = math.floor(value)
	Refresh()
	return f(self, value, ...)
end)


local searchText, filterIndex
GVS:EnableMouseWheel(true)
GVS:SetScript("OnMouseWheel", function(self, value) scrollbar:SetValue(scrollbar:GetValue() - value * SCROLLSTEP) end)
GVS:SetScript("OnShow", function(self, noreset)
	local text, filter = C_MerchantFrame.GetTextFilter(), GetMerchantFilter()
	local keep = noreset and searchText == text and filterIndex == filter
	searchText, filterIndex = text, filter
	local max = math.max(0, GetMerchantNumItems() - visibleRows)
	scrollbar:SetMinMaxValues(0, max)
	offset = keep and math.min(offset, max) or 0
	scrollbar:SetValue(offset)
	Refresh()
end)
GVS:SetScript("OnHide", function()
	CancelOffer()
	for _, row in ipairs(rows) do
		row.popout.offerID = nil
		if StackSplitFrame.owner == row.popout and StackSplitFrame:IsShown() then StackSplitFrame:Hide() end
	end
end)


function GVS:SetNumColumns(numColumns)
	if type(numColumns) ~= "number" or numColumns < 1 or numColumns ~= math.floor(numColumns) then return end
	local width = (self:GetWidth() - 19 + GAP) / numColumns
	if width <= ICONSIZE + GAP then return end
	visibleRows = NUMROWS * numColumns
	for i=visibleRows+1,#rows do rows[i]:Hide() end
	for i=1,visibleRows do
		local row = rows[i] or CreateRow(i)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", math.floor((i-1)/NUMROWS)*width, -((i-1)%NUMROWS)*ROWHEIGHT)
		row:SetWidth(width - GAP)
	end
	if self:IsShown() then self:GetScript("OnShow")(self, true) end
end


local function Show()
	for i=1,12 do _G["MerchantItem"..i]:Hide() end
	MerchantPageText:Hide()
	MerchantPrevPageButton:Hide()
	MerchantNextPageButton:Hide()
	if GVS:IsShown() then GVS:GetScript("OnShow")(GVS, true) else GVS:Show() end
end
hooksecurefunc("MerchantFrame_UpdateMerchantInfo", Show)


hooksecurefunc("MerchantFrame_UpdateBuybackInfo", function()
	GVS:Hide()
	for i=1,12 do _G["MerchantItem"..i]:Show() end
end)


if MerchantFrame:IsVisible() and MerchantFrame.selectedTab == 1 then Show() end


local panel = LibStub("tekKonfig-AboutPanel").new(nil, "GnomishVendorShrinker")

local check = CreateFrame("CheckButton", "GVSConfirmCheck", panel, "InterfaceOptionsCheckButtonTemplate")
check:SetPoint("TOPLEFT", 16, -200)
check.Text:SetText(GetLocale() == "ruRU" and "Подтверждать покупки от 150 золотых и покупки за жетоны" or "Confirm purchases of 150 gold or more and purchases for tokens")
check:SetScript("OnShow", function(self) self:SetChecked(GnomishVendorShrinkerDB and GnomishVendorShrinkerDB.confirm) end)
check:HookScript("OnClick", function(self)
	GnomishVendorShrinkerDB = GnomishVendorShrinkerDB or {}
	GnomishVendorShrinkerDB.confirm = self:GetChecked() and true or nil
end)
