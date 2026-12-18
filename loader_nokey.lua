--[[
  loader_nokey.lua  —  bản KHÔNG KEY + FAST LOAD (v2)
  Khách load là chạy: không nhập key, không HWID, không gọi server check nào.
  Thứ tự bắt buộc: bật rebrand (đè tem + chặn telemetry) TRƯỚC, rồi mới load hub gốc.

  v2 sửa gì:
    - Chain gốc là 6 request NỐI TIẾP (main.lua > Games/BloxFruits > pages.dev > luaw GET
      > luaw POST blob > bootstrapper 435KB). Mỗi cái 2-5s -> cộng lại 30-40s.
    - v2 làm 3 việc: (1) cache HTTP theo URL ra file, (2) prefetch song song các URL biết trước,
      (3) cache luôn bản script cuối 435KB -> lần load thứ 2 gần như tức thì.
    - In mốc thời gian từng bước để biết chậm ở đâu.

  Dùng:
    loadstring(readfile("loader_nokey.lua"))()
  hoặc host lên rồi:
    loadstring(game:HttpGet("https://host-cua-may/loader_nokey.lua"))()

  Ép tải mới (bỏ mọi cache):
    getgenv().NokeyForce = true
    loadstring(readfile("loader_nokey.lua"))()
]]

local CFG = {
    -- entry gốc của hub (giữ nguyên của tác giả)
    HubEntry = "https://raw.githubusercontent.com/realkidhub/realkid/refs/heads/main/main.lua",

    -- rebrand: thử lần lượt, cái nào sống thì dùng
    RebrandUrls = {
        "https://raw.githubusercontent.com/AzurCongDai/CrackRealKid/main/rebrand.lua",
        "https://cdn.jsdelivr.net/gh/AzurCongDai/CrackRealKid@main/rebrand.lua",
    },
    UseRebrand = true,
    RebrandFile = "rebrand.lua",          -- dự phòng file local

    -- ====== tốc độ ======
    Prefetch          = true,             -- tải song song các URL biết trước
    UrlCache          = true,             -- cache từng response theo URL
    UrlCacheMaxAge    = 60 * 60 * 3,      -- 3h
    FinalCache        = true,             -- cache bản script cuối (nhanh nhất)
    FinalCacheMaxAge  = 60 * 60 * 2,      -- 2h thì tải lại
    CachePrefix       = "rk2_",
    PrefetchTimeout   = 20,

    Console = true,
    Verbose = true,
}

local G = (getgenv and getgenv()) or _G
if G.__NOKEY_RUNNING then return end
G.__NOKEY_RUNNING = true

local T0 = os.clock()
local function el()
    return string.format("%.1f", os.clock() - T0)
end

local function log(...)
    if not CFG.Console then return end
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do parts[i] = tostring((select(i, ...))) end
    print("[nokey " .. el() .. "s] " .. table.concat(parts, " "))
end

-- ================= file =================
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
    local ok = pcall(writefile, p, d)
    return ok and true or false
end

local function delFile(p)
    if type(delfile) == "function" then pcall(delfile, p) end
end

local function hash(s)
    local h = 5381
    for i = 1, #s do
        h = (h * 33 + s:byte(i)) % 4294967296
    end
    return string.format("%08x", h)
end

-- ================= http =================
local function rawHttp(url, method, headers)
    if type(url) ~= "string" or url == "" then return nil end
    method = method or "GET"
    headers = headers or {}

    local ok, res = pcall(function()
        local fn = nil
        if type(request) == "function" then
            fn = request
        elseif type(http_request) == "function" then
            fn = http_request
        elseif syn and type(syn.request) == "function" then
            fn = syn.request
        end
        if fn then
            return fn({ Url = url, Method = method, Headers = headers })
        end
        return nil
    end)

    if ok and type(res) == "table" and type(res.Body) == "string" and res.Body ~= "" then
        if res.StatusCode == nil or res.StatusCode == 200 then
            return res.Body
        end
    end

    -- fallback: chỉ GET
    if method == "GET" then
        if type(game.HttpGetAsync) == "function" then
            local o, b = pcall(game.HttpGetAsync, game, url)
            if o and type(b) == "string" and b ~= "" then return b end
        end
        if type(game.HttpGet) == "function" then
            local o, b = pcall(game.HttpGet, game, url)
            if o and type(b) == "string" and b ~= "" then return b end
        end
    end
    return nil
end

-- ===== cache response theo URL =====
local function urlCachePath(url)
    return CFG.CachePrefix .. hash(url) .. ".tmp"
