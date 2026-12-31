local _,ns=...
local AH = C_AuctionHouse
local addon = "ForeverVendorSniper"
local f = CreateFrame("Frame")
local state = {open=false, mode="idle", page=0, spent=0, skipped=0}
local defaults = {minProfit=100, budget=100000, maxBuy=10000, auto=false, filterSingles=false, minSingleProfit=500}
local db, panel, status, buy, nextButton, directButton
local selectTab
local TAB_ID = "ForeverVendorSniper"
local limitFields = {}
local singleFilter
local resultRow, resultIcon, resultName, emptyResult, progress
local resultValues = {}
local totalsText
local function say(s) DEFAULT_CHAT_FRAME:AddMessage("|cffffd100FVS:|r "..s) end
local function money(n)
    local sign = n < 0 and "−" or ""
    n = math.abs(n)
    if GetCoinTextureString then return sign .. GetCoinTextureString(math.floor(n),12) end
    return sign .. string.format("%dз %dс %dм", math.floor(n/10000), math.floor(n/100)%100, n%100)
end
local function updateTotals()
    if not totalsText then return end
    local totals = FVS_Profit
    totalsText:SetText(string.format("Сделок: %d   |   Выкуп: %s   |   Вендор: %s   |   Ожидаемый навар: %s",
        totals.count, money(totals.spent), money(totals.vendor), money(totals.vendor - totals.spent)))
end
local function show(s)
    if status then status:SetText(s) end
end
local function clearResult()
    if resultRow then resultRow:Hide(); emptyResult:Show() end
end
local function stop(reason)
    state.mode="idle"; state.candidate=nil
    if buy then buy:Disable() end
    if directButton then directButton:Disable() end
    if nextButton then nextButton:Disable() end
    clearResult()
    if progress then progress:Hide() end
    show(reason or "Остановлено")
end
local function supported()
    return AH and AH.SendBrowseQuery and AH.SendSearchQuery and AH.PlaceBid
end
local function vendorPrice(item)
    local prices = db.vendorPrices
    local price = prices[item]
    if price ~= nil then return price end
    price = select(11, C_Item.GetItemInfo(item))
    if type(price) == "number" and price >= 0 then
        prices[item] = price
        return price
    end
end
local function read(i)
    local row=AH.GetItemSearchResultInfo(state.key,i)
    if not row or not row.auctionID or not row.itemLink or row.containsOwnerItem
        or row.containsAccountItem or not row.buyoutAmount or row.buyoutAmount<=0 then return end
    local price=vendorPrice(row.itemLink)
    if not price or not row.quantity then return end
    local vendor=price*row.quantity
    local cost=row.buyoutAmount*row.quantity
    return {index=i,id=row.auctionID,link=row.itemLink,count=row.quantity,
        unitCost=row.buyoutAmount,cost=cost,vendor=vendor,profit=vendor-cost}
end
local function readCommodity(i)
    local itemID = state.key.itemID
    local row = AH.GetCommoditySearchResultInfo(itemID, i)
    if not row or row.containsOwnerItem or row.containsAccountItem
        or not row.unitPrice or row.unitPrice <= 0 or not row.quantity then return end

    local price = vendorPrice(itemID)
    local _, link = C_Item.GetItemInfo(itemID)
    if not link or not price or price <= row.unitPrice then return end

    local limit = math.min(db.maxBuy, db.budget - state.spent, GetMoney())
    local count = math.min(row.quantity, math.floor(limit / row.unitPrice))
    if count < 1 then return end

    local cost = row.unitPrice * count
    local vendor = price * count
    return { index=i, id=row.auctionID or itemID, link=link, count=count,
        unitCost=row.unitPrice, cost=cost, vendor=vendor, profit=vendor-cost, commodity=true }
end
local function minimumProfit(count)
    if count == 1 and db.filterSingles then
        return math.max(db.minProfit, db.minSingleProfit)
    end
    return db.minProfit
end
local function eligible(a)
    return a and a.profit>=minimumProfit(a.count) and a.profit>0 and a.cost<=db.maxBuy
        and state.spent+a.cost<=db.budget and a.cost<=GetMoney()
end
local function queue(mode)
    state.mode=mode; state.candidate=nil; buy:Disable(); nextButton:Disable(); directButton:Disable()
    clearResult()
    state.since=GetTime()
end
local function nextKey()
    state.cursor=state.cursor+1
    state.key=state.keys[state.cursor]
    if state.key then queue("search")
    else stop("Проход завершён. Данные не загрузились: "..state.skipped..
        ". Цена у вендора 0: "..state.noVendor..
        ". Проверено поштучных товаров: "..state.commodities..". Таймаутов: "..state.timeouts..".") end
end
local pendingOpen, pendingQuantity
local trackedOffer, pendingPurchase
local directPurchase

local function endDirect(reason)
    directPurchase = nil
    StaticPopup_Hide("FVS_CONFIRM_BUY")
    if state.mode ~= "direct" then return end
    state.mode = "ready"
    buy:Enable(); nextButton:Enable(); directButton:Enable()
    show(reason)
end

local function auctionCall(method, ...)
    local ok, result = pcall(method, ...)
    if not ok or result == false then
        endDirect("Игра не приняла запрос. Попробуй «Открыть на ауке».")
    end
end

