--[[
  loader_nokey.lua  —  v4  |  "Cracked By AzurJ"
  ============================================================
  MỘT FILE DUY NHẤT. Không cần rebrand.lua, không cần file thứ 2,
  không key, không HWID, không gọi server check nào. Load là chạy.

  Khác biệt so với v2/v3 (bản cũ hay "không có tác dụng"):
    1. GỘP rebrand vào thẳng loader. Bản cũ tách 2 file: loader đi tải
       rebrand.lua từ GitHub -> raw GitHub throttle / cache / 404 là rebrand
       không chạy, menu vẫn mở nhưng tem còn nguyên = nhìn như vô dụng.
       v4 chỉ cần 1 URL, không có điểm chết thứ 2.
    2. KHÔNG tải rebrand từ repo nữa. Repo của mày đang giữ bản rebrand cũ
       (NewName = "Realkid Crack 1.0.0"), tải về là tên bị đè về bản cũ.
       v4 bỏ hẳn nhánh đó, tên nằm cứng trong file này.
    3. Thêm hook Instance.new: bắt TextLabel/TextButton NGAY LÚC sinh ra,
       không đợi quét 0.4s sau -> tem không kịp hiện chữ gốc.
    4. Quét nhanh 0.1s trong 6 giây đầu (lúc menu đang build), sau đó 0.5s.
    5. Có watermark riêng vẽ đè lên, nhìn là biết brand đã ăn.
    6. Bỏ hook game.HttpGet (v3 hook cái này có thể làm hub lỗi chain).
    7. Mọi hook đều pcall, hook nào fail thì bỏ qua, KHÔNG chết cả script.

  Dùng:
    loadstring(readfile("loader_nokey.lua"))()
    -- hoặc host GitHub:
    loadstring(game:HttpGet("https://raw.githubusercontent.com/AzurCongDai/CrackRealKid/main/loader_nokey.lua?v=4"))()

  Lệnh phụ (gõ trong executor khi menu đã hiện):
    getgenv().BrandScan()                  -- in toàn bộ chữ/ảnh đang render
    getgenv().BrandRename("Tên Cũ", "Cracked By AzurJ")  -- thêm 1 cặp thay tay
    getgenv().BrandWatermark = false       -- tắt watermark góc màn hình
    getgenv().NokeyForce = true            -- xoá cache, tải lại từ đầu
    getgenv().NokeyDebug = true            -- in từng tầng đang chạy
]]

local CFG = {
    -- ========== TÊN HIỂN THỊ ==========
    Brand      = "Cracked By AzurJ",
    NewDiscord = "discord.gg/Sx73nFH86",   -- để "" nếu không muốn đổi link discord

    -- ========== NGUỒN HUB ==========
    HubEntry = "https://raw.githubusercontent.com/realkidhub/realkid/refs/heads/main/main.lua",

    -- ========== TEM CẦN ĐÈ ==========
    -- xếp theo độ dài giảm dần lúc chạy, cụm dài thay trước cho khỏi ăn nửa chừng
    OldBrands = {
        "Realkid Crack 1.0.0",
        "Realkid Crack",
        "Fruit Hub VN",
        "RealKid Hub",
        "RealKidHub",
        "realkidhub",
        "RealKid",
        "Real Kid",
        "Immortal Hub",
        "ImmortalHub",
        "Immortal",
        "x2RunE",
    },

    -- ảnh cần đổi:  ["rbxassetid://TEM_GOC"] = "rbxassetid://LOGO_MAY"
    ImageSwap = {},

    -- ========== CHẶN TELEMETRY ==========
    -- CHỈ chặn logger. TUYỆT ĐỐI không thêm luaw.dev / github / pages.dev
    -- vào đây: đó là đường tải script, chặn là menu không hiện.
    KillTelemetry = true,
    BlockHosts = { "bot-hosting.cloud", "cfcn50u9ih", "pastefy.app" },

    -- ========== CACHE ==========
    UrlCache         = true,
    UrlCacheMaxAge   = 60 * 60 * 3,
    FinalCache       = true,
    FinalCacheMaxAge = 60 * 60 * 2,
    CachePrefix      = "azurj_",

    -- ========== GIAO DIỆN ==========
    Watermark      = true,
    ScanFast       = 0.1,    -- giây / lần trong 6s đầu
    ScanFastWindow = 6,
    ScanSlow       = 0.5,    -- giây / lần sau đó

    Console = true,
    Debug   = false,
}

