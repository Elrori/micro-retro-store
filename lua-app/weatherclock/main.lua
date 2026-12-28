-- 天气时钟 · 240×240 复刻版（太空人天气时钟）
-- 原版布局：左白右橙大数字、小秒数、城市/空气胶囊、60px 像素天气图标、
-- 顶部轮播、日期星期、底部温湿度条、右下角 10 帧旋转太空人。
local d = require("display")
local sys = require("system")
local screen = require("screen")
local kv = require("storage")
local json = require("json")
local wx = require("weather")

local caps = sys.capabilities() or {}
local has_net = (caps.wifi == true and caps.http == true and wifi ~= nil and http ~= nil)
local has_clock = (caps.wall_clock == true and type(time) == "table" and time.now ~= nil and time.date ~= nil)

local C_BG = 0x000000
local C_WHITE = 0xFFFFFF
local C_SOFT = 0xE9EDF3
local C_DIM = 0x9AA4B2
local C_FAINT = 0x707B8C
local C_ORANGE = 0xFF9B2F
local C_CARD = 0x0D121A
local C_EDGE = 0x222B38
local WIFI_WAIT_MS = 15000
local REFRESH_MS = 600000
local RETRY_MS = 60000
local GEO_TTL = 6 * 3600
local WEEK = { [0] = "日", "一", "二", "三", "四", "五", "六" }

local AW_MASK, ASEC_MASK, AA_MASK, AO, AI
local S = {
  ui_ok = false,
  page = "main",
  phase = "boot",
  loading = true,
  slides = {},
  slide_i = 1,
  banner_t0 = 0,
  slide_t0 = 0,
  slide_off = 0,
  frame = 1,
  anim_acc = 0,
  boot = true,
  time_ok = false,
  dt = nil,
  now_ts = nil,
}
local D = { days = {} }
local G = nil
local REQ = nil
local WANT = nil

-- 背景星点，只放在文字/图标之间的空隙里。
local STARS = {
  { 4, 88, 0x596579 }, { 9, 103, 0x8A98B0 }, { 3, 121, 0x5B6374 }, { 12, 139, 0x7A674E },
  { 231, 89, 0x7A869C }, { 236, 104, 0x55627A }, { 226, 120, 0x8B6F4A }, { 233, 137, 0x5C6880 },
  { 224, 147, 0x3E485C }, { 2, 163, 0x4C566A }, { 4, 188, 0x6E5740 }, { 2, 212, 0x4A5568 },
  { 4, 235, 0x5B6780 }, { 30, 237, 0x3F4A5C }, { 78, 236, 0x4D3F31 }, { 150, 237, 0x475068 },
  { 237, 166, 0x6A7385 }, { 238, 196, 0x4B5568 }, { 235, 221, 0x7B6041 }, { 220, 236, 0x4B5870 },
  { 157, 96, 0x394356 }, { 161, 140, 0x2F394B },
}

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function round(v)
  if v >= 0 then return math.floor(v + 0.5) end
  return -math.floor(-v + 0.5)
end

local function trunc(v)
  if v >= 0 then return math.floor(v) end
  return math.ceil(v)
end

local function deg(v)
  if v == nil then return "--" end
  return tostring(round(v)) .. "℃"
end

