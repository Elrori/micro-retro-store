-- 精简 JSON 解码器（仅解码）。null 用哨兵表示，避免稀疏数组丢项。
local json = {}
local sub, find, char, concat = string.sub, string.find, string.char, table.concat
local floor = math.floor

local NULL = {}
json.null = NULL

local function fail(pos, msg)
  error({ json_error = true, pos = pos, msg = msg }, 0)
end

local function skip(s, i)
  return find(s, "[^ \t\r\n]", i) or #s + 1
end

local function utf8(cp)
  if cp < 0x80 then return char(cp) end
  if cp < 0x800 then return char(0xC0 + floor(cp / 64), 0x80 + cp % 64) end
  if cp < 0x10000 then
    return char(0xE0 + floor(cp / 4096), 0x80 + floor(cp / 64) % 64, 0x80 + cp % 64)
  end
  return char(0xF0 + floor(cp / 262144), 0x80 + floor(cp / 4096) % 64,
    0x80 + floor(cp / 64) % 64, 0x80 + cp % 64)
end

local escapes = { ['"'] = '"', ['\\'] = '\\', ['/'] = '/', b = '\b', f = '\f', n = '\n', r = '\r', t = '\t' }

local function hex4(s, i)
  local h = sub(s, i, i + 3)
  if #h ~= 4 or not h:match("^%x%x%x%x$") then fail(i, "bad unicode escape") end
  return tonumber(h, 16), i + 4
end

local function parse_string(s, i)
  i = i + 1
  local out = {}
  while true do
    local j = find(s, '[\\"%c]', i)
    if not j then fail(i, "unterminated string") end
    if j > i then out[#out + 1] = sub(s, i, j - 1) end
    local c = sub(s, j, j)
    if c == '"' then return concat(out), j + 1 end
    if c ~= '\\' then fail(j, "control character in string") end
    local e = sub(s, j + 1, j + 1)
    local simple = escapes[e]
    if simple then
      out[#out + 1] = simple
      i = j + 2
    elseif e == 'u' then
      local cp
      cp, i = hex4(s, j + 2)
      if cp >= 0xD800 and cp <= 0xDBFF then
        if sub(s, i, i + 1) ~= '\\u' then fail(i, "lone surrogate") end
        local lo
        lo, i = hex4(s, i + 2)
        if lo < 0xDC00 or lo > 0xDFFF then fail(i, "bad surrogate") end
        cp = 0x10000 + (cp - 0xD800) * 1024 + (lo - 0xDC00)
      elseif cp >= 0xDC00 and cp <= 0xDFFF then
        fail(i, "lone surrogate")
      end
      out[#out + 1] = utf8(cp)
    else
      fail(j, "bad escape")
    end
  end
end

local parse_value

local function parse_number(s, i)
  local num = s:match("^-?%d+%.?%d*[eE][+-]?%d+", i) or s:match("^-?%d+%.?%d*", i)
  if not num then fail(i, "bad number") end
  return tonumber(num), i + #num
end

local function parse_array(s, i)
  i = skip(s, i + 1)
  local t = {}
  if sub(s, i, i) == ']' then return t, i + 1 end
  while true do
    local v
    v, i = parse_value(s, i)
    t[#t + 1] = v
    i = skip(s, i)
    local c = sub(s, i, i)
    if c == ']' then return t, i + 1 end
    if c ~= ',' then fail(i, "expected ',' or ']'") end
    i = skip(s, i + 1)
  end
end

local function parse_object(s, i)
  i = skip(s, i + 1)
  local t = {}
  if sub(s, i, i) == '}' then return t, i + 1 end
  while true do
    if sub(s, i, i) ~= '"' then fail(i, "expected object key") end
    local k
    k, i = parse_string(s, i)
    i = skip(s, i)
    if sub(s, i, i) ~= ':' then fail(i, "expected ':'") end
    i = skip(s, i + 1)
    local v
    v, i = parse_value(s, i)
    t[k] = v
    i = skip(s, i)
    local c = sub(s, i, i)
    if c == '}' then return t, i + 1 end
    if c ~= ',' then fail(i, "expected ',' or '}'") end
    i = skip(s, i + 1)
  end
end

function parse_value(s, i)
  i = skip(s, i)
  local c = sub(s, i, i)
  if c == '"' then return parse_string(s, i) end
  if c == '{' then return parse_object(s, i) end
  if c == '[' then return parse_array(s, i) end
  if c == '-' or (c >= '0' and c <= '9') then return parse_number(s, i) end
  if sub(s, i, i + 3) == 'true' then return true, i + 4 end
  if sub(s, i, i + 4) == 'false' then return false, i + 5 end
  if sub(s, i, i + 3) == 'null' then return NULL, i + 4 end
  fail(i, "unexpected character")
end

function json.decode(s)
  if type(s) ~= "string" then return nil, "not a string" end
  local ok, value, pos = pcall(function()
    local v, i = parse_value(s, 1)
    i = skip(s, i)
    if i <= #s then fail(i, "trailing data") end
    return v, i
  end)
  if not ok then
    if type(value) == "table" and value.json_error then
      return nil, value.msg .. "@" .. tostring(value.pos)
    end
    error(value, 0) -- 指令或内存超限等系统错误不吞掉
  end
  return value, pos
end

return json