local function showDirectQuote(purchase)
    if not eligible(purchase) then
        endDirect("Актуальная цена не проходит фильтры. Покупка отменена.")
        return
    end
    local detail = string.format("Количество: %d\nВыкуп: %s\nОжидаемый навар: %s",
        purchase.count, money(purchase.cost), money(purchase.profit))
    StaticPopup_Show("FVS_CONFIRM_BUY", purchase.link, detail, purchase)
end

StaticPopupDialogs.FVS_CONFIRM_BUY = {
    text = "%s\n%s", button1 = "Купить", button2 = CANCEL,
    timeout = 0, whileDead = false, hideOnEscape = true,
    OnAccept = function(_, purchase)
        if directPurchase ~= purchase or state.mode ~= "direct"
            or GetTime() - state.since > 20 or not eligible(purchase) then
            endDirect("Предложение устарело. Запроси цену снова.")
            return
        end
        purchase.sent = true
        state.since = GetTime()
        show("Жду подтверждение покупки…")
        if purchase.commodity then
            auctionCall(AH.ConfirmCommoditiesPurchase, purchase.id, purchase.count)
        else
            local live
            for i=1,AH.GetNumItemSearchResults(state.key) do
                local row=read(i)
                if row and row.id == purchase.id then live=row; break end
            end
            if not live or live.cost ~= purchase.cost or live.count ~= purchase.count then
                endDirect("Лот изменился или уже продан.")
                return
            end
            auctionCall(AH.PlaceBid, live.id, live.unitCost)
        end
    end,
    OnCancel = function() endDirect("Покупка отменена.") end,
}

local function startDirectBuy()
    if state.mode ~= "ready" or not state.candidate then return end
    local purchase = {}
    for key, value in pairs(state.candidate) do purchase[key] = value end
    if purchase.commodity and not (AH.StartCommoditiesPurchase and AH.ConfirmCommoditiesPurchase) then
        show("В этом клиенте используй «Открыть на ауке».")
        return
    end
    directPurchase = purchase
    state.mode = "direct"
    state.since = GetTime()
    buy:Disable(); nextButton:Disable(); directButton:Disable()
    if purchase.commodity then
        purchase.id = state.key.itemID
        show("Запрашиваю актуальную цену…")
        auctionCall(AH.StartCommoditiesPurchase, purchase.id, purchase.count)
    else
        showDirectQuote(purchase)
    end
end

local function currentOffer()
    if state.mode == "handoff" then return trackedOffer end
end

local function recordPurchase(purchase)
    local totals = FVS_Profit
    totals.count = totals.count + 1
    totals.spent = totals.spent + purchase.cost
    totals.vendor = totals.vendor + purchase.vendor
    updateTotals()
    local net = purchase.vendor - purchase.cost
    say(purchase.link .. " ×" .. purchase.count .. " | Выкуп: " .. money(purchase.cost)
        .. " | Вендор: " .. money(purchase.vendor) .. " | Навар: "
        .. (net > 0 and "+" or "") .. money(net))
end

local function watchPurchases()
    if AH.PlaceBid then
        hooksecurefunc(AH, "PlaceBid", function(auctionID, amount)
            pendingPurchase = nil
            local offer = currentOffer()
            if not offer or offer.commodity or auctionID ~= offer.id
                or type(amount) ~= "number" or amount <= 0 then return end
            pendingPurchase = {id=auctionID, count=offer.count, cost=amount,
                vendor=offer.vendor, link=offer.link}
        end)
    end
    if AH.StartCommoditiesPurchase and AH.ConfirmCommoditiesPurchase then
        hooksecurefunc(AH, "StartCommoditiesPurchase", function(itemID, count)
            pendingPurchase = nil
            local offer = currentOffer()
            if not offer or not offer.commodity or itemID ~= offer.itemID
                or type(count) ~= "number" or count < 1 then return end
            pendingPurchase = {commodity=true, id=itemID, count=count,
                vendor=offer.vendor / offer.count * count, link=offer.link}
        end)
        hooksecurefunc(AH, "ConfirmCommoditiesPurchase", function(itemID, count)
            local purchase = pendingPurchase
            if purchase and purchase.commodity and purchase.id == itemID and purchase.count == count then
                purchase.confirmed = true
            end
        end)
        if AH.CancelCommoditiesPurchase then
            hooksecurefunc(AH, "CancelCommoditiesPurchase", function()
                if pendingPurchase and pendingPurchase.commodity then pendingPurchase = nil end
            end)
        end
    end
end
local function openMatchedItem()
    local pending = pendingOpen
    if not pending then return end
    local auction = AuctionHouseFrame
    if GetTime() > pending.expires or not auction or not auction:IsShown() then
        pendingOpen = nil
        return
    end
    if not auction.SelectBrowseResult then return end
    for _, row in ipairs(AH.GetBrowseResults()) do
        local key = row.itemKey
        local target = pending.key
        if key and key.itemID == target.itemID
            and (key.itemSuffix or 0) == (target.itemSuffix or 0)
            and (key.itemLevel or 0) == (target.itemLevel or 0)
            and (key.battlePetSpeciesID or 0) == (target.battlePetSpeciesID or 0) then
            pendingOpen = nil
            if pending.count then
                pendingQuantity = {itemID = target.itemID, count = pending.count, expires = pending.expires}
            end
            auction:SelectBrowseResult(row)
            return
        end
    end