-- =====================================================================
--  0. MÔI TRƯỜNG
-- =====================================================================
local G = (getgenv and getgenv()) or _G
if G.NokeyDebug then CFG.Debug = true end

local rawprint, rawwarn = print, warn
local T0 = os.clock()

local function el() return string.format("%.2fs", os.clock() - T0) end

local function log(...)
    if not CFG.Console then return end
    local n = select("#", ...)
    local t = {}
    for i = 1, n do t[i] = tostring((select(i, ...))) end
    pcall(rawprint, "[azurj " .. el() .. "] " .. table.concat(t, " "))
end

local function svc(name)
    local ok, s = pcall(function() return game:GetService(name) end)
    if ok and s ~= nil then return s end
    return nil
end

local Players = svc("Players")
local lp = nil
if Players then
    local ok, p = pcall(function() return Players.LocalPlayer end)
    if ok then lp = p end
end

-- =====================================================================
--  1. FILE IO
-- =====================================================================
local function readFile(p)
    if type(readfile) ~= "function" then return nil end
    if type(isfile) == "function" then
        local ok, yes = pcall(isfile, p)
        if ok and not yes then return nil end
    end
    local ok, d = pcall(readfile, p)
    if ok and type(d) == "string" and #d > 0 then return d end
    return nil
end

local function writeFile(p, d)
    if type(writefile) ~= "function" then return false end
    return (pcall(writefile, p, d)) and true or false
end

local function delFile(p)
    if type(delfile) == "function" then pcall(delfile, p) end
end

local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return tostring(h)
end

-- =====================================================================
--  2. HTTP
-- =====================================================================
local function rawHttp(url)
    local fn
    for _, name in ipairs({ "request", "http_request" }) do
        if type(G[name]) == "function" then fn = G[name] break end
    end
    if not fn and type(syn) == "table" and type(syn.request) == "function" then fn = syn.request end

    if fn then
        local ok, res = pcall(fn, { Url = url, Method = "GET" })
        if ok and type(res) == "table" then
            local body = res.Body or res.body
            if type(body) == "string" and #body > 0 then
                return body, res.StatusCode or res.Status or 200
            end
            return nil, res.StatusCode or res.Status or 0, "body rỗng"
        end
        if not ok then log("request lỗi: " .. tostring(res)) end
    end

    for _, name in ipairs({ "HttpGetAsync", "HttpGet" }) do
        local f = game[name]
        if type(f) == "function" then
            local ok, b = pcall(f, game, url)
            if ok and type(b) == "string" and #b > 0 then return b, 200 end
        end
    end
    return nil, 0, "không có hàm http nào dùng được"
end

local realLoadstring = (type(loadstring) == "function" and loadstring) or load

local function isHtml(s)
    local head = s:sub(1, 200):lower()
    return head:find("<!doctype html", 1, true) ~= nil
        or head:find("<html", 1, true) ~= nil
        or head:find("<head", 1, true) ~= nil
end

-- =====================================================================
--  3. CACHE
-- =====================================================================
local function urlCachePath(url) return CFG.CachePrefix .. hash(url) .. ".tmp" end

local function cacheRead(url)
    if not CFG.UrlCache then return nil end
    local raw = readFile(urlCachePath(url))
    if not raw then return nil end
    local ts, body = raw:match("^(%d+)\n(.*)$")
    if not ts or not body or #body < 8 then return nil end
    local age = os.time() - tonumber(ts)
    if age < 0 or age > CFG.UrlCacheMaxAge then return nil end
    return body
end

local function cacheWrite(url, body)
    if not CFG.UrlCache or type(body) ~= "string" or #body < 8 then return end
    writeFile(urlCachePath(url), tostring(os.time()) .. "\n" .. body)
end

