local addonName, ns = ...
ns.version = C_AddOns.GetAddOnMetadata(addonName, "Version")

local function update(addon, enabledKey, keys, hide, hidden)
    if not C_AddOns.IsAddOnLoaded(addon) then return end
    local enabled = Settings.GetSetting(addon .. "_" .. enabledKey)
    if not enabled or enabled:GetValue() ~= true then return end
    for _, key in ipairs(keys) do
        local id = addon .. "_" .. key
        local setting = Settings.GetSetting(id)
        if setting then
            if hide and setting:GetValue() == true then
                hidden[id] = true
                setting:SetValue(false)
            elseif not hide and hidden[id] then
                if setting:GetValue() == false then setting:SetValue(true) end
                hidden[id] = nil
            end
        end
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, name)
    if name ~= addonName then return end
    self:UnregisterEvent(event)
    self:SetScript("OnEvent", nil)

    if type(MelotechHubDB) ~= "table" then MelotechHubDB = {} end
    local db = MelotechHubDB
    -- The UI-only prototype could save a checked box without hiding anything.
    if type(db.hidden) ~= "table" then db.hidden = {} end
    if not db.schema then
        if not next(db.hidden) then db.streamerMode = false end
        db.schema = 1
    end
    local function apply()
        local hide = db.enabled and db.streamerMode
        update("MelotechGuildOnline", "enabled", {"showNotes", "showOfficerNotes"}, hide, db.hidden)
        update("MelotechChat", "Enabled",
            {"showGuild", "showParty", "showWhispers", "worldAnnouncements", "worldChatter"}, hide, db.hidden)
    end
    local function checkbox(page, key, label, default, tip)
        if type(db[key]) ~= "boolean" then db[key] = default end
        local function set(value)
            if type(value) ~= "boolean" or db[key] == value then return end
            db[key] = value
            if db.streamerMode then apply() end
        end
        local setting = Settings.RegisterProxySetting(page, addonName .. "_" .. key,
            Settings.VarType.Boolean, label, default, function() return db[key] end, set)
        Settings.CreateCheckbox(page, setting, tip)
    end

    local root = Settings.RegisterVerticalLayoutCategory("Melotech Hub")
    checkbox(root, "enabled", "Enabled", true)

    local page = Settings.RegisterVerticalLayoutSubcategory(root, "Streaming")
    local button = CreateSecureDelegate and CreateSecureDelegate(CreateSettingsButtonInitializer)
        or CreateSettingsButtonInitializer
    local function open()
        if InCombatLockdown() then return end
        if C_SettingsUtil and C_SettingsUtil.OpenSettingsPanel and securecallfunction then
            securecallfunction(C_SettingsUtil.OpenSettingsPanel, page:GetID())
        else
            Settings.OpenToCategory(page:GetID())
        end
    end
    Settings.RegisterInitializer(root, button("Streaming", OPEN or "Open", open, nil, false))
    if type(db.streamerMode) ~= "boolean" then db.streamerMode = false end
    local streaming = Settings.RegisterAddOnSetting(page, addonName .. "_streamerMode",
        "streamerMode", db, Settings.VarType.Boolean, "Streamer mode", false)
    streaming:SetValueChangedCallback(function()
        if db.enabled then apply() end
    end)
    Settings.CreateCheckbox(page, streaming,
        "Hide Guild Online notes and show only loot in Melotech Chat. Only loaded, enabled addons are affected.")
    Settings.RegisterAddOnCategory(root)
end)