end
local function openOnAuction()
    if state.mode ~= "ready" or not state.candidate or not state.key then return end
    local auction = AuctionHouseFrame
    local bar = auction and auction.SearchBar
    local buyMode = AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy
    local name = C_Item.GetItemInfo(state.candidate.link)
    if not (bar and bar.SearchBox and bar.StartSearch and buyMode and name) then
        say("Не удалось открыть поиск аукциона.")
        return
    end
    local target = state.key
    local count = state.candidate.commodity and state.candidate.count or nil
    trackedOffer = state.candidate
    trackedOffer.itemID = target.itemID
    state.mode = "handoff"
    local ok = pcall(function()
        auction:SetDisplayMode(buyMode)
        if auction.Tabs and auction.Tabs[1] then PanelTemplates_SelectTab(auction.Tabs[1]) end
        bar.SearchBox:SetText('"' .. name .. '"')
        pendingOpen = {key = target, count = count, expires = GetTime() + 15}
        bar:StartSearch()
    end)
    if not ok then
        pendingOpen, pendingQuantity = nil, nil
        if panel:IsVisible() then state.mode = "ready" end
        say("Не удалось запустить поиск. Проверь строку поиска во вкладке «Купить».")
    end
end
local function inspect(commodity)
    local best
    local reader = commodity and readCommodity or read
    local count
    if commodity then
        count = AH.GetNumCommoditySearchResults(state.key.itemID)
    else
        count = AH.GetNumItemSearchResults(state.key)
    end
    for i=1,count do
        local a=reader(i)
        if eligible(a) and (not best or a.profit>best.profit) then best=a end
    end
    if best then
        state.candidate=best; state.mode="ready"; buy:Enable(); nextButton:Enable(); directButton:Enable()
        directButton:SetText("Купить ×"..best.count)
        show(best.commodity and "Найден выгодный поштучный товар" or "Найден выгодный лот")
        resultName:SetText(best.link .. " ×" .. best.count)
        local icon = select(10, C_Item.GetItemInfo(best.link))
        resultIcon:SetTexture(icon or 134400)
        resultValues.buyout:SetText(money(best.cost))
        resultValues.vendor:SetText(money(best.vendor))
        resultValues.profit:SetText(money(best.profit))
        resultValues.unit:SetText(money(best.unitCost) .. " / шт.")
        emptyResult:Hide()
        resultRow:Show()
    else nextKey() end
end
local function setLimitFields(fields, copper)
    fields[1]:SetText(tostring(math.floor(copper / 10000)))
    fields[2]:SetText(tostring(math.floor(copper / 100) % 100))
    fields[3]:SetText(tostring(copper % 100))
end
local function saveLimits()
    local values = {}
    for key, fields in pairs(limitFields) do
        local gold = tonumber(fields[1]:GetText()) or 0
        local silver = tonumber(fields[2]:GetText()) or 0
        local copper = tonumber(fields[3]:GetText()) or 0
        local value = gold * 10000 + silver * 100 + copper
        if silver > 99 or copper > 99 or value > 10000000000 then
            show("Серебро и медь: до 99. Общая сумма: до 1 000 000 золота.")
            return false
        end
        values[key] = value
    end
    db.filterSingles = not not singleFilter:GetChecked()
    for key, value in pairs(values) do
        db[key] = value
        setLimitFields(limitFields[key], value)
        for _, field in ipairs(limitFields[key]) do field:ClearFocus() end
    end
    return true
end
local function start()
    if not state.open then say("Сначала открой аукцион."); return end
    if not supported() then stop("API аукциона недоступен."); return end
    if state.mode~="idle" then say("Сначала останови текущий проход."); return end
    if not saveLimits() then return end
    state.skipped=0; state.noVendor=0; state.timeouts=0; state.browsePages=0; state.commodities=0; state.cursor=0; state.keys={}
    state.browseCount=0; state.stalledPages=0
    queue("browse")
    show("Запрашиваю список товаров…")
end
local function button(parent,label,x,fn)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(130,25); b:SetPoint("LEFT",x,0); b:SetText(label)
    b:SetScript("OnClick",fn); return b
end
local function addLimit(parent, key, label, x, y)
    y = y or 0
    local caption = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    caption:SetPoint("TOPLEFT", x, -34 - y)
    caption:SetText(label)

    local fields = {}
    local denominations = {"Gold", "Silver", "Copper"}
    local offsets = {0, 78, 132}
    for i, denomination in ipairs(denominations) do
        local icon = parent:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetPoint("TOPLEFT", x + offsets[i], -54 - y)
        icon:SetTexture("Interface\\MoneyFrame\\UI-" .. denomination .. "Icon")

        local field = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        field:SetSize(i == 1 and 55 or 31, 22)
        field:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        field:SetAutoFocus(false)
        field:SetNumeric(true)
        field:SetMaxLetters(i == 1 and 7 or 2)
        field:SetScript("OnEnterPressed", field.ClearFocus)
        field:SetScript("OnEscapePressed", field.ClearFocus)
        fields[i] = field
    end
    limitFields[key] = fields
    setLimitFields(fields, db[key])
end
local function section(parent)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    ns.ClassicUI.panel(frame)
    return frame
end
local function label(parent, font, text)
    local field = parent:CreateFontString(nil, "OVERLAY", font)
    field:SetText(text)
    return field
