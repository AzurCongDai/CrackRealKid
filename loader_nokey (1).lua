--[[
  loader_nokey.lua  —  bản KHÔNG KEY
  Khách load là chạy: không nhập key, không HWID, không gọi server check nào.
  Thứ tự bắt buộc: bật rebrand (đè tem + chặn telemetry) TRƯỚC, rồi mới load hub gốc.

  Dùng:
    loadstring(readfile("loader_nokey.lua"))()
  hoặc host lên rồi:
    loadstring(game:HttpGet("https://host-cua-may/loader_nokey.lua"))()
]]

local CFG = {
    HubUrl      = "https://raw.githubusercontent.com/realkidhub/realkid/refs/heads/main/main.lua",
    RebrandUrl  = "https://raw.githubusercontent.com/AzurCongDai/CrackRealKid/main/rebrand.lua",
    RebrandFile = "rebrand.lua",
    UseRebrand  = true,
    KillTelemetry = true,                 -- rebrand.lua tự lo, cờ này chỉ để nhắc
    CacheHub    = true,
    CacheFile   = "rk-hub-cache.lua",
    CacheMaxAge = 60 * 60 * 12,           -- 12h thì tải lại bản mới
    Console     = true,
}

local G = (getgenv and getgenv()) or _G
if G.__NOKEY_RUNNING then return end
G.__NOKEY_RUNNING = true

local function log(...)
    if CFG.Console then print("[nokey]", ...) end
end

-- ============ http ============
local function httpGet(url)
    if type(url) ~= "string" or url == "" then return nil end

    if syn and type(syn.request) == "function" then
        local ok, r = pcall(syn.request, { Url = url, Method = "GET" })
        if ok and type(r) == "table" and (r.StatusCode == nil or r.StatusCode == 200) then
            return r.Body
        end
    end

    local req = G.request or G.http_request
    if type(req) ~= "function" then
        req = (type(http_request) == "function" and http_request) or nil
    end
    if type(req) == "function" then
        local ok, r = pcall(req, { Url = url, Method = "GET" })
        if ok and type(r) == "table" and (r.StatusCode == nil or r.StatusCode == 200) then
            return r.Body
        end
    end

    if type(game.HttpGetAsync) == "function" then
        local ok, body = pcall(game.HttpGetAsync, game, url)
        if ok and type(body) == "string" then return body end
    end
    if type(game.HttpGet) == "function" then
        local ok, body = pcall(game.HttpGet, game, url)
        if ok and type(body) == "string" then return body end
    end

    return nil
end

local function readLocal(path)
    if type(readfile) ~= "function" then return nil end
    if type(isfile) == "function" then
        local ok, yes = pcall(isfile, path)
        if not ok or not yes then return nil end
    end
    local ok, raw = pcall(readfile, path)
    if ok and type(raw) == "string" and #raw > 0 then return raw end
    return nil
end

local function writeLocal(path, data)
    if type(writefile) ~= "function" then return false end
    local ok = pcall(writefile, path, data)
    return ok
end

-- ============ cache hub ============
local function readCache()
    if not CFG.CacheHub then return nil end
    local raw = readLocal(CFG.CacheFile)
    if not raw then return nil end
    local ts, src = raw:match("^(%d+)\n(.*)$")
    if not ts or not src or #src < 1000 then return nil end
    local age = os.time() - tonumber(ts)
    if age < 0 or age > CFG.CacheMaxAge then return nil end
    return src
end

local function saveCache(src)
    if not CFG.CacheHub then return end
    writeLocal(CFG.CacheFile, tostring(os.time()) .. "\n" .. src)
end

-- ============ 1. rebrand trước ============
if CFG.UseRebrand then
    local rb = nil
    if CFG.RebrandUrl ~= "" then rb = httpGet(CFG.RebrandUrl) end
    if not rb then rb = readLocal(CFG.RebrandFile) end
    if rb then
        local fn = loadstring(rb)
        if fn then
            local ok, err = pcall(fn)
            if not ok then log("rebrand lỗi:", err) end
        else
            log("rebrand.lua không parse được")
        end
    else
        log("không thấy rebrand.lua — chạy thẳng, tem vẫn còn")
    end
end

-- ============ 2. load hub ============
local src = readCache()
if not src then
    src = httpGet(CFG.HubUrl)
    if src and #src > 1000 then saveCache(src) end
end

if not src or #src < 100 then
    G.__NOKEY_RUNNING = false
    return log("không tải được script, kiểm tra mạng rồi load lại")
end

local chunk, perr = loadstring(src)
if not chunk then
    G.__NOKEY_RUNNING = false
    return log("script lỗi khi nạp:", perr)
end

local ok, err = pcall(chunk)
G.__NOKEY_RUNNING = false
if not ok then
    log("script dừng giữa chừng:", err)
end
