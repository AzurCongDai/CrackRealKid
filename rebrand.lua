--[[
  rebrand.lua  —  wrapper đè tem + chặn telemetry
  Chạy TRƯỚC khi load hub:

      loadstring(readfile("rebrand.lua"))()
      -- rồi load hub như bình thường

  Hoặc gộp luôn:
      loadstring(readfile("rebrand.lua"))()
      getgenv().Key = ""
      loadstring(game:HttpGet("...main.lua"))()
]]

local CFG = {
    NewName    = "Realkid Crack 1.0.0",
    NewDiscord = "https://discord.gg/Sx73nFH86",
    OldBrands  = { "RealKid", "Real Kid", "RealKidHub", "realkidhub", "Immortal" },

    -- điền từ output của find_brand.lua:  ["rbxassetid://TEM_GOC"] = "rbxassetid://LOGO_MAY"
    ImageSwap  = {},

    KillTelemetry = true,
    BlockHosts = { "bot-hosting.cloud", "cfcn50u9ih", "pastefy.app" },
}

local Players    = game:GetService("Players")
local CoreGui    = game:GetService("CoreGui")
local StarterGui = game:GetService("StarterGui")
local lp         = Players.LocalPlayer

local function pat(s)
    return (tostring(s):gsub("(%W)", "%%%1"))
end

local NEWDISC = tostring(CFG.NewDiscord):gsub("^https?://", "")

local function scrub(str)
    if type(str) ~= "string" or str == "" then return str end
    local out = str
    if NEWDISC ~= "" then
        out = out:gsub("https?://discord%.gg/[%w%-_]+", "https://" .. NEWDISC)
        out = out:gsub("https?://discord%.com/invite/[%w%-_]+", "https://" .. NEWDISC)
        out = out:gsub("discord%.gg/[%w%-_]+", NEWDISC)
        out = out:gsub("discord%.com/invite/[%w%-_]+", NEWDISC)
    end
    for _, b in ipairs(CFG.OldBrands) do
        out = out:gsub(pat(b), CFG.NewName)
    end
    return out
end

-- 1. chặn telemetry (bot-hosting.cloud / pastefy)
if CFG.KillTelemetry then
    local hosts = CFG.BlockHosts
    local function blocked(url)
        if type(url) ~= "string" then return false end
        for _, h in ipairs(hosts) do
            if url:find(h, 1, true) then return true end
        end
        return false
    end

    local FAKE = { StatusCode = 200, StatusMessage = "OK", Body = "{}", Headers = {}, Success = true }

    local function wrapReq(fn)
        if type(fn) ~= "function" then return nil end
        local w = function(t, ...)
            if type(t) == "table" and t.Url and blocked(tostring(t.Url)) then
                return FAKE
            end
            return fn(t, ...)
        end
        if newcclosure then
            local ok, nc = pcall(newcclosure, w)
            if ok and nc then return nc end
        end
        return w
    end

    local g = getgenv()
    for _, name in ipairs({ "request", "http_request" }) do
        if type(g[name]) == "function" then g[name] = wrapReq(g[name]) end
    end
    for _, lib in ipairs({ "syn", "http", "fluxus" }) do
        if type(g[lib]) == "table" and type(g[lib].request) == "function" then
            g[lib].request = wrapReq(g[lib].request)
        end
    end

    local ogGet = game.HttpGet
    if type(ogGet) == "function" then
        local w = function(self, url, ...)
            if blocked(tostring(url)) then return "" end
            return ogGet(self, url, ...)
        end
        if newcclosure then
            local ok, nc = pcall(newcclosure, w)
            game.HttpGet = (ok and nc) or w
        else
            game.HttpGet = w
        end
    end
end

-- 2. sạch console
local rawprint, rawwarn = print, warn
print = function(...)
    local a = table.pack(...)
    for i = 1, a.n do
        if type(a[i]) == "string" then a[i] = scrub(a[i]) end
    end
    return rawprint(table.unpack(a, 1, a.n))
end
warn = function(...)
    local a = table.pack(...)
    for i = 1, a.n do
        if type(a[i]) == "string" then a[i] = scrub(a[i]) end
    end
    return rawwarn(table.unpack(a, 1, a.n))
end

-- 3. notification
local ogSet = StarterGui.SetCore
if type(ogSet) == "function" then
    StarterGui.SetCore = function(self, name, arg)
        if name == "SendNotification" and type(arg) == "table" then
            if type(arg.Title) == "string" then arg.Title = scrub(arg.Title) end
            if type(arg.Text)  == "string" then arg.Text  = scrub(arg.Text)  end
            if arg.Title == nil then arg.Title = CFG.NewName end
        end
        return ogSet(self, name, arg)
    end
end

-- 4. đè tem đã render
local tagged = setmetatable({}, { __mode = "k" })
local conn = {}
local function watch(inst, prop, fn)
    local c = inst:GetPropertyChangedSignal(prop):Connect(fn)
    conn[inst] = c
    inst.AncestryChanged:Connect(function()
        local cc = conn[inst]
        if cc then cc:Disconnect() end
        conn[inst] = nil
        tagged[inst] = nil
    end)
end

local function handle(inst)
    if tagged[inst] then return end

    if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
        tagged[inst] = true
        local function fix()
            local t = inst.Text
            if type(t) == "string" and t ~= "" then
                local n = scrub(t)
                if n ~= t then inst.Text = n end
            end
        end
        fix()
        watch(inst, "Text", fix)

    elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
        tagged[inst] = true
        local function fix()
            local img = inst.Image
            local swap = img and CFG.ImageSwap[img]
            if swap and swap ~= img then inst.Image = swap end
        end
        fix()
        watch(inst, "Image", fix)
    end
end

local function sweep(root)
    if not root then return end
    for _, d in ipairs(root:GetDescendants()) do
        handle(d)
    end
end

task.spawn(function()
    while true do
        pcall(sweep, CoreGui)
        local pg = lp and lp.Parent and lp:FindFirstChild("PlayerGui")
        if pg then pcall(sweep, pg) end
        task.wait(0.4)
    end
end)

if not _G.__REBRAND_PRINTED then
    _G.__REBRAND_PRINTED = true
    rawprint(("[rebrand] ON  ->  %s | %s"):format(CFG.NewName, CFG.NewDiscord))
end

return { CFG = CFG, scrub = scrub }