end
local function addResultColumn(header, parent, key, text, offset)
    local caption = label(header, "GameFontNormalSmall", text)
    caption:SetPoint("RIGHT", -offset, 0)
    local value = label(parent, "GameFontHighlight", "")
    value:SetPoint("RIGHT", -offset, 5)
    resultValues[key] = value
end
local function setProgress(index, count)
    if count == 0 then progress:Hide(); return end
    progress:SetMinMaxValues(0, count)
    progress:SetValue(index)
    progress:Show()
end
local function ui()
    if panel then return true end
    local auction = AuctionHouseFrame
    if not auction or not auction.Tabs or #auction.Tabs == 0 then return false end

    panel = CreateFrame("Frame", "ForeverVendorSniperPanel", auction)
    panel:SetPoint("TOPLEFT", auction, "TOPLEFT", 7, -27)
    panel:SetPoint("BOTTOMRIGHT", auction, "BOTTOMRIGHT", -7, 32)
    panel:SetFrameLevel(auction:GetFrameLevel() + 10)
    panel:EnableMouse(true)
    local background = panel:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.08, 0.065, 0.052, 1)

    local filters = section(panel)
    filters:SetPoint("TOPLEFT", 10, -9)
    filters:SetPoint("TOPRIGHT", -10, -9)
    filters:SetHeight(133)
    local filterTitle = label(filters, "GameFontNormal", "Фильтры")
    filterTitle:SetPoint("TOPLEFT", 14, -11)
    addLimit(filters, "minProfit", "Мин. прибыль", 14)
    addLimit(filters, "maxBuy", "Макс. за лот", 212)
    addLimit(filters, "budget", "Бюджет", 410)

    singleFilter = CreateFrame("CheckButton", nil, filters, "UICheckButtonTemplate")
    singleFilter:SetSize(24, 24)
    singleFilter:SetPoint("TOPLEFT", 13, -99)
    singleFilter:SetChecked(db.filterSingles)
    local singleLabel = label(filters, "GameFontHighlightSmall", "Отдельный порог для 1 шт.")
    singleLabel:SetPoint("LEFT", singleFilter, "RIGHT", 4, 0)
    addLimit(filters, "minSingleProfit", "Мин. прибыль за 1 шт.", 212, 50)
    local function updateSingleFields()
        local enabled = singleFilter:GetChecked()
        for _, field in ipairs(limitFields.minSingleProfit) do
            field:SetEnabled(enabled and true or false)
            field:SetAlpha(enabled and 1 or 0.5)
        end
    end
    singleFilter:SetScript("OnClick", updateSingleFields)
    updateSingleFields()


    local footer = section(panel)
    footer:SetPoint("BOTTOMLEFT", 10, 8)
    footer:SetPoint("BOTTOMRIGHT", -10, 8)
    footer:SetHeight(43)
    button(footer, "Сканировать", 12, start)
    buy = button(footer, "Открыть на ауке", 150, openOnAuction)
    buy:Disable()
    nextButton = button(footer, "Следующий товар", 288, function()
        if state.mode == "ready" then nextKey() end
    end)
    nextButton:Disable()
    button(footer, "Стоп", 426, function()
        if directPurchase then endDirect("Покупка остановлена.") end
        db.auto=false; stop()
    end)
    directButton = button(footer, "Купить", 564, startDirectBuy)
    directButton:Disable()

    local results = section(panel)
    results:SetPoint("TOPLEFT", filters, "BOTTOMLEFT", 0, -7)
    results:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", 0, 7)
    local header = CreateFrame("Frame", nil, results)
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(28)
    local headerBackground = header:CreateTexture(nil, "BACKGROUND")
    headerBackground:SetAllPoints()
    headerBackground:SetColorTexture(0.25, 0.18, 0.115, 1)
    local itemHeading = label(header, "GameFontNormalSmall", "Предмет")
    itemHeading:SetPoint("LEFT", 12, 0)

    resultRow = CreateFrame("Button", nil, results)
    resultRow:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    resultRow:SetScript("OnClick", openOnAuction)
    resultRow:SetScript("OnEnter", function(self)
        if state.candidate then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(state.candidate.link)
            GameTooltip:AddLine("Нажми, чтобы открыть товар на аукционе.", 1, 0.82, 0)
            GameTooltip:Show()
        end
    end)
    resultRow:SetScript("OnLeave", function() GameTooltip:Hide() end)
    resultRow:SetPoint("TOPLEFT", header, "BOTTOMLEFT")
    resultRow:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT")
    resultRow:SetHeight(52)
    local rowBackground = resultRow:CreateTexture(nil, "BACKGROUND")
    rowBackground:SetAllPoints()
    rowBackground:SetColorTexture(0.19, 0.155, 0.105, 1)
    resultIcon = resultRow:CreateTexture(nil, "ARTWORK")
    resultIcon:SetSize(30, 30)
    ns.ClassicUI.slot(resultRow,resultIcon,30)
    resultIcon:SetPoint("LEFT", 12, 0)
    resultName = label(resultRow, "GameFontHighlight", "")
    resultName:SetPoint("LEFT", resultIcon, "RIGHT", 9, 0)
    resultName:SetPoint("RIGHT", resultRow, "RIGHT", -318, 0)
    resultName:SetJustifyH("LEFT")
    resultName:SetWordWrap(false)
    addResultColumn(header, resultRow, "buyout", "Выкуп за лот", 218)
    addResultColumn(header, resultRow, "vendor", "Вендор за лот", 108)
    addResultColumn(header, resultRow, "profit", "Прибыль", 12)
    resultValues.profit:SetTextColor(0.43, 0.87, 0.42)
    resultValues.unit = label(resultRow, "GameFontHighlightSmall", "")
    resultValues.unit:SetPoint("TOPRIGHT", resultValues.buyout, "BOTTOMRIGHT", 0, -3)
    resultValues.unit:SetTextColor(0.7, 0.65, 0.57)
    emptyResult = label(results, "GameFontDisable", "Выгодный лот появится здесь")
    emptyResult:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 12, -17)
    clearResult()

    totalsText = label(results, "GameFontNormalSmall", "")
    totalsText:SetPoint("BOTTOMLEFT", 15, 49)
    totalsText:SetPoint("RIGHT", results, "RIGHT", -15, 0)
    totalsText:SetJustifyH("LEFT")
    updateTotals()
    status = label(results, "GameFontHighlightSmall", "")
    status:SetPoint("BOTTOMLEFT", 15, 28)
    status:SetPoint("RIGHT", results, "RIGHT", -15, 0)
    status:SetJustifyH("LEFT")
    progress = CreateFrame("StatusBar", nil, results)
    progress:SetPoint("BOTTOMLEFT", 15, 13)
    progress:SetPoint("BOTTOMRIGHT", -15, 13)
    progress:SetHeight(8)
    progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    progress:SetStatusBarColor(0.75, 0.51, 0.23)
    local track = progress:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0.06, 0.045, 0.035, 1)
    progress:Hide()
    show("Нажми «Сканировать», чтобы найти выгодные лоты.")
    panel:Hide()

    local tab
    local tabLibrary = LibStub and LibStub("LibAHTab-1-0", true)
    if tabLibrary then
        tabLibrary:CreateTab(TAB_ID, panel, "Сканер", "Forever Vendor Sniper")
        tab = tabLibrary:GetButton(TAB_ID)
        selectTab = function() tabLibrary:SetSelected(TAB_ID) end
    else
        tab = CreateFrame("Button", "ForeverVendorSniperTab", auction,
            "AuctionHouseFrameDisplayModeTabTemplate")
        tab:SetText("Сканер")
        PanelTemplates_TabResize(tab, 20, nil, 70)
        tab:SetPoint("TOPLEFT", auction.Tabs[#auction.Tabs], "TOPRIGHT", 3, 0)
        PanelTemplates_DeselectTab(tab)
        selectTab = function()
            auction:SetDisplayMode({})
            auction.displayMode = nil
            for _, nativeTab in ipairs(auction.Tabs) do PanelTemplates_DeselectTab(nativeTab) end
            PanelTemplates_SelectTab(tab)
            auction:SetTitle("Forever Vendor Sniper")
            panel:Show()
        end
        tab:SetScript("OnClick", selectTab)
        hooksecurefunc(auction, "SetDisplayMode", function()
            panel:Hide()
            PanelTemplates_DeselectTab(tab)
        end)
    end

    -- Keep the control reachable if the other addons fill the first tab row.
    local function fitTab()
        local _, anchor = tab:GetPoint()
        local right = auction:GetRight()
        local anchorRight = anchor and anchor:GetRight()
        if right and anchorRight and anchorRight + 3 + tab:GetWidth() > right then
            tab:ClearAllPoints()
            tab:SetPoint("TOPRIGHT", auction, "BOTTOMRIGHT", -6, -26)
        end
    end
    C_Timer.After(0, fitTab)
    auction:HookScript("OnShow", function() C_Timer.After(0, fitTab) end)
    panel:SetScript("OnShow", function()
        if state.mode == "handoff" then
            pendingOpen, pendingQuantity = nil, nil
            nextKey()
            if state.mode ~= "idle" then show("Продолжаю проверку: "..state.cursor.."/"..#state.keys) end
        end
    end)
    panel:SetScript("OnHide", function()
        if directPurchase and not directPurchase.sent then
            endDirect("Покупка остановлена при смене вкладки.")
        end
        if state.mode ~= "idle" and state.mode ~= "handoff" then
            stop("Сканирование остановлено при смене вкладки.")
        end
    end)
    return true
end
local function diagnostic()
    local v,b,_,toc=GetBuildInfo()
    say("Клиент="..tostring(v).." build="..tostring(b).." interface="..tostring(toc))
    say("C_AuctionHouse="..type(AH).." API="..tostring(not not supported()))
end
SLASH_FOREVERVENDORSNIPER1="/fvs"
SlashCmdList.FOREVERVENDORSNIPER=function(msg)
    if not db then return end
    local cmd,arg=string.match(string.lower(msg or ""),"^(%S*)%s*(.-)%s*$")
    if cmd=="diag" then diagnostic()
    elseif cmd=="stop" then
        if directPurchase then endDirect("Покупка остановлена.") end
        db.auto=false; stop()
    elseif cmd=="scan" then
        if not state.open or not ui() then say("Сначала открой аукцион."); return end
        selectTab(); start()
    elseif cmd=="buy" then openOnAuction()
    elseif cmd=="auto" then
        if arg~="on" and arg~="off" then say("/fvs auto on или /fvs auto off"); return end
        db.auto=false; say("Выкуп отключён на время проверки цен.")
    elseif cmd=="profit" or cmd=="budget" or cmd=="maxbuy" then
        local val=tonumber(arg)
        if not val or val<0 or val>1000000 or val~=val then say("Укажи сумму в золоте от 0 до 1000000."); return end
        if state.mode~="idle" then say("Сначала нажми «Стоп»."); return end
        local key=({profit="minProfit",budget="budget",maxbuy="maxBuy"})[cmd]
        db[key]=math.floor(val*10000)
        if limitFields[key] then setLimitFields(limitFields[key], db[key]) end
        say(cmd..": "..money(db[key]))
    elseif cmd=="help" then
        say("/fvs — окно; /fvs scan — проход; /fvs stop — остановить; /fvs buy — открыть товар на аукционе.")
        say("/fvs profit 0.01; /fvs budget 10; /fvs maxbuy 1 — суммы в золоте.")
        say("Покупка подтверждается в штатной вкладке «Купить».")
        say("Прибыль ≥ "..money(db.minProfit).."; бюджет="..money(db.budget).."; лот ≤ "..money(db.maxBuy))
        say("Резерв с загрузки аддона="..money(state.spent)..". Автовыкуп="..tostring(db.auto))
    elseif state.open and ui() then selectTab()
    else say("Открой аукцион и выбери вкладку «Сканер».") end
end
local function onEvent(_,event,...)
    if event=="COMMODITY_SEARCH_RESULTS_RECEIVED" and pendingQuantity then
        local target = pendingQuantity
        C_Timer.After(0, function()
            if pendingQuantity ~= target then return end
            if GetTime() > target.expires then pendingQuantity = nil; return end
            local frame = AuctionHouseFrame and AuctionHouseFrame.CommoditiesBuyFrame
            local display = frame and frame.BuyDisplay
            if display and display:IsVisible() and display.GetItemID
                and display:GetItemID() == target.itemID and display.SetQuantitySelected then
                pendingQuantity = nil
                local ok = pcall(display.SetQuantitySelected, display, target.count)
                if not ok then say("Количество для покупки: "..target.count) end
            end
        end)
    end
    if pendingOpen and (event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED") then
        openMatchedItem()
        return
    end
    if event=="ADDON_LOADED" then
        local loaded=...
        if loaded~=addon then return end
        FVS_DB=type(FVS_DB)=="table" and FVS_DB or {}; db=FVS_DB
        for k,v in pairs(defaults) do
            if type(db[k])~=type(v) then db[k]=v end
        end
        db.auto=false
        local _, build = GetBuildInfo()
        if db.vendorPriceBuild ~= build or type(db.vendorPrices) ~= "table" then
            db.vendorPrices = {}
            db.vendorPriceBuild = build
        end
        FVS_Profit = type(FVS_Profit) == "table" and FVS_Profit or {}
        for _, key in ipairs({"count", "spent", "vendor"}) do
            FVS_Profit[key] = tonumber(FVS_Profit[key]) or 0
        end
        if AH then watchPurchases() end
        if supported() then
            for _,method in ipairs({"SendBrowseQuery","SendSearchQuery","SendSellSearchQuery",
                "RequestMoreBrowseResults"}) do
                if AH[method] then hooksecurefunc(AH,method,function()
                    if not state.ownQuery and state.mode~="idle" and state.mode~="handoff" then stop("Другой поиск прервал проход.") end
                end) end
            end
        end
    elseif event=="AUCTION_HOUSE_SHOW" then
        state.open=true
        C_Timer.After(0, function()
            if state.open then ui() end
        end)
    elseif event=="AUCTION_HOUSE_CLOSED" then
        if directPurchase then endDirect("Аукцион закрыт.") end
        pendingOpen,pendingQuantity,trackedOffer,pendingPurchase=nil,nil,nil,nil; state.open=false; db.auto=false; stop("Аукцион закрыт")
    elseif (event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
        and state.mode=="browseWait" then
        local rows=AH.GetBrowseResults()
        local count=#rows
        state.browsePages=state.browsePages+1
        if count>state.browseCount then state.stalledPages=0
        else state.stalledPages=state.stalledPages+1 end
        state.browseCount=count
        local full=AH.HasFullBrowseResults()
        local noProgress=state.stalledPages>=3
        local pageLimit=state.browsePages>=300
        if not full and (noProgress or pageLimit) then
            say("Выдача аукциона неполная. Проверяю полученные товары: "..count..".")
        end
        if full or noProgress or pageLimit then
            queue("cache")
            state.rows=rows
            state.cacheIndex=1; state.keys={}; state.priority={}; state.retryRows={}; state.retrying=false
            state.requestedItems={}; state.cacheWaitUntil=nil
        else queue("moreBrowse") end
    elseif event=="ITEM_SEARCH_RESULTS_UPDATED" and state.mode=="searchWait" then
        local key=...
        if key and key.itemID==state.key.itemID and key.itemLevel==state.key.itemLevel
            and key.itemSuffix==state.key.itemSuffix and key.battlePetSpeciesID==state.key.battlePetSpeciesID then
            inspect()
        end
    elseif event=="COMMODITY_SEARCH_RESULTS_UPDATED" and state.mode=="searchWait" then
        if (...)==state.key.itemID then
            state.commodities=state.commodities+1
            inspect(true)
        end
    elseif event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
        local direct = directPurchase
        if direct and direct.sent and not direct.commodity and direct.id == (...) then
            recordPurchase(direct)
            endDirect("Лот выкуплен. Проверь почту.")
            if state.mode == "ready" then nextKey() end
            return
        end
        local purchase = pendingPurchase
        if purchase and not purchase.commodity and purchase.id == (...) then
            pendingPurchase = nil
            recordPurchase(purchase)
        end
    elseif event=="COMMODITY_PRICE_UPDATED" then
        local _, total = ...
        local direct = directPurchase
        if state.mode == "direct" and direct and direct.commodity and not direct.sent
            and type(total) == "number" and total > 0 then
            if direct.quoted then
                if direct.cost ~= total then
                    endDirect("Цена изменилась. Нажми «Купить» ещё раз для новой котировки.")
                end
            else
                direct.quoted = true
                direct.cost = total
                direct.profit = direct.vendor - total
                showDirectQuote(direct)
            end
        end
        if pendingPurchase and pendingPurchase.commodity and type(total) == "number" and total > 0 then
            pendingPurchase.cost = total
        end
    elseif event=="COMMODITY_PURCHASE_SUCCEEDED" then
        local direct = directPurchase
        if direct and direct.commodity and direct.sent then
            recordPurchase(direct)
            endDirect("Товар выкуплен. Проверь почту.")
            if state.mode == "ready" then nextKey() end
            return
        end
        local purchase = pendingPurchase
        if purchase and purchase.commodity then
            pendingPurchase = nil
            if purchase.confirmed and purchase.cost then recordPurchase(purchase) end
        end
    elseif event=="COMMODITY_PURCHASE_FAILED" or event=="COMMODITY_PRICE_UNAVAILABLE" then
        if directPurchase and directPurchase.commodity then endDirect("Аукцион не подтвердил цену или покупку.") end
        if pendingPurchase and pendingPurchase.commodity then pendingPurchase = nil end
    elseif (event=="ADDON_ACTION_BLOCKED" or event=="ADDON_ACTION_FORBIDDEN") then
        if (...)==addon then
            if directPurchase then endDirect("Клиент заблокировал покупку. Используй «Открыть на ауке».")
            else db.auto=false; stop("Клиент заблокировал действие.") end
        end
    end
end
f:SetScript("OnEvent",function(frame,event,...)
    local ok,err=pcall(onEvent,frame,event,...)
    if not ok then stop("Ошибка аукциона: "..tostring(err)); say(tostring(err)) end
end)
local elapsed=0
local function update(_,dt)
    elapsed=elapsed+dt; if elapsed<0.25 then return end; elapsed=0
    if not db or not state.open then return end
    if state.mode=="idle" or state.mode=="handoff" then return end
    local age=GetTime()-state.since
    local mode=state.mode
    if mode=="direct" then
        if age > 20 then endDirect("Нет ответа или срок цены истёк. Проверь почту перед повтором.") end
    elseif mode=="cache" then
        if state.cacheWaitUntil then
            local remaining=math.ceil(state.cacheWaitUntil-GetTime())
            if remaining>0 then
                show("Жду данные о предметах: "..#state.retryRows.." строк, "..remaining.." сек.")
                return
            end
            state.rows=state.retryRows
            state.cacheIndex=1
            state.retrying=true
            state.cacheWaitUntil=nil
        end
        -- Cached entries are cheap; keep the limit on requests for uncached data.
        local last=math.min(state.cacheIndex+1199,#state.rows)
        local uncached=0
        local spendLimit=math.min(db.maxBuy, db.budget-state.spent, GetMoney())
        for i=state.cacheIndex,last do
            local row=state.rows[i]
            local key=row.itemKey
            local itemID=key and key.itemID
            if itemID and itemID>0 and row.minPrice and row.minPrice>0 and row.minPrice<=spendLimit then
                if db.vendorPrices[itemID] == nil then uncached=uncached+1 end
                local price=vendorPrice(itemID)
                if price==nil then
                    if state.retrying then
                        state.skipped=state.skipped+1
                    else
                        state.retryRows[#state.retryRows+1]=row
                        if not state.requestedItems[itemID] and C_Item.RequestLoadItemDataByID then
                            state.requestedItems[itemID]=true
                            C_Item.RequestLoadItemDataByID(itemID)
                        end
                    end
                elseif price==0 then
                    state.noVendor=state.noVendor+1
                else
                    local margin=price-row.minPrice
                    if margin>0 then
                        local maxCount=math.min(row.totalQuantity or 1, math.floor(spendLimit/row.minPrice))
                        local possibleProfit=margin*maxCount
                        if maxCount>0 and possibleProfit>=minimumProfit(maxCount) then
                            state.priority[#state.priority+1]={key=key, margin=possibleProfit}
                        end
                    end
                end
            end
            if uncached >= 200 then last=i; break end
        end
        show("Отбираю лоты по цене вендора: "..last.."/"..#state.rows)
        setProgress(last, #state.rows)
        state.cacheIndex=last+1
        if last==#state.rows then
            if not state.retrying and #state.retryRows>0 then
                state.cacheWaitUntil=GetTime()+12
            else
                table.sort(state.priority, function(a,b) return a.margin>b.margin end)
                local keys={}
                for _,candidate in ipairs(state.priority) do keys[#keys+1]=candidate.key end
                say("Быстрый отбор: "..#keys.." товаров требуют проверки лотов.")
                state.keys=keys
                nextKey()
            end
        end
    elseif mode=="browse" or mode=="moreBrowse" or mode=="search" then
        if age>30 then stop("Аукцион не принял запрос."); return end
        if not AH.IsThrottledMessageSystemReady() then return end
        if mode=="search" and not AH.GetItemKeyInfo(state.key) then
            show("Загружаю сведения о товаре "..state.cursor.."/"..#state.keys)
            if age>5 then state.timeouts=state.timeouts+1; nextKey() end
            return
        end
        state.ownQuery=true
        state.mode=mode=="search" and "searchWait" or "browseWait"
        state.since=GetTime()
        local ok,err
        if mode=="browse" then
            ok,err=pcall(AH.SendBrowseQuery,{searchString="",sorts={},filters={},itemClassFilters={}})
        elseif mode=="moreBrowse" then ok,err=pcall(AH.RequestMoreBrowseResults)
        else ok,err=pcall(AH.SendSearchQuery,state.key,{},true) end
        state.ownQuery=false
        if not ok then stop("Ошибка API: "..tostring(err)); return end
        if state.mode=="browseWait" then show("Загружаю страницу "..(state.browsePages+1).." аукциона…")
        elseif state.mode=="searchWait" then
            show("Проверяю лоты: "..state.cursor.."/"..#state.keys)
            setProgress(state.cursor, #state.keys)
        end
    elseif mode=="searchWait" and age>12 then
        state.timeouts=state.timeouts+1; nextKey()
    elseif mode=="browseWait" and age>25 then
        stop("Нет ответа на запрос аукциона.")

    end

end
f:SetScript("OnUpdate",function(frame,dt)
    local ok,err=pcall(update,frame,dt)
    if not ok then stop("Ошибка сканирования: "..tostring(err)); say(tostring(err)) end
end)
for _,e in ipairs({"ADDON_LOADED","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED","AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "ITEM_SEARCH_RESULTS_UPDATED","COMMODITY_SEARCH_RESULTS_UPDATED","COMMODITY_SEARCH_RESULTS_RECEIVED","AUCTION_HOUSE_PURCHASE_COMPLETED","COMMODITY_PRICE_UPDATED","COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED","COMMODITY_PRICE_UNAVAILABLE",
    "ADDON_ACTION_BLOCKED","ADDON_ACTION_FORBIDDEN"}) do f:RegisterEvent(e) end


-- The minimap only opens a view. Scans and purchases still require their own controls.
local summary
local function launch()
    if state.open then
        if summary then summary:Hide() end
        SlashCmdList.FOREVERVENDORSNIPER("")
        return
    end
    if not FVS_Profit then return end
    if summary and summary:IsShown() then summary:Hide(); return end
    if not summary then
        summary=CreateFrame("Frame","ForeverVendorSniperSummary",UIParent,"PortraitFrameTemplate")
        summary:SetSize(398,224)
        summary:SetPoint("CENTER")
        summary:SetFrameStrata("DIALOG")
        summary:SetClampedToScreen(true)
        summary:SetMovable(true)
        summary:EnableMouse(true)
        summary:RegisterForDrag("LeftButton")
        summary:SetScript("OnDragStart",summary.StartMoving)
        summary:SetScript("OnDragStop",summary.StopMovingOrSizing)
        summary:RegisterEvent("AUCTION_HOUSE_SHOW")
        summary:SetScript("OnEvent",summary.Hide)
        table.insert(UISpecialFrames,"ForeverVendorSniperSummary")
        if summary.SetTitle then summary:SetTitle("Forever Vendor Sniper")
        elseif summary.TitleText then summary.TitleText:SetText("Forever Vendor Sniper") end
        if summary.SetPortraitToAsset then summary:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Spyglass_02") end
        local box=section(summary)
        box:SetPoint("TOPLEFT",14,-65)
        box:SetSize(370,104)
        local title=label(summary,"GameFontNormal","Сделки персонажа")
        title:SetPoint("TOPLEFT",74,-37)
        summary.lines={}
        for i,name in ipairs({"Всего сделок","Выкуп","Продажа торговцу","Ожидаемая прибыль"}) do
            local l=label(box,"GameFontHighlight",name)
            l:SetPoint("TOPLEFT",14,-12-(i-1)*22)
            local amount=label(box,"GameFontNormal","")
            amount:SetPoint("RIGHT",box,"TOPRIGHT",-14,-19-(i-1)*22)
            summary.lines[i]=amount
        end
        local help=label(summary,"GameFontHighlightSmall","У аукциониста нажми значок подзорной трубы, чтобы открыть вкладку «Сканер».")
        help:SetSize(350,36)
        help:SetPoint("BOTTOM",0,15)
    end
    local p=FVS_Profit
    summary.lines[1]:SetText(p.count)
    summary.lines[2]:SetText(money(p.spent))
    summary.lines[3]:SetText(money(p.vendor))
    summary.lines[4]:SetText(money(p.vendor-p.spent))
    summary:Show()
end
ns.ClassicUI.launcher({
 title="Forever Vendor Sniper",command="/fvs",icon="Interface\\Icons\\INV_Misc_Spyglass_02",
 degrees=250,key="minimapAngle",db=function() return db end,click=launch,
 hint="ЛКМ — сводка сделок, у аукциониста — вкладка «Сканер»"
})
