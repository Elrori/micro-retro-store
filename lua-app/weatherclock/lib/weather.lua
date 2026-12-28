-- 天气数据映射：WMO 天气码 → 中文描述/原版图标；PM2.5 → 空气质量；风力风向。
local M = {}

-- 只保留 WMO 映射实际用到的 16 个图标，4×4 图集（60px 一格）
local ICONS = { "0", "1", "2", "3", "4", "6", "7", "9", "11", "13", "14", "15",
  "16", "18", "53", "99" }
local FRAME = {}
for i, key in ipairs(ICONS) do FRAME[key] = i end
M.ICON_COUNT = #ICONS

local WMO = {
  [0] = { "晴", "0", "53" },
  [1] = { "晴间多云", "1", "53" },
  [2] = { "多云", "2", "53" },
  [3] = { "阴", "7", "7" },
  [45] = { "雾", "18", "18" },
  [48] = { "雾凇", "18", "18" },
  [51] = { "毛毛雨", "9", "9" },
  [53] = { "毛毛雨", "9", "9" },
  [55] = { "毛毛雨", "11", "11" },
  [56] = { "冻毛毛雨", "6", "6" },
  [57] = { "冻毛毛雨", "6", "6" },
  [61] = { "小雨", "9", "9" },
  [63] = { "中雨", "11", "11" },
  [65] = { "大雨", "16", "16" },
  [66] = { "冻雨", "6", "6" },
  [67] = { "冻雨", "6", "6" },
  [71] = { "小雪", "14", "14" },
  [73] = { "中雪", "13", "13" },
  [75] = { "大雪", "15", "15" },
  [77] = { "米雪", "15", "15" },
  [80] = { "阵雨", "7", "7" },
  [81] = { "阵雨", "9", "9" },
  [82] = { "强阵雨", "16", "16" },
  [85] = { "阵雪", "13", "13" },
  [86] = { "强阵雪", "15", "15" },
  [95] = { "雷阵雨", "3", "3" },
  [96] = { "雷阵雨伴冰雹", "4", "4" },
  [99] = { "强雷暴伴冰雹", "4", "4" },
}