local function same_list(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do
    if a[i] ~= b[i] then return false end
  end
  return true
end

-- ---------- 文本辅助 ----------
local function fit(s, maxw, size)
  if d.text_width(s, size) <= maxw then return s end
  local ell = "…"
  local ew = d.text_width(ell, size)
  local out = ""
  for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if d.text_width(out .. ch, size) + ew > maxw then break end
    out = out .. ch
  end
  return out .. ell
end

local function text_center(cx, cy, s, color, size)
  local m = d.text_metrics(s, size)
  d.text(math.floor(cx - m.ink_x - m.ink_w / 2 + 0.5),
    math.floor(cy - m.ink_y - m.ink_h / 2 + 0.5), s, color, size)
end

local function text_left(x, cy, s, color, size)
  local m = d.text_metrics(s, size)
  d.text(math.floor(x - m.ink_x + 0.5),
    math.floor(cy - m.ink_y - m.ink_h / 2 + 0.5), s, color, size)
end

local function text_right(rx, cy, s, color, size)
  local m = d.text_metrics(s, size)
  d.text(math.floor(rx - m.ink_x - m.ink_w + 0.5),
    math.floor(cy - m.ink_y - m.ink_h / 2 + 0.5), s, color, size)
end

-- ---------- 缓存 ----------
local function split(s, sep)
  sep = sep or "|"
  local t, i = {}, 1
  while true do
    local j = s:find(sep, i, true)
    if not j then t[#t + 1] = s:sub(i); break end
    t[#t + 1] = s:sub(i, j - 1)
    i = j + #sep
  end
  return t
end

local function fnum(s)
  if s == nil or s == "" or s == "-" then return nil end
  return tonumber(s)
end

local function fstr(s)
  if s == nil or s == "" or s == "-" then return nil end
  return s
end

local function load_cache()
  local raw = kv.get("cache_v1")
  if type(raw) ~= "string" then return end
  local f = split(raw)
  if f[1] ~= "v1" or #f < 23 then return end
  local tz, lat, lon = fnum(f[5]), fnum(f[3]), fnum(f[4])
  local temp, hum, code = fnum(f[6]), fnum(f[8]), fnum(f[9])
  if not tz or not lat or not lon or not temp or not hum or not code then return end
  local d0 = {
    city = fstr(f[2]), lat = lat, lon = lon, tz = tz,
    temp = temp, feels = fnum(f[7]) or temp, hum = hum,
    code = math.floor(code + 0.5), is_day = fnum(f[10]) == 1 and 1 or 0,
    wind = fnum(f[11]) or 0, winddeg = fnum(f[12]) or 0,
    tmax = fnum(f[13]) or temp, tmin = fnum(f[14]) or temp,
    pm25 = fnum(f[15]), aqi = fstr(f[16]) or "未知",
    sunrise = fstr(f[17]) or "", sunset = fstr(f[18]) or "",
    updated = fnum(f[19]) or 0, geo_at = fnum(f[20]) or 0,
    days = {},
  }
  for i = 21, 23 do
    local p = split(f[i] or "-", ",")
    local c, hi, lo = fnum(p[2]), fnum(p[3]), fnum(p[4])
    if c and hi and lo then
      d0.days[#d0.days + 1] = { date = fstr(p[1]) or "", code = math.floor(c + 0.5), hi = hi, lo = lo }
    end
  end
  d0.aqi = wx.aqi(d0.pm25) -- 胶囊文字与颜色始终由 PM2.5 推出，避免缓存字段不一致
  D = d0
end

local function save_cache()
  if D.temp == nil or D.code == nil or D.lat == nil or D.lon == nil then return end
  local function ss(v)
    if v == nil then return "-" end
    local x = tostring(v):gsub("[|\r\n\t]", " ")
    if x == "" then return "-" end
    return x
  end
  local function nn(v, fmt)
    if v == nil then return "-" end
    return string.format(fmt, v)
  end
  local function day(dx)
    if not dx then return "-" end
    return ss(dx.date) .. "," .. tostring(math.floor(dx.code + 0.5)) .. "," ..
      string.format("%.1f", dx.hi) .. "," .. string.format("%.1f", dx.lo)
  end
  local payload = table.concat({
    "v1", ss(D.city), string.format("%.4f", D.lat), string.format("%.4f", D.lon),
    tostring(math.floor((D.tz or 0) + 0.5)),
    string.format("%.1f", D.temp), nn(D.feels, "%.1f"), string.format("%.1f", D.hum),
    tostring(math.floor(D.code + 0.5)), tostring(D.is_day or 1),
    nn(D.wind, "%.1f"), nn(D.winddeg, "%.0f"), nn(D.tmax, "%.1f"), nn(D.tmin, "%.1f"),
    nn(D.pm25, "%.1f"), ss(D.aqi or "未知"), ss(D.sunrise), ss(D.sunset),
    tostring(math.floor(D.updated or 0)), tostring(math.floor(D.geo_at or 0)),
    day(D.days[1]), day(D.days[2]), day(D.days[3]),
  }, "|")
  if #payload <= 1024 then kv.set("cache_v1", payload) end
end

-- ---------- 时间 ----------
local function wall_now()
  if not has_clock then return nil end
  local ok, ts = pcall(time.now)
  if ok and type(ts) == "number" and ts > 0 then return ts end
  return nil
end

local function read_clock()
  local ts = wall_now()
  S.now_ts = ts
  if ts and D.tz ~= nil then
    local ok, dt = pcall(time.date, ts, clamp(math.floor(D.tz + 0.5), -720, 840))
    if ok and type(dt) == "table" then return dt end
  end
  return nil
end

-- ---------- 轮播文案 ----------
local function has_data()
  return D.temp ~= nil and D.code ~= nil and D.hum ~= nil
end

local function step_message()
  if S.phase == "wifi" then return "正在连接 Wi-Fi…" end
  if S.phase == "geo" then return "正在定位…" end
  if S.phase == "weather" then return "正在获取天气…" end
  if S.phase == "air" then return "正在获取空气质量…" end
  return "正在准备…"
end

local function build_slides()
  local list = {}
  if S.loading then
    list[#list + 1] = step_message()
  elseif S.error_msg then
    list[#list + 1] = S.error_msg
    list[#list + 1] = "按 A 重试"
  end
  if not has_clock and not S.loading then list[#list + 1] = "设备不支持校时" end
  if has_data() then
    local cond = wx.condition(D.code, D.is_day)
    list[#list + 1] = "实时天气 " .. cond
    list[#list + 1] = "空气质量 " .. (D.aqi or "未知")
    local w = wx.wind(D.winddeg or 0, D.wind or 0)
    list[#list + 1] = "风向 " .. w.text
    local today = D.days and D.days[1]
    local today_cond = wx.condition(today and today.code or D.code, true)
    list[#list + 1] = "今日" .. today_cond
    if D.tmin ~= nil then list[#list + 1] = "最低温度 " .. deg(D.tmin) end
    if D.tmax ~= nil then list[#list + 1] = "最高温度 " .. deg(D.tmax) end
  elseif not S.loading and not S.error_msg then
    list[#list + 1] = "正在准备…"
  end
  if #list == 0 then list[1] = "正在准备…" end
  return list
end

local function publish(full)
  local list = build_slides()
  local changed = not same_list(list, S.slides)
  S.slides = list
  if changed then
    local nowm = time.millis()
    S.slide_i = 1
    S.banner_t0 = nowm
    S.slide_t0 = nowm
    S.slide_off = 22
  end
  if full then d.invalidate() else d.invalidate(8, 44, 154, 34) end
end

-- ---------- 网络状态机 ----------
local function snapshot_geo()
  return { city = D.city, lat = D.lat, lon = D.lon, tz = D.tz, geo_at = D.geo_at }
end

local function reason_text(err)
  if err == "no_wifi" then return "网络未连接" end
  if err == "time_sync" then return "等待网络校时" end
  if err == "busy" then return "网络忙" end
  if err == "host_unsupported" then return "此设备不支持联网" end
  if err == "too_large" then return "数据过长" end
  if err == "no_memory" then return "内存不足" end
  return "网络请求失败"
end

local function forecast_url(lat, lon)
  return string.format("https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f" ..
    "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code," ..
    "wind_speed_10m,wind_direction_10m" ..
    "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset" ..
    "&timezone=auto&forecast_days=3", lat, lon)
end

local function air_url(lat, lon)
  return string.format("https://air-quality-api.open-meteo.com/v1/air-quality?latitude=%.4f" ..
    "&longitude=%.4f&current=pm2_5&timezone=auto", lat, lon)
end

local function get_wifi()
  if not (has_net and wifi ~= nil and wifi.status ~= nil) then return nil end
  local ok, st = pcall(wifi.status)
  if ok and type(st) == "table" then return st end
  return nil
end

local finish_ok, finish_fail, fail_step, finish_air
local start_refresh, begin_geo, request

function fail_step(step, reason)
  if step == "air" then
    finish_air(nil)
    finish_ok()
    return
  end
  if reason:sub(1, 6) == "start:" then
    finish_fail(reason_text(reason:sub(7)))
    return
  end
  if step == "geo" then
    begin_geo((S.geo_i or 0) + 1)
  elseif step == "weather" then
    finish_fail("天气获取失败")
  end
end

function finish_ok()
  WANT = nil
  S.phase = "idle"
  S.loading = false
  S.error_msg = nil
  local nowm = time.millis()
  S.last_refresh = nowm
  S.next_auto = nowm + REFRESH_MS
  S.retry_at = nil
  publish(true)
end

function finish_fail(msg)
  WANT = nil
  S.phase = "idle"
  S.loading = false
  S.error_msg = msg
  local nowm = time.millis()
  S.last_refresh = nowm
  S.next_auto = nowm + REFRESH_MS
  S.retry_at = nowm + RETRY_MS
  publish(true)
end

function finish_air(pm)
  if pm then
    D.pm25 = pm
    D.aqi = wx.aqi(pm)
  else
    D.pm25 = nil
    D.aqi = "未知"
  end
  save_cache()
end

local function try_start_want()
  if not WANT or REQ then return end
  local nowm = time.millis()
  if WANT.retry_at and nowm < WANT.retry_at then return end
  local id, err = http.request({
    url = WANT.url, method = "GET", timeout_ms = WANT.timeout, max_body = WANT.max_body,
    follow = 0, headers = { ["User-Agent"] = "MicroRetro-WeatherClock/1.1", ["Accept"] = "application/json" },
  })
  if id then
    REQ = { id = id, step = WANT.step, started = nowm, timeout = WANT.timeout }
    WANT = nil
    return
  end
  err = err or "request_failed"
  if (err == "time_sync" or err == "no_wifi") and (WANT.tries or 0) < 10 then
    WANT.tries = (WANT.tries or 0) + 1
    WANT.retry_at = nowm + 1200
  else
    local step = WANT.step
    WANT = nil
    fail_step(step, "start:" .. err)
  end
end

function request(step, url, timeout, max_body)
  WANT = { step = step, url = url, timeout = timeout, max_body = max_body, tries = 0 }
  try_start_want()
end

function begin_geo(i)
  local nowm = time.millis()
  if i == 1 then
    S.geo_deadline = nowm + 20000
  elseif nowm >= (S.geo_deadline or 0) then
    finish_fail("IP 定位失败")
    return
  end
  if i > #wx.GEO then
    finish_fail("IP 定位失败")
    return
  end
  S.geo_i = i
  local g = wx.GEO[i]
  request("geo", g.url, 8000, 3072)
end

local function on_geo_body(body)
  local j = json.decode(body)
  if type(j) ~= "table" then return false end
  local g = wx.GEO[S.geo_i]
  local city, lat, lon, tz = wx.parse_geo(g.kind, j)
  if not lat or not lon then return false end
  if not G then G = snapshot_geo() end
  G.city, G.lat, G.lon = city, lat, lon
  if tz then G.tz = tz end
  G.geo_at = S.now_ts and math.floor(S.now_ts) or 0
  S.geo_i = 1
  S.phase = "weather"
  S.loading = true
  S.error_msg = nil
  publish(true)
  request("weather", forecast_url(G.lat, G.lon), 12000, 4096)
  return true
end

local function commit_weather(w)
  if not G then G = snapshot_geo() end
  D.city = G.city or D.city or "当前位置"
  if G.lat and G.lon then D.lat, D.lon = G.lat, G.lon end
  D.geo_at = G.geo_at or D.geo_at or 0
  if w.tz then D.tz = w.tz elseif G.tz then D.tz = G.tz end
  if D.tz == nil then D.tz = 0 end
  D.temp, D.feels, D.hum = w.temp, w.feels, w.hum
  D.code, D.is_day = w.code, w.is_day
  D.wind, D.winddeg = w.wind, w.winddeg
  D.days = w.days or {}
  local d1 = D.days[1]
  D.tmax = d1 and d1.hi or w.temp
  D.tmin = d1 and d1.lo or w.temp
  D.sunrise, D.sunset = w.sunrise or "", w.sunset or ""
  D.updated = S.now_ts and math.floor(S.now_ts) or 0
  D.pm25, D.aqi = nil, "未知"
  save_cache()
  S.phase = "air"
  S.loading = true
  publish(true)
  request("air", air_url(D.lat, D.lon), 9000, 2048)
end

local function on_weather_body(body)
  local j = json.decode(body)
  local w = wx.parse_weather(j)
  if not w then return false end
  commit_weather(w)
  return true
end

local function on_air_body(body)
  local j = json.decode(body)
  local pm = wx.parse_air(j)
  finish_air(pm)
  finish_ok()
end

function start_refresh(full)
  WANT = nil
  S.error_msg = nil
  S.retry_at = nil
  G = snapshot_geo()
  if full or not (G.lat and G.lon) then
    S.phase = "geo"
    S.loading = true
    publish(true)
    begin_geo(1)
  else
    S.phase = "weather"
    S.loading = true
    publish(true)
    request("weather", forecast_url(G.lat, G.lon), 12000, 4096)
  end
end

local function periodic_refresh()
  if S.phase ~= "idle" then return end
  if not (D.lat and D.lon and D.temp) then
    start_refresh(true)
    return
  end
  local now_ts = S.now_ts
  local fresh = D.geo_at and D.geo_at > 0 and now_ts and now_ts >= D.geo_at and (now_ts - D.geo_at) <= GEO_TTL
  start_refresh(not fresh)
end

local function attempt_wifi()
  if not (has_net and wifi ~= nil) then
    finish_fail("此设备不支持联网")
    return
  end
  pcall(wifi.enable)
  local st = get_wifi() or {}
  if st.connected then
    start_refresh(true)
    return
  end
  if st.connecting then
    S.wifi_no_saved = false
    return
  end
  local saved = wifi.has_saved ~= nil and wifi.has_saved()
  if saved then
    S.wifi_no_saved = false
    pcall(wifi.connect)
  else
    S.wifi_no_saved = true
    S.wifi_grace_at = time.millis() + 1500
    pcall(wifi.connect) -- 商店 Wi-Fi 等系统级凭据可能由底层处理
  end
end

local function begin_wifi()
  WANT = nil
  S.error_msg = nil
  S.retry_at = nil
  S.phase = "wifi"
  S.loading = true
  local nowm = time.millis()
  S.wifi_deadline = nowm + WIFI_WAIT_MS
  S.wifi_retry_at = nowm + 3500
  S.wifi_no_saved = false
  publish(true)
  attempt_wifi()
end

local function wifi_tick(nowm)
  if not (has_net and wifi ~= nil) then
    finish_fail("此设备不支持联网")
    return
  end
  local st = get_wifi() or {}
  if st.connected then
    start_refresh(true)
  elseif st.connecting then
    if nowm >= S.wifi_deadline then finish_fail("Wi-Fi 连接超时") end
  elseif S.wifi_no_saved then
    if nowm >= (S.wifi_grace_at or 0) then
      finish_fail("请先在桌面连接 Wi-Fi")
    elseif nowm >= S.wifi_retry_at then
      S.wifi_retry_at = nowm + 500
      pcall(wifi.connect)
    end
  elseif nowm >= S.wifi_deadline then
    finish_fail("Wi-Fi 连接超时")
  elseif nowm >= S.wifi_retry_at then
    S.wifi_retry_at = nowm + 3500
    pcall(wifi.connect)
  end
end

local function dispatch_body(step, body)
  if step == "geo" then
    if not on_geo_body(body) then fail_step("geo", "parse") end
  elseif step == "weather" then
    if not on_weather_body(body) then fail_step("weather", "parse") end
  elseif step == "air" then
    on_air_body(body)
  end
end

local function request_tick(nowm)
  if WANT and not REQ then try_start_want() end
  if not REQ then return end
  local ev = http.poll(REQ.id)
  if ev ~= nil then
    local r = REQ
    REQ = nil
    if type(ev) == "table" and ev.state == "done" then
      if ev.status == 200 and type(ev.body) == "string" then
        dispatch_body(r.step, ev.body)
      else
        fail_step(r.step, "http_" .. tostring(ev.status or "?"))
      end
    else
      local err = type(ev) == "table" and ev.error or "network"
      fail_step(r.step, "start:" .. tostring(err))
    end
  elseif nowm - REQ.started > REQ.timeout + 3000 then
    local r = REQ
    REQ = nil
    http.close(r.id)
    fail_step(r.step, "timeout")
  end
end

local function network_tick(nowm)
  if S.phase == "wifi" then
    wifi_tick(nowm)
  elseif S.phase == "geo" or S.phase == "weather" or S.phase == "air" then
    request_tick(nowm)
  elseif S.phase == "idle" then
    if nowm >= (S.next_auto or 0) then
      periodic_refresh()
    elseif S.error_msg and nowm >= (S.retry_at or 0) then
      local st = get_wifi() or {}
      if st.connected then
        S.retry_at = nowm + RETRY_MS
        periodic_refresh()
      end
    end
  end
end

local function begin_refresh_from_key()
  if not has_net then
    if not S.error_msg then
      S.error_msg = "此设备不支持联网"
      publish(true)
    end
    return
  end
  if S.phase ~= "idle" then return end
  local st = get_wifi() or {}
  if st.connected then
    start_refresh(true)
  else
    begin_wifi()
  end
end

-- ---------- 输入与每帧更新 ----------
local function tick_clock()
  local prev = S.dt
  local dt = read_clock()
  S.dt = dt
  local ok = dt ~= nil
  if ok ~= S.time_ok then
    S.time_ok = ok
    if S.phase ~= "boot" then publish(true) end
    d.invalidate()
    return
  end
  if dt and prev then
    local date_changed = dt.day ~= prev.day or dt.month ~= prev.month or dt.year ~= prev.year
    if date_changed then
      d.invalidate()
    elseif S.page == "main" and (dt.sec ~= prev.sec) then
      if dt.hour ~= prev.hour or dt.min ~= prev.min then
        d.invalidate()
      else
        d.invalidate(180, 110, 44, 34)
      end
    end
  end
end

local function tick_animation(dt, nowm)
  S.anim_acc = S.anim_acc + (dt or 33)
  local moved = false
  while S.anim_acc >= 37 do
    S.anim_acc = S.anim_acc - 37
    S.frame = (S.frame % 10) + 1
    moved = true
  end
  if moved and S.page == "main" then
    d.invalidate(160, 160, 70, 70)
  end
end

local function tick_banner(nowm)
  local n = #S.slides
  if n < 1 then return end
  if S.slide_i > n then S.slide_i = 1 end
  local elapsed = nowm - S.slide_t0
  local off = 0
  if elapsed < 240 then
    local p = elapsed / 240
    off = math.floor(22 * (1 - p) * (1 - p) + 0.5)
  end
  if off ~= S.slide_off then
    S.slide_off = off
    if S.page == "main" then d.invalidate(8, 44, 154, 34) end
  end
  if n > 1 and nowm - S.banner_t0 >= 3000 then
    S.banner_t0 = nowm
    S.slide_i = (S.slide_i % n) + 1
    S.slide_t0 = nowm
    S.slide_off = 22
    if S.page == "main" then d.invalidate(8, 44, 154, 34) end
  end
end

function on_start(args)
  pcall(screen.keep_on, true)
  pcall(sys.set_fps, 30)
  if caps.atlas then
    local ok = pcall(function()
      AW_MASK = asset("clock_w")
      ASEC_MASK = asset("clock_s")
      AA_MASK = asset("astro")
      AO = d.atlas(assert(asset("clock_o")), 36, 60)
      AI = d.atlas(assert(asset("weathers")), 60, 60)
    end)
    S.ui_ok = ok and AW_MASK ~= nil and ASEC_MASK ~= nil and AA_MASK ~= nil and AO ~= nil and AI ~= nil
  end
  if not S.ui_ok then
    S.slides = {}
    d.invalidate()
    return
  end
  load_cache()
  local nowm = time.millis()
  S.banner_t0 = nowm
  S.slide_t0 = nowm - 1000
  S.dt = read_clock()
  S.time_ok = S.dt ~= nil
  S.slides = build_slides()
  S.slide_i = 1
  S.slide_off = 0
  d.invalidate()
end

function on_exit()
  if REQ then
    pcall(http.close, REQ.id)
    REQ = nil
  end
  WANT = nil
end

function on_button(k, e)
  if e ~= "press" then return end
  if k == "b" then
    sys.exit()
  elseif not S.ui_ok then
    return
  elseif k == "start" then
    S.page = (S.page == "main") and "detail" or "main"
    d.invalidate()
  elseif k == "a" then
    begin_refresh_from_key()
  end
end

function on_tick(dt)
  if not S.ui_ok then return false end
  local nowm = time.millis()
  if S.boot then
    S.boot = false
    begin_wifi()
  end
  tick_clock()
  network_tick(nowm)
  tick_animation(dt, nowm)
  tick_banner(nowm)
  return false
end

-- ---------- 绘制：主界面 ----------
local function draw_stars()
  for i = 1, #STARS do
    local s = STARS[i]
    d.pixel(s[1], s[2], s[3])
  end
end

-- 灰度图集是 4 位覆盖度蒙版（MA04），按格子裁切后在运行时着色。
local function draw_digit(mask, digit, x, y, cw, ch, cols, color)
  d.image_tinted(mask, x, y, color, (digit % cols) * cw, math.floor(digit / cols) * ch, cw, ch)
end

local function draw_clock()
  local dt = S.dt
  if dt then
    local h, m, sec = dt.hour, dt.min, dt.sec
    draw_digit(AW_MASK, math.floor(h / 10), 20, 82, 36, 60, 5, 0xFFFFFF)
    draw_digit(AW_MASK, h % 10, 60, 82, 36, 60, 5, 0xFFFFFF)
    AO:draw(math.floor(m / 10) + 1, 101, 82)
    AO:draw(m % 10 + 1, 141, 82)
    draw_digit(ASEC_MASK, math.floor(sec / 10), 182, 112, 18, 30, 5, 0xFFFFFF)
    draw_digit(ASEC_MASK, sec % 10, 202, 112, 18, 30, 5, 0xFFFFFF)
  else
    draw_digit(AW_MASK, 8, 20, 82, 36, 60, 5, 0x343B48)
    draw_digit(AW_MASK, 8, 60, 82, 36, 60, 5, 0x343B48)
    AO:draw(9, 101, 82, false, false, 55)
    AO:draw(9, 141, 82, false, false, 55)
    draw_digit(ASEC_MASK, 8, 182, 112, 18, 30, 5, 0x2E3542)
    draw_digit(ASEC_MASK, 8, 202, 112, 18, 30, 5, 0x2E3542)
  end
end

local function draw_city()
  local city
  if D.city then
    city = wx.city_display(D.city)
  elseif S.loading then
    city = "定位中…"
  else
    city = "未定位"
  end
  local size = "normal"
  if d.text_width(city, size) > 82 then size = "small" end
  city = fit(city, 82, size)
  local m = d.text_metrics(city, size)
  local x = math.floor(57 - m.ink_x - m.ink_w / 2 + 0.5)
  if x < 10 then x = 10 end
  d.text(x, math.floor(31 - m.ink_y - m.ink_h / 2 + 0.5), city, C_WHITE, size)
end

local function draw_aqi()
  local label, color = wx.aqi(D.pm25)
  d.round_rect(104, 18, 50, 24, 4, color)
  local ink = (label == "优" or label == "良" or label == "轻度") and 0x101418 or 0xFFFFFF
  text_center(129, 30, label, ink, "normal")
end

local function draw_banner()
  local text = S.slides[S.slide_i]
  if not text then return end
  local size = "normal"
  if d.text_width(text, size) > 144 then size = "small" end
  text = fit(text, 144, size)
  d.clip(10, 45, 150, 30)
  text_center(85 + S.slide_off, 60, text, C_WHITE, size)
  d.clip_reset()
end

local function draw_temp_bar(t, bar_y)
  local label = "温度"
  local size = "normal"
  local value = t and deg(t) or "--℃"
  local ratio, color = 0, 0x4A5260
  if t then
    local n = clamp(trunc(t) + 10, 0, 50)
    ratio = n / 50
    if n < 10 then color = 0x1E9BFF
    elseif n < 28 then color = 0x1FD8FF
    elseif n < 34 then color = 0x38D96B
    elseif n < 41 then color = 0xFFD23F
    else color = 0xFF4D3A end
  end
  if d.text_width(value, size) > 45 then size = "small" end
  value = fit(value, 45, size)
  text_center(30, bar_y + 3, label, C_WHITE, "normal")
  d.round_box(56, bar_y, 52, 6, 3, 0x000000, t and 0xD8DEE8 or 0x4A5260, 1)
  local fw = math.floor(ratio * 50 + 0.5)
  if fw > 0 then
    if fw < 4 then d.rect(57, bar_y + 1, fw, 4, color)
    else d.round_rect(57, bar_y + 1, fw, 4, 2, color) end
  end
  text_right(156, bar_y + 3, value, C_WHITE, size)
end

local function draw_bars()
  draw_temp_bar(D.temp, 192)
  -- 湿度条
  local hum = D.hum
  local value = hum and (tostring(round(hum)) .. "%") or "--%"
  local ratio, color = 0, 0x4A5260
  if hum then
    ratio = clamp(hum, 0, 100) / 100
    if hum > 90 then color = 0x1E9BFF
    elseif hum > 70 then color = 0x1FD8FF
    elseif hum > 40 then color = 0x38D96B
    elseif hum > 20 then color = 0xFFD23F
    else color = 0xFF4D3A end
  end
  local size = "normal"
  if d.text_width(value, size) > 45 then size = "small" end
  value = fit(value, 45, size)
  text_center(30, 225, "湿度", C_WHITE, "normal")
  d.round_box(56, 222, 52, 6, 3, 0x000000, hum and 0xD8DEE8 or 0x4A5260, 1)
  local fw = math.floor(ratio * 50 + 0.5)
  if fw > 0 then
    if fw < 4 then d.rect(57, 223, fw, 4, color)
    else d.round_rect(57, 223, fw, 4, 2, color) end
  end
  text_right(156, 225, value, C_WHITE, size)
end

local function render_main()
  d.clear(C_BG)
  draw_stars()
  draw_clock()
  draw_city()
  draw_aqi()
  if D.code then AI:draw(wx.icon_frame(D.code, D.is_day), 170, 15) end
  draw_banner()
  if S.dt then
    text_center(54, 166, S.dt.month .. "月" .. S.dt.day .. "日", C_WHITE, "normal")
    text_center(131, 166, "周" .. WEEK[S.dt.wday], C_WHITE, "normal")
  else
    text_center(80, 166, "等待校时", C_DIM, "normal")
  end
  draw_bars()
  local af = S.frame - 1
  d.image_tinted(AA_MASK, 160, 160, 0xFFFFFF, (af % 4) * 70, math.floor(af / 4) * 70, 70, 70)
end

-- ---------- 绘制：详情页 ----------
local function day_label(i)
  if i == 1 then return "今天" end
  if i == 2 then return "明天" end
  if S.dt then return "周" .. WEEK[(S.dt.wday + 2) % 7] end
  return "后天"
end

local function render_detail()
  d.clear(C_BG)
  draw_stars()
  local city = D.city and wx.city_display(D.city) or (S.loading and "定位中…" or "当前位置")
  local csize = "normal"
  if d.text_width(city, csize) > 118 then csize = "small" end
  city = fit(city, 130, csize)
  d.text(14, csize == "normal" and 12 or 15, city, C_WHITE, csize)
  text_right(226, 22, "IP 自动定位", C_ORANGE, "small")

  -- 当前天气块
  if D.code then AI:draw(wx.icon_frame(D.code, D.is_day), 8, 38) end
  if D.temp ~= nil then
    d.text(72, 32, deg(D.temp), C_WHITE, "large")
  else
    d.text(72, 32, "--℃", C_FAINT, "large")
  end
  local cond, cond_summary
  if D.code then
    cond = wx.condition(D.code, D.is_day)
    cond_summary = cond
  elseif S.loading then
    cond_summary = "正在获取…"
  elseif S.error_msg then
    cond_summary = S.error_msg
  else
    cond_summary = "暂无天气数据"
  end
  local csize = "normal"
  if d.text_width(cond_summary, csize) > 86 then csize = "small" end
  cond_summary = fit(cond_summary, 86, csize)
  text_left(72, csize == "normal" and 82 or 80, cond_summary, (D.code or S.loading) and C_WHITE or C_DIM, csize)

  if D.temp ~= nil then
    text_left(160, 46, "体感 " .. deg(D.feels), C_DIM, "small")
    text_left(160, 64, "湿度 " .. tostring(round(D.hum or 0)) .. "%", C_DIM, "small")
    local w = wx.wind(D.winddeg or 0, D.wind or 0)
    text_left(160, 82, fit(w.text, 74, "small"), C_DIM, "small")
  else
    text_left(160, 46, "体感 --", C_FAINT, "small")
    text_left(160, 64, "湿度 --%", C_FAINT, "small")
    text_left(160, 82, "风力 --", C_FAINT, "small")
  end

  -- 三日预报卡片
  local xs = { 10, 88, 166 }
  for i = 1, 3 do
    local x = xs[i]
    local day = D.days and D.days[i]
    d.round_box(x, 104, 74, 110, 10, C_CARD, C_EDGE, 1)
    text_center(x + 37, 117, day_label(i), i == 1 and C_ORANGE or C_DIM, "small")
    if day and day.code then
      AI:draw(wx.day_frame(day.code), x + 7, 127)
    else
      AI:draw(wx.icon_frame(999, 1), x + 7, 127, false, false, 55)
    end
    if day then
      text_center(x + 22, 197, tostring(round(day.hi)) .. "°", C_WHITE, "small")
      text_center(x + 52, 197, tostring(round(day.lo)) .. "°", C_DIM, "small")
    else
      text_center(x + 37, 197, "-- / --", C_FAINT, "small")
    end
  end

  text_center(120, 228, "A 刷新   START 返回", C_FAINT, "small")
end

function on_render()
  if not S.ui_ok then
    d.clear(0x05070B)
    text_center(120, 108, "天气时钟", C_WHITE, "normal")
    text_center(120, 136, "需要支持图集的新版固件", C_DIM, "small")
    return
  end
  if S.page == "detail" then render_detail() else render_main() end
end
