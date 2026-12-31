assert(_VERSION == "Lua 5.1")
local function contents(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a")
    f:close()
    return (text:gsub("\r", ""))
end

local toc = contents("MelotechHub.toc")
local function valid(text)
    assert(text:find("## SavedVariables: MelotechHubDB\n", 1, true))
    assert(text:find("## Interface: 16001\n", 1, true))
    assert(text:find("## Title: Melotech: Hub\n", 1, true))
    assert(not text:find("## OptionalDeps:", 1, true))
    assert(text:find("MelotechSmall.tga\n", 1, true))
    for line in text:gmatch("[^\n]+") do
        assert(line:sub(1,1) == "#" or line == "MelotechHub.lua")
    end
    assert(text:match("\nMelotechHub%.lua%s*$"))
end
valid(toc)
assert(not pcall(valid, "## OptionalDeps: Example\n"..toc))
for _, bad in ipairs({"MelotechHubDB","16001","MelotechSmall","MelotechHub.lua"}) do
    assert(not pcall(valid, (toc:gsub(bad, "bad"))))
end
local version = assert(toc:match("## Version: (%d+%.%d+%.%d+)"))
assert(contents("CHANGELOG.md"):find("## " .. version .. "\n", 1, true))
for _, file in ipairs({"LICENSE","BRANDING.md"}) do
    assert(#contents(file)>100 and contents("README.md"):find("("..file..")",1,true))
end

local loaded, values, writes, reads = {}, {}, 0, 0
local function boot(saved)
    local before=reads
    local root, page, handlers = {}, {GetID=function() return 73 end}, {}
    local combat, opens, violations = false, 0, 0
    local function forbidden(_, key)
        violations=violations+1
        error("Unexpected access: "..tostring(key))
    end
    local function guard(t) return setmetatable(t,{__index=forbidden,__newindex=forbidden}) end
    local frame=guard({
        RegisterEvent=function(_,e) assert(e=="ADDON_LOADED") handlers[e]=true end,
        UnregisterEvent=function(_,e) handlers[e]=nil end,
        SetScript=function(_,k,f) assert(k=="OnEvent") handlers[k]=f end,
    })
    local api=guard({
        GetSetting=function(id)
            if id=="Other" then forbidden(nil,id) end
            reads=reads+1
            if values[id]==nil then return end
            return {GetValue=function() return values[id] end,
                SetValue=function(_,value)
                    assert(values[id]~=value)
                    values[id]=value
                    writes=writes+1
                end}
        end,
        VarType={Boolean="boolean"},
        RegisterVerticalLayoutCategory=function(title) assert(title=="Melotech Hub") return root end,
        RegisterVerticalLayoutSubcategory=function(parent,title)
            assert(parent==root and title=="Streaming") return page
        end,
        RegisterProxySetting=function(c,id,kind,label,default,get,set)
            assert(kind=="boolean" and type(get())=="boolean")
            assert(c==root and id=="MelotechHub_enabled")
            return {page=c,label=label,get=get,set=set,default=default}
        end,
        RegisterAddOnSetting=function(c,id,key,db,kind,label,default)
            assert(c==page and id=="MelotechHub_streamerMode" and key=="streamerMode")
            assert(kind=="boolean" and type(db[key])=="boolean" and default==false)
            local callback
            return {page=c,label=label,default=default,get=function() return db[key] end,
                SetValueChangedCallback=function(_,fn) callback=fn end,
                set=function(value)
                    if type(value)=="boolean" and db[key]~=value then
                        db[key]=value
                        callback(nil,value)
                    end
                end}
        end,
        CreateCheckbox=function(c,s) assert(s.page==c) c[#c+1]=s end,
        RegisterInitializer=function(c,row) assert(c==root) c[#c+1]=row end,
        RegisterAddOnCategory=function(c) assert(c==root) end,
    })
    local env=guard({
        MelotechHubDB=saved or false, type=type, Settings=api, ipairs=ipairs, next=next,
        CreateFrame=function() return frame end,
        C_AddOns=guard({IsAddOnLoaded=function(id)
            reads=reads+1
            return loaded[id]
        end,GetAddOnMetadata=function(n,k)
            assert(n=="MelotechHub" and k=="Version") return version
        end}),
        CreateSecureDelegate=function(f) return f end, OPEN="Open",
        CreateSettingsButtonInitializer=function(title,label,click,_,search)
            assert(title=="Streaming" and label=="Open" and search==false)
            return {click=click}
        end,
        InCombatLockdown=function() return combat end,
        securecallfunction=function(f,id) f(id) end,
        C_SettingsUtil={OpenSettingsPanel=function(id) assert(id==73) opens=opens+1 end},
    })
    local ns={}
    setfenv(assert(loadfile("MelotechHub.lua")),env)("MelotechHub",ns)
    handlers.OnEvent(frame,"ADDON_LOADED","Other")
    assert(#root==0)
    handlers.OnEvent(frame,"ADDON_LOADED","MelotechHub")
    assert(ns.version==version and not next(handlers))
    assert(#root==2 and root[1].label=="Enabled" and root[1].default==true)
    assert(#page==1 and page[1].label=="Streamer mode" and page[1].default==false)
    local enabled,stream=root[1],page[1]
    local a,b=enabled.get(),stream.get()
    combat=true
    root[2].click()
    assert(opens==0)
    combat=false
    root[2].click()
    assert(opens==1 and enabled.get()==a and stream.get()==b)
    assert(reads==before)
    local function verify() assert(violations==0,"Unexpected API access") end
    verify()
    for _,probe in ipairs({
        function() frame:SetFocus() end,
        function() env.GetBindingAction("PAD1") end,
        function() env.SetOverrideBinding() end,
        function() env.Settings.GetSetting("Other") end,
        function() env.OtherDB={} end,
    }) do
        assert(not pcall(probe) and violations==1 and not pcall(verify))
        violations=0
    end
    return env.MelotechHubDB,enabled,stream,verify
end

local db,e,s,verify=boot()
assert(e.get() and not s.get())
-- Simulate the data change only. Back and D-pad routing require the client.
for _,value in ipairs({true,false}) do
    s.set(value)
    assert(db.streamerMode==value and e.get() and s.get()==value)
    verify()
end
s.set(true)
e.set(false)
e.set(false)
s.set("bad")
assert(db.streamerMode and not db.enabled)
verify()
for _,enabled in ipairs({false,true}) do
    for _,streaming in ipairs({false,true}) do
        db,e,s,verify=boot({schema=1,enabled=enabled,streamerMode=streaming})
        assert(e.get()==enabled and s.get()==streaming)
        e.set(not enabled)
        assert(s.get()==streaming)
        e.set(enabled)
        s.set(not streaming)
        s.set(not streaming)
        assert(db.enabled==enabled and db.streamerMode~=streaming)
        for k in pairs(db) do assert(k=="enabled" or k=="streamerMode" or k=="schema" or k=="hidden") end
        verify()
    end
end
loaded.MelotechGuildOnline,loaded.MelotechChat=true,true
values={MelotechGuildOnline_enabled=true, MelotechGuildOnline_showNotes=true,
    MelotechGuildOnline_showOfficerNotes=false, MelotechGuildOnline_showFullNames=false,
    MelotechChat_Enabled=true, MelotechChat_showGuild=true, MelotechChat_showParty=false,
    MelotechChat_showWhispers=true, MelotechChat_worldAnnouncements=true, MelotechChat_worldChatter=true}
local initial={}
for k,v in pairs(values) do initial[k]=v end
db,e,s,verify=boot({streamerMode=true,hidden={},restore={MelotechChat={showParty=true}}})
assert(not s.get() and writes==0)
s.set(true)
s.set(true)
assert(writes==5)
for id,v in pairs(values) do assert(v==(id=="MelotechGuildOnline_enabled" or id=="MelotechChat_Enabled")) end
verify()
db,e,s,verify=boot(db)
assert(s.get())
s.set(false)
assert(writes==10 and not next(db.hidden))
for k,v in pairs(initial) do assert(values[k]==v) end
loaded.MelotechGuildOnline=false
values.MelotechChat_Enabled=false
s.set(true)
assert(writes==10)
e.set(false)
loaded.MelotechGuildOnline=true
values.MelotechChat_Enabled=true
values.MelotechChat_showWhispers=nil
e.set(true)
assert(writes==14)
e.set(false)
assert(writes==18 and values.MelotechGuildOnline_showNotes and values.MelotechChat_showGuild)
verify()
print("Hub settings, migration, toggle-only integration, reload recovery and input guards passed")