end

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
        if CFG.Verbose then log("cache  " .. (tag or "?") .. "  (" .. #c .. "B)") end
        return c
    end
    local st = os.clock()
    local body = rawHttp(url, "GET")
    local dt = os.clock() - st
    if body then
        cacheWrite(url, body)
        if CFG.Verbose then
            log(string.format("%s  %.2fs  %dB", tag or "tải", dt, #body))
        end
    else
        log((tag or url) .. "  tải THẤT BẠI sau " .. string.format("%.1fs", dt))
    end
    return body
end

-- ===== hook game.HttpGet để chain đọc từ cache thay vì gọi mạng =====
local hookInstalled = false
local function installHttpGetCache()
    if hookInstalled or not CFG.UrlCache then return end
    hookInstalled = true
    local realGet = game.HttpGet
    if type(realGet) ~= "function" then return end
    game.HttpGet = function(self, url, ...)
        local c = cacheRead(url)
        if c then return c end
        local body = realGet(self, url, ...)
        if type(body) == "string" then cacheWrite(url, body) end
        return body
    end
end

-- ===== bắt bản script cuối (435KB) để lần sau load tức thì =====
local realLoadstring = loadstring
local biggest = nil
if type(realLoadstring) == "function" then
    loadstring = function(src, ...)
        if type(src) == "string" and #src > 20000 then
            if not biggest or #src > #biggest then biggest = src end
        end
        return realLoadstring(src, ...)
    end
end

local function finalCachePath()
    return CFG.CachePrefix .. "final.tmp"
end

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

-- ================= 0. ép tải mới =================
if G.NokeyForce then
    G.NokeyForce = nil
    for _, u in ipairs(CFG.RebrandUrls) do delFile(urlCachePath(u)) end
    delFile(urlCachePath(CFG.HubEntry))
    delFile(finalCachePath())
    log("NokeyForce: đã xoá cache, tải lại từ đầu")
end

-- ================= 1. rebrand TRƯỚC =================
if CFG.UseRebrand then
    installHttpGetCache()
    local rb = nil
    for _, u in ipairs(CFG.RebrandUrls) do
        rb = fetch(u, "rebrand")
        if rb then break end
    end
    if not rb then rb = readFile(CFG.RebrandFile) end
    if rb then
        local fn = loadstring(rb)
        if fn then
            local ok, err = pcall(fn)
            if not ok then log("rebrand lỗi: " .. tostring(err)) end
        else
            log("rebrand.lua không parse được")
        end
    else
        log("không thấy rebrand.lua — chạy thẳng, tem vẫn còn")
    end
else
    installHttpGetCache()
end

-- ================= 2. đường nhanh: cache bản cuối =================
local cached = finalRead()
if cached then
    log("nạp từ cache (" .. math.floor(#cached / 1024) .. "KB) — khỏi ra mạng")
    local fn = loadstring(cached)
    if fn then
        local ok, err = pcall(fn)
        G.__NOKEY_RUNNING = false
        if not ok then
            log("cache lỗi (" .. tostring(err) .. ") — xoá và tải lại")
            delFile(finalCachePath())
            G.NokeyForce = nil
            -- tải lại bằng chain gốc
            local src = fetch(CFG.HubEntry, "hub")
            if src then
                local f2 = realLoadstring(src)
                if f2 then pcall(f2) end
            end
        else
            log("xong (" .. el() .. "s)")
        end
        return
    end
end

-- ================= 3. prefetch song song =================
local KNOWN = {
    CFG.HubEntry,
    -- các hop con của chain gốc (biết trước, tải song song cho đỡ cộng dồn)
    "https://raw.githubusercontent.com/realkidhub/Games/refs/heads/main/BloxFruits.lua",
    "https://cdnrealkidhub.pages.dev/BloxFruits.lua",
    "https://api.luaw.dev/files/v2/loaders/b3f2847dc99f6463156e3647ffb6e1c7.lua",
}

if CFG.Prefetch then
    local todo = {}
    for _, u in ipairs(KNOWN) do
        if not cacheRead(u) then todo[#todo + 1] = u end
    end

    if #todo > 1 then
        log("tải song song " .. #todo .. " URL...")
        local done, total = 0, #todo
        local st = os.clock()
        for _, u in ipairs(todo) do
            task.spawn(function()
                local b = rawHttp(u, "GET")
                if b then cacheWrite(u, b) end
                done = done + 1
            end)
        end
        while done < total and (os.clock() - st) < CFG.PrefetchTimeout do
            task.wait(0.05)
        end
        log(string.format("prefetch xong %d/%d sau %.1fs", done, total, os.clock() - st))
    end
end

-- ================= 4. load hub =================
log("nạp hub...")
local src = fetch(CFG.HubEntry, "entry")

if not src or #src < 100 then
    G.__NOKEY_RUNNING = false
    return log("không tải được script, kiểm tra mạng rồi load lại")
end

local chunk, perr = realLoadstring(src)
if not chunk then
    G.__NOKEY_RUNNING = false
    return log("script lỗi khi nạp: " .. tostring(perr))
end

local ok, err = pcall(chunk)
G.__NOKEY_RUNNING = false

if ok then
    -- lưu bản cuối để lần sau load tức thì
    if biggest then
        finalWrite(biggest)
        log("đã lưu cache (" .. math.floor(#biggest / 1024) .. "KB) — lần sau load nhanh")
    end
    log("xong (" .. el() .. "s)")
else
    log("script dừng giữa chừng: " .. tostring(err))
end