local function fetch(url, tag)
    local c = cacheRead(url)
    if c then
        if CFG.Debug then log(("cache  %-8s %6dB  %s"):format(tag or "?", #c, url)) end
        return c
    end
    local st = os.clock()
    local body, code, err = rawHttp(url)
    local dt = os.clock() - st
    code = tonumber(code) or 0

    if body and code >= 200 and code < 300 and not isHtml(body) then
        cacheWrite(url, body)
        log(("tải %-8s HTTP %s  %6dB  %.2fs"):format(tag or "?", tostring(code), #body, dt))
        return body
    end

    if body and isHtml(body) then
        log(("TẢI HỎNG %-8s trả HTML (403/chặn)  %.2fs  %s"):format(tag or "?", dt, url))
    else
        log(("TẢI HỎNG %-8s HTTP %s  %.2fs  %s  %s"):format(tag or "?", tostring(code), dt, url, tostring(err or "")))
    end
    return nil
end

local function finalCachePath() return CFG.CachePrefix .. "final.tmp" end

local function finalRead()
    if not CFG.FinalCache then return nil end
    local raw = readFile(finalCachePath())
    if not raw then return nil end
    local ts, pid, gid, src = raw:match("^(%d+)\n(%-?%d+)\n(%-?%d+)\n(.*)$")
    if not ts or not src or #src < 20000 then return nil end
    if tonumber(pid) ~= game.PlaceId or tonumber(gid) ~= game.GameId then return nil end
    local age = os.time() - tonumber(ts)
    if age < 0 or age > CFG.FinalCacheMaxAge then return nil end
    return src
end

local function finalWrite(src)
    if not CFG.FinalCache or type(src) ~= "string" or #src < 20000 then return end
    writeFile(finalCachePath(), table.concat({ os.time(), game.PlaceId, game.GameId, src }, "\n"))
end

-- =====================================================================
--  4. BRAND ENGINE  (đè tem)
-- =====================================================================
local NEWNAME = tostring(CFG.Brand)
local NEWDISC = tostring(CFG.NewDiscord or ""):gsub("^https?://", "")
local NEWDISCURL = (NEWDISC ~= "") and ("https://" .. NEWDISC) or ""

-- escape ký tự đặc biệt cho pattern
local function esc(s) return (tostring(s):gsub("(%W)", "%%%1")) end
-- escape ký tự % trong replacement của gsub
local function escr(s) return (tostring(s):gsub("%%", "%%%%")) end

local REPL = escr(NEWNAME)
local REPLDISC = escr(NEWDISC)
local REPLDISCURL = escr(NEWDISCURL)

-- danh sách brand: thêm biến thể hoa/thường, sắp dài -> ngắn
local brandSet, brandList = {}, {}
local function addBrand(w)
    if type(w) ~= "string" or w == "" then return end
    if brandSet[w] then return end
    brandSet[w] = true
    brandList[#brandList + 1] = w
end
for _, w in ipairs(CFG.OldBrands or {}) do
    addBrand(w)
    addBrand(w:lower())
    addBrand(w:upper())
end
table.sort(brandList, function(a, b) return #a > #b end)

-- cặp thay tay do người dùng thêm
local manualPairs = {}

local function scrub(str)
    if type(str) ~= "string" or str == "" then return str end
    local out = str

    -- discord trước (đổi link trước khi đổi tên, tránh ăn vào tên)
    -- LƯU Ý: KHÔNG thêm pattern trần "discord.gg" vào đây. Bản cũ có nó và nó
    -- match luôn cái link vừa thay -> nối chuỗi vô hạn, text dài cả trăm ký tự,
    -- UI vỡ layout. Đây là 1 trong các lý do bản cũ "không có tác dụng".
    if NEWDISC ~= "" then
        out = out:gsub("https?://discord%.gg/[%w%-_]+", REPLDISCURL)
        out = out:gsub("https?://discord%.com/invite/[%w%-_]+", REPLDISCURL)
        out = out:gsub("discord%.gg/[%w%-_]+", REPLDISC)
        out = out:gsub("discord%.com/invite/[%w%-_]+", REPLDISC)
    end

    -- brand
    for i = 1, #brandList do
        local b = brandList[i]
        if out:find(b, 1, true) then
            out = out:gsub(esc(b), REPL)
        end
    end

    -- cặp thay tay
    for i = 1, #manualPairs, 2 do
        local from, to = manualPairs[i], manualPairs[i + 1]
        if from and to and out:find(from, 1, true) then
            out = out:gsub(esc(from), escr(to))
        end
    end

    return out
end

-- chỉnh tay khi biết đúng chuỗi tem
G.BrandRename = function(from, to)
    if type(from) ~= "string" or from == "" then return false end
    manualPairs[#manualPairs + 1] = from
    manualPairs[#manualPairs + 1] = tostring(to or NEWNAME)
    pcall(rawprint, ("[azurj] thêm cặp thay: %s -> %s"):format(from, tostring(to or NEWNAME)))
    return true
end

-- ---------- 4a. chặn telemetry ----------
if CFG.KillTelemetry then
    local hosts = CFG.BlockHosts or {}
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
            if type(t) == "table" and t.Url and blocked(tostring(t.Url)) then return FAKE end
            return fn(t, ...)
        end
        if newcclosure then
            local ok, nc = pcall(newcclosure, w)
            if ok and nc then return nc end
        end
        return w
    end

    pcall(function()
        for _, name in ipairs({ "request", "http_request" }) do
            if type(G[name]) == "function" then G[name] = wrapReq(G[name]) end
        end
        for _, lib in ipairs({ "syn", "http", "fluxus" }) do
            if type(G[lib]) == "table" and type(G[lib].request) == "function" then
                G[lib].request = wrapReq(G[lib].request)
            end
        end
    end)

    -- game.HttpGet: chỉ chặn host telemetry, KHÔNG cache (bản v3 cache ở đây gây lỗi chain)
    pcall(function()
        local ogGet = game.HttpGet
        if type(ogGet) ~= "function" then return end
        local w = function(self, url, ...)
            if blocked(tostring(url)) then return "{}" end
            return ogGet(self, url, ...)
        end
        if newcclosure then
            local ok, nc = pcall(newcclosure, w)
            game.HttpGet = (ok and nc) or w
        else
            game.HttpGet = w
        end
    end)
end

-- ---------- 4b. console ----------
pcall(function()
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
end)

-- ---------- 4c. notification ----------
pcall(function()
    local SG = svc("StarterGui")
    if not SG then return end
    local ogSet = SG.SetCore
    if type(ogSet) ~= "function" then return end
    SG.SetCore = function(self, name, arg)
        if name == "SendNotification" and type(arg) == "table" then
            if type(arg.Title) == "string" then arg.Title = scrub(arg.Title) else arg.Title = NEWNAME end
            if type(arg.Text) == "string" then arg.Text = scrub(arg.Text) end
        end
        return ogSet(self, name, arg)
    end
end)

-- ---------- 4d. Drawing API ----------
do
    local D = G.Drawing or rawget(_G, "Drawing")
    if type(D) == "table" and type(D.new) == "function" then
        local ogNew = D.new
        local function wrapObj(obj)
            if type(obj) ~= "table" and type(obj) ~= "userdata" then return obj end
            local okMt, mt = pcall(function() return getrawmetatable(obj) end)
            if not okMt or type(mt) ~= "table" or type(mt.__newindex) ~= "function" then return obj end
            if setreadonly then pcall(setreadonly, mt, false) end
            local old = mt.__newindex
            mt.__newindex = function(t, k, v)
                if (k == "Text" or k == "Text2" or k == "Name") and type(v) == "string" then
                    v = scrub(v)
                end
                return old(t, k, v)
            end
            if setreadonly then pcall(setreadonly, mt, true) end
            return obj
        end
        local okHook = pcall(function()
            D.new = function(cls, ...)
                local obj = ogNew(cls, ...)
                if cls == "Text" or cls == "Image" then pcall(wrapObj, obj) end
                return obj
            end
        end)
        if not okHook then log("bỏ qua hook Drawing (executor chặn)") end
    end
end

-- ---------- 4e. bắt instance lúc sinh ra ----------
local tagged = setmetatable({}, { __mode = "k" })
local conns  = setmetatable({}, { __mode = "k" })
local stats  = { swept = 0, texts = 0, changed = 0 }

local TEXT_CLASSES = {
    TextLabel = true, TextButton = true, TextBox = true,
}
local IMG_CLASSES = {
    ImageLabel = true, ImageButton = true,
}

local function classOf(inst)
    local ok, c = pcall(function() return inst.ClassName end)
    if ok and type(c) == "string" then return c end
    return nil
end

local function applyText(inst)
    local okT, t = pcall(function() return inst.Text end)
    if okT and type(t) == "string" and t ~= "" then
        stats.texts = stats.texts + 1
        local n = scrub(t)
        if n ~= t then
            pcall(function() inst.Text = n end)
            stats.changed = stats.changed + 1
        end
    end
    if conns[inst] then return end
    local ok, sig = pcall(function() return inst:GetPropertyChangedSignal("Text") end)
    if ok and sig then
        local ok2, c = pcall(function()
            return sig:Connect(function()
                local ok3, t2 = pcall(function() return inst.Text end)
                if ok3 and type(t2) == "string" and t2 ~= "" then
                    local n2 = scrub(t2)
                    if n2 ~= t2 then pcall(function() inst.Text = n2 end) end
                end
            end)
        end)
        if ok2 then conns[inst] = c end
    end
end

local function applyImage(inst)
    local okI, img = pcall(function() return inst.Image end)
    if okI and type(img) == "string" and img ~= "" then
        local swap = CFG.ImageSwap[img]
        if swap and swap ~= img then pcall(function() inst.Image = swap end) end
    end
    if conns[inst] then return end
    local ok, sig = pcall(function() return inst:GetPropertyChangedSignal("Image") end)
    if ok and sig then
        local ok2, c = pcall(function()
            return sig:Connect(function()
                local ok3, img2 = pcall(function() return inst.Image end)
                if ok3 and type(img2) == "string" then
                    local s2 = CFG.ImageSwap[img2]
                    if s2 and s2 ~= img2 then pcall(function() inst.Image = s2 end) end
                end
            end)
        end)
        if ok2 then conns[inst] = c end
    end
end

local function handle(inst)
    if type(inst) ~= "userdata" and type(inst) ~= "table" then return end
    if tagged[inst] then return end
    local c = classOf(inst)
    if not c then return end
    if TEXT_CLASSES[c] then
        tagged[inst] = true
        applyText(inst)
    elseif IMG_CLASSES[c] then
        tagged[inst] = true
        applyImage(inst)
    end
end

-- hook Instance.new để bắt NGAY, không đợi quét
pcall(function()
    local ogNew2 = Instance.new
    if type(ogNew2) ~= "function" then return end
    local w = function(cls, parent, ...)
        local obj = ogNew2(cls, parent, ...)
        if type(cls) == "string" and (TEXT_CLASSES[cls] or IMG_CLASSES[cls]) then
            pcall(handle, obj)
        end
        return obj
    end
    if newcclosure then
        local ok, nc = pcall(newcclosure, w)
        Instance.new = (ok and nc) or w
    else
        Instance.new = w
    end
end)

-- ---------- 4f. quét cây GUI ----------
local function roots()
    local list = {}
    local seen = {}
    local function add(o)
        if o and not seen[o] then seen[o] = true; list[#list + 1] = o end
    end
    pcall(function() add(svc("CoreGui")) end)
    if gethui then pcall(function() add(gethui()) end) end
    if get_hidden_gui then pcall(function() add(get_hidden_gui()) end) end
    if Players then
        pcall(function()
            for _, p in ipairs(Players:GetPlayers()) do
                local ok, pg = pcall(function() return p:FindFirstChild("PlayerGui") end)
                if ok then add(pg) end
            end
        end)
    end
    -- phòng trường hợp LocalPlayer chưa nằm trong GetPlayers() lúc mới load
    if lp then
        pcall(function() add(lp:FindFirstChild("PlayerGui")) end)
    end
    add(workspace)
    return list
end

local function sweep(root)
    if not root then return 0 end
    local ok, kids = pcall(function() return root:GetDescendants() end)
    if not ok or type(kids) ~= "table" then return 0 end
    local n = 0
    for _, d in ipairs(kids) do
        handle(d)
        n = n + 1
    end
    stats.swept = stats.swept + n
    return n
end

-- ---------- 4g. báo cáo ----------
G.BrandScan = function()
    local found = {}
    for _, r in ipairs(roots()) do
        local ok, kids = pcall(function() return r:GetDescendants() end)
        if ok and type(kids) == "table" then
            for _, d in ipairs(kids) do
                local c = classOf(d)
                if c and TEXT_CLASSES[c] then
                    local okV, v = pcall(function() return d.Text end)
                    if okV and type(v) == "string" and v ~= "" then found[#found + 1] = "[T] " .. v end
                elseif c and IMG_CLASSES[c] then
                    local okV, v = pcall(function() return d.Image end)
                    if okV and type(v) == "string" and v ~= "" then found[#found + 1] = "[I] " .. v end
                end
            end
        end
    end
    local D = G.Drawing or rawget(_G, "Drawing")
    if type(D) == "table" and type(D.getDrawings) == "function" then
        local ok, arr = pcall(D.getDrawings)
        if ok and type(arr) == "table" then
            for _, o in ipairs(arr) do
                local okT, t = pcall(function() return o.Text end)
                if okT and type(t) == "string" and t ~= "" then found[#found + 1] = "[D] " .. t end
            end
        end
    end
    rawprint("[azurj] ==== " .. #found .. " tem đang render ====")
    for i, v in ipairs(found) do rawprint(i .. ". " .. v) end
    return found
end

-- ---------- 4h. watermark ----------
if CFG.Watermark ~= false then
    task.spawn(function()
        task.wait(1)
        if G.BrandWatermark == false then return end
        pcall(function()
            local parent
            if gethui then local ok, h = pcall(gethui); if ok then parent = h end end
            if not parent then
                local ok, cg = pcall(function() return game:GetService("CoreGui") end)
                if ok then parent = cg end
            end
            if not parent and lp then
                parent = lp:FindFirstChild("PlayerGui")
            end
            if not parent then return end

            local sg = Instance.new("ScreenGui")
            sg.Name = "AzurJBrand"
            sg.ResetOnSpawn = false
            sg.IgnoreGuiInset = true
            sg.DisplayOrder = 999999
            sg.Parent = parent

            local lbl = Instance.new("TextLabel")
            lbl.Name = "Brand"
            lbl.Size = UDim2.new(0, 210, 0, 22)
            lbl.Position = UDim2.new(1, -220, 0, 8)
            lbl.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            lbl.BackgroundTransparency = 0.55
            lbl.BorderSizePixel = 0
            lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
            lbl.TextSize = 13
            lbl.Font = Enum.Font.GothamBold
            lbl.TextXAlignment = Enum.TextXAlignment.Center
            lbl.Text = NEWNAME
            lbl.Parent = sg
        end)
    end)
end

-- ---------- 4i. vòng quét ----------
task.spawn(function()
    local start = os.clock()
    while true do
        for _, r in ipairs(roots()) do
            pcall(sweep, r)
        end
        local phase = (os.clock() - start) < CFG.ScanFastWindow
        task.wait(phase and CFG.ScanFast or CFG.ScanSlow)
    end
end)

log("brand engine ON -> " .. NEWNAME)

-- =====================================================================
--  5. XOÁ CACHE NẾU ÉP
-- =====================================================================
if G.NokeyForce then
    G.NokeyForce = nil
    delFile(urlCachePath(CFG.HubEntry))
    delFile(finalCachePath())
    log("NokeyForce: đã xoá cache")
end

-- =====================================================================
--  6. LOAD HUB
-- =====================================================================
log("bắt đầu | PlaceId=" .. tostring(game.PlaceId))

local function run(src, tag)
    local chunk, perr = realLoadstring(src, tag)
    if not chunk then
        log("KHÔNG PARSE ĐƯỢC: " .. tostring(perr))
        return false
    end
    local ok, err = pcall(chunk)
    if not ok then
        log("DỪNG GIỮA CHỪNG: " .. tostring(err))
        if type(debug) == "table" and debug.traceback then log(tostring(debug.traceback())) end
        return false
    end
    return true
end

-- 6a. cache bản cuối
local cached = finalRead()
if cached then
    log("nạp từ cache (" .. math.floor(#cached / 1024) .. "KB)")
    if run(cached, "hub-cache") then
        log("xong (" .. el() .. ")")
        return
    end
    log("cache lỗi -> xoá, tải lại")
    delFile(finalCachePath())
end

-- 6b. tải hub
log("nạp hub gốc...")
local src = fetch(CFG.HubEntry, "entry")
local delay = 0.2
for attempt = 2, 4 do
    if src and #src >= 100 then break end
    task.wait(delay)
    delay = delay * 2
    log("thử lại lần " .. attempt .. "...")
    src = fetch(CFG.HubEntry, "entry")
end

if not src or #src < 100 then
    log("KHÔNG tải được script gốc — kiểm tra mạng rồi load lại")
    return
end

pcall(finalWrite, src)

if run(src, "hub") then
    log("hub đã nạp xong (" .. el() .. ")")
else
    log("hub lỗi — thử xoá cache bằng getgenv().NokeyForce = true rồi load lại")
end