-- 常见中文城市名（IP 库通常返回英文拼写）。
local CITY = {
  ["beijing"] = "北京", ["shanghai"] = "上海", ["tianjin"] = "天津", ["chongqing"] = "重庆",
  ["guangzhou"] = "广州", ["shenzhen"] = "深圳", ["chengdu"] = "成都", ["hangzhou"] = "杭州",
  ["wuhan"] = "武汉", ["xi'an"] = "西安", ["xian"] = "西安", ["nanjing"] = "南京",
  ["suzhou"] = "苏州", ["changsha"] = "长沙", ["zhengzhou"] = "郑州", ["dongguan"] = "东莞",
  ["qingdao"] = "青岛", ["shenyang"] = "沈阳", ["ningbo"] = "宁波", ["kunming"] = "昆明",
  ["hefei"] = "合肥", ["fuzhou"] = "福州", ["xiamen"] = "厦门", ["harbin"] = "哈尔滨",
  ["jinan"] = "济南", ["dalian"] = "大连", ["wuxi"] = "无锡", ["foshan"] = "佛山",
  ["changchun"] = "长春", ["nanchang"] = "南昌", ["guiyang"] = "贵阳", ["taiyuan"] = "太原",
  ["shijiazhuang"] = "石家庄", ["nanning"] = "南宁", ["urumqi"] = "乌鲁木齐", ["lanzhou"] = "兰州",
  ["hohhot"] = "呼和浩特", ["haikou"] = "海口", ["sanya"] = "三亚", ["hong kong"] = "香港",
  ["macau"] = "澳门", ["macao"] = "澳门", ["taipei"] = "台北", ["new taipei"] = "新北",
  ["taichung"] = "台中", ["kaohsiung"] = "高雄", ["zhuhai"] = "珠海", ["zhongshan"] = "中山",
  ["huizhou"] = "惠州", ["jiaxing"] = "嘉兴", ["wenzhou"] = "温州", ["quanzhou"] = "泉州",
  ["yantai"] = "烟台", ["luoyang"] = "洛阳", ["xuzhou"] = "徐州", ["changzhou"] = "常州",
  ["nantong"] = "南通", ["shaoxing"] = "绍兴", ["jinhua"] = "金华", ["weifang"] = "潍坊",
  ["baoding"] = "保定", ["tangshan"] = "唐山", ["daqing"] = "大庆", ["jilin"] = "吉林",
  ["anshan"] = "鞍山", ["fushun"] = "抚顺", ["qiqihar"] = "齐齐哈尔", ["baotou"] = "包头",
  ["ordos"] = "鄂尔多斯", ["yinchuan"] = "银川", ["xining"] = "西宁", ["lhasa"] = "拉萨",
  ["guilin"] = "桂林", ["liuzhou"] = "柳州", ["zhanjiang"] = "湛江", ["shantou"] = "汕头",
  ["chaozhou"] = "潮州", ["jieyang"] = "揭阳", ["shanwei"] = "汕尾", ["meizhou"] = "梅州",
  ["shaoguan"] = "韶关", ["qingyuan"] = "清远", ["yangjiang"] = "阳江", ["maoming"] = "茂名",
  ["zhaoqing"] = "肇庆", ["heyuan"] = "河源", ["yunfu"] = "云浮", ["jiangmen"] = "江门",
  ["zhoushan"] = "舟山", ["huzhou"] = "湖州", ["quzhou"] = "衢州", ["lishui"] = "丽水",
  ["suqian"] = "宿迁", ["yangzhou"] = "扬州", ["zhenjiang"] = "镇江", ["yancheng"] = "盐城",
  ["huaian"] = "淮安", ["lianyungang"] = "连云港", ["zibo"] = "淄博", ["zaozhuang"] = "枣庄",
  ["dongying"] = "东营", ["jining"] = "济宁", ["taian"] = "泰安", ["weihai"] = "威海",
  ["rizhao"] = "日照", ["linyi"] = "临沂", ["dezhou"] = "德州", ["liaocheng"] = "聊城",
  ["binzhou"] = "滨州", ["heze"] = "菏泽", ["kaifeng"] = "开封", ["anyang"] = "安阳",
  ["xinxiang"] = "新乡", ["jiaozuo"] = "焦作", ["xuchang"] = "许昌", ["luohe"] = "漯河",
  ["nanyang"] = "南阳", ["shangqiu"] = "商丘", ["xinyang"] = "信阳", ["zhoukou"] = "周口",
  ["zhumadian"] = "驻马店", ["yichang"] = "宜昌", ["xiangyang"] = "襄阳", ["jingzhou"] = "荆州",
  ["huangshi"] = "黄石", ["shiyan"] = "十堰", ["xiaogan"] = "孝感", ["jingmen"] = "荆门",
  ["huanggang"] = "黄冈", ["xianning"] = "咸宁", ["suizhou"] = "随州", ["enshi"] = "恩施",
  ["zhuzhou"] = "株洲", ["xiangtan"] = "湘潭", ["hengyang"] = "衡阳", ["shaoyang"] = "邵阳",
  ["yueyang"] = "岳阳", ["changde"] = "常德", ["zhangjiajie"] = "张家界", ["yiyang"] = "益阳",
  ["chenzhou"] = "郴州", ["yongzhou"] = "永州", ["huaihua"] = "怀化", ["loudi"] = "娄底",
  ["putian"] = "莆田", ["sanming"] = "三明", ["zhangzhou"] = "漳州", ["nanping"] = "南平",
  ["longyan"] = "龙岩", ["ningde"] = "宁德", ["zigong"] = "自贡", ["panzhihua"] = "攀枝花",
  ["luzhou"] = "泸州", ["deyang"] = "德阳", ["mianyang"] = "绵阳", ["guangyuan"] = "广元",
  ["suining"] = "遂宁", ["neijiang"] = "内江", ["leshan"] = "乐山", ["nanchong"] = "南充",
  ["meishan"] = "眉山", ["yibin"] = "宜宾", ["guangan"] = "广安", ["dazhou"] = "达州",
  ["yaan"] = "雅安", ["bazhong"] = "巴中", ["ziyang"] = "资阳", ["liangshan"] = "凉山",
}

