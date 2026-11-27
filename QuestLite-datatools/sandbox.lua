-- Sandbox for evaluating QuestieDB/Questie data & correction files as DATA.
-- No io/os/require/dofile/loadfile; only pure functions.
local SAFE = {
  pairs=pairs, ipairs=ipairs, next=next, type=type, tostring=tostring, tonumber=tonumber,
  select=select, error=error, assert=assert, pcall=pcall, setmetatable=setmetatable,
  getmetatable=getmetatable, rawget=rawget, rawset=rawset, rawequal=rawequal,
  string=string, table=table, math=math, print=print,
  unpack=table.unpack,
}
SAFE.bit = {
  band=function(a,b) return a & b end, bor=function(a,b) return a | b end,
  bxor=function(a,b) return a ~ b end, lshift=function(a,b) return a << b end,
  rshift=function(a,b) return a >> b end, bnot=function(a) return ~a end,
}
-- permissive table: unknown keys resolve to 0 (constants we don't care about)
local function Permissive(name)
  return setmetatable({}, {__index=function(t,k)
    if type(k)=="string" and k:match("^[A-Z_0-9]+$") then return 0 end
    local sub = Permissive(name.."."..tostring(k)); rawset(t,k,sub); return sub
  end, __call=function() return Permissive(name.."()") end})
end
function NewEnv(extra)
  local env = {}
  for k,v in pairs(SAFE) do env[k]=v end
  for k,v in pairs(extra or {}) do env[k]=v end
  env._G = env
  env.loadstring = function(src, name) return load(src, name, "t", env) end
  env.load = env.loadstring
  setmetatable(env, {__index=function(_,k) return Permissive(tostring(k)) end})
  return env
end
function RunIn(env, src, name, ...)
  local f, err = load(src, "@"..name, "t", env)
  if not f then error(err) end
  return f(...)
end
Permissive_ = Permissive