local function num(v)
  if type(v) == "number" then return v end
end

local function text(v)
  if type(v) == "string" and v ~= "" then return v end
end

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function coord(v, limit)
  if type(v) == "string" then v = tonumber(v) end
  if type(v) ~= "number" or v ~= v or v < -limit or v > limit then return nil end
  return v
end

local function parse_offset(v)
  if type(v) ~= "string" then return nil end
  local sign, h, m = v:match("^([+-])(%d%d):?(%d%d)$")
  if not sign then return nil end
  local mins = tonumber(h) * 60 + tonumber(m)
  if sign == "-" then mins = -mins end
  if mins < -720 or mins > 840 then return nil end
  return mins
end

function M.city_display(name)
  if type(name) ~= "string" then return "当前位置" end
  name = name:gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return "当前位置" end
  return CITY[name:lower()] or name
end

function M.parse_ipwho(j)
  if type(j) ~= "table" or j.success == false then return nil end
  local lat, lon = coord(j.latitude, 90), coord(j.longitude, 180)
  if not lat or not lon then return nil end
  local tz
  if type(j.timezone) == "table" then
    local off = num(j.timezone.offset)
    if off then tz = clamp(math.floor(off / 60 + 0.5), -720, 840) end
  end
  return text(j.city) or text(j.region) or text(j.country) or "当前位置", lat, lon, tz
end

function M.parse_ipinfo(j)
  if type(j) ~= "table" or j.bogon == true then return nil end
  local loc = text(j.loc)
  if not loc then return nil end
  local a, b = loc:match("^%s*([%-%d%.]+)%s*,%s*([%-%d%.]+)")
  local lat, lon = coord(a, 90), coord(b, 180)
  if not lat or not lon then return nil end
  return text(j.city) or text(j.region) or text(j.country) or "当前位置", lat, lon, nil
end

function M.parse_geojs(j)
  if type(j) ~= "table" then return nil end
  local lat, lon = coord(j.latitude, 90), coord(j.longitude, 180)
  if not lat or not lon then return nil end
  return text(j.city) or text(j.region) or text(j.country) or "当前位置", lat, lon, nil
end

function M.parse_ipapi(j)
  if type(j) ~= "table" or j.error then return nil end
  local lat, lon = coord(j.latitude, 90), coord(j.longitude, 180)
  if not lat or not lon then return nil end
  return text(j.city) or text(j.region) or text(j.country_name) or "当前位置", lat, lon, parse_offset(j.utc_offset)
end

function M.parse_ipapicom(j)
  if type(j) ~= "table" or j.status ~= "success" then return nil end
  local lat, lon = coord(j.lat, 90), coord(j.lon, 180)
  if not lat or not lon then return nil end
  return text(j.city) or text(j.regionName) or text(j.country) or "当前位置", lat, lon, nil
end

M.GEO = {
  { kind = "ipwho", url = "https://ipwho.is/?fields=success,city,region,country,latitude,longitude,timezone" },
  { kind = "ipinfo", url = "https://ipinfo.io/json" },
  { kind = "geojs", url = "https://get.geojs.io/v1/ip/geo.json" },
  { kind = "ipapi", url = "https://ipapi.co/json/" },
  { kind = "ipapicom", url = "http://ip-api.com/json/?fields=status,message,city,regionName,country,lat,lon,timezone&lang=zh-CN" },
}

function M.parse_geo(kind, j)
  if kind == "ipwho" then return M.parse_ipwho(j)
  elseif kind == "ipinfo" then return M.parse_ipinfo(j)
  elseif kind == "geojs" then return M.parse_geojs(j)
  elseif kind == "ipapi" then return M.parse_ipapi(j)
  elseif kind == "ipapicom" then return M.parse_ipapicom(j)
  end
end

function M.condition(code, is_day)
  local entry = WMO[math.floor((num(code) or -1) + 0.5)]
  if not entry then return "未知", FRAME["99"] end
  local day = is_day == true or is_day == 1
  return entry[1], FRAME[day and entry[2] or entry[3]]
end

function M.icon_frame(code, is_day)
  local _, frame = M.condition(code, is_day)
  return frame
end

-- WMO 天气码 → 文本；给每日预报用（白天图标）。
function M.day_frame(code)
  local _, frame = M.condition(code, true)
  return frame
end

function M.parse_weather(j)
  if type(j) ~= "table" or type(j.current) ~= "table" or type(j.daily) ~= "table" then
    return nil, "响应格式错误"
  end
  local cur, daily = j.current, j.daily
  local temp, hum, code = num(cur.temperature_2m), num(cur.relative_humidity_2m), num(cur.weather_code)
  if not temp or not hum or not code then return nil, "天气字段缺失" end
  local out = {
    temp = temp,
    feels = num(cur.apparent_temperature) or temp,
    hum = clamp(hum, 0, 100),
    code = math.floor(code + 0.5),
    is_day = num(cur.is_day) == 1 and 1 or 0,
    wind = math.max(0, num(cur.wind_speed_10m) or 0),
    winddeg = (num(cur.wind_direction_10m) or 0) % 360,
    days = {},
    sunrise = "",
    sunset = "",
  }
  local tz = num(j.utc_offset_seconds)
  if tz then out.tz = clamp(math.floor(tz / 60 + 0.5), -720, 840) end
  local function at(arr, i)
    if type(arr) == "table" then return arr[i] end
  end
  local times = daily.time
  if type(times) == "table" then
    for i = 1, math.min(3, #times) do
      local c, hi, lo = num(at(daily.weather_code, i)), num(at(daily.temperature_2m_max, i)), num(at(daily.temperature_2m_min, i))
      if c and hi and lo then
        out.days[#out.days + 1] = {
          date = text(times[i]) or "",
          code = math.floor(c + 0.5), hi = hi, lo = lo,
        }
      end
    end
  end
  local sr, ss = text(at(daily.sunrise, 1)), text(at(daily.sunset, 1))
  if sr then out.sunrise = sr:match("T(%d%d:%d%d)") or "" end
  if ss then out.sunset = ss:match("T(%d%d:%d%d)") or "" end
  return out
end

function M.parse_air(j)
  if type(j) ~= "table" or type(j.current) ~= "table" then return nil end
  local pm = num(j.current.pm2_5)
  if pm and pm >= 0 and pm <= 2000 then return pm end
  return nil
end

-- 中国 HJ 633-2012 的 PM2.5 24h 分级近似；返回文字与胶囊底色。
function M.aqi(pm)
  if not pm then return "未知", 0x3B4350 end
  if pm <= 35 then return "优", 0x9CCA7F end
  if pm <= 75 then return "良", 0xF7DB64 end
  if pm <= 115 then return "轻度", 0xF29F39 end
  if pm <= 150 then return "中度", 0xBA3779 end
  if pm <= 250 then return "重度", 0x880B20 end
  return "严重", 0x7E0023
end

function M.beaufort(kmh)
  local bounds = { 1, 6, 12, 20, 29, 39, 50, 62, 75, 89, 103, 118 }
  for i = 1, #bounds do
    if kmh < bounds[i] then return i - 1 end
  end
  return 12
end

function M.wind(deg, kmh)
  local dirs = { "北", "东北", "东", "东南", "南", "西南", "西", "西北" }
  local idx = math.floor(((deg % 360) + 22.5) / 45) % 8 + 1
  local scale = M.beaufort(kmh or 0)
  local dir = dirs[idx] .. "风"
  if scale == 0 then
    return { dir = dir, scale = 0, text = "微风" }
  end
  return { dir = dir, scale = scale, text = dir .. scale .. "级" }
end

return M
