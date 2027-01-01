-- The simulator discards errors raised in many callbacks. Staged copies of the addon's files run in BBSimEnv, which logs them.
local function Report(err)
    io.write("Lua error: ", tostring(err), "\n")
    io.flush()
    geterrorhandler()(err)
    return err
end

local function Pack(...) return { n = select("#", ...), ... } end

local function Guard(fn)
    if type(fn) ~= "function" then return fn end
    return function(...)
        local args = Pack(...)
        local out = Pack(xpcall(function() return fn(unpack(args, 1, args.n)) end, Report))
        if not out[1] then error(out[2], 0) end
        return unpack(out, 2, out.n)
    end
end

local function GuardAll(...)
    local args = Pack(...)
    for i = 1, args.n do args[i] = Guard(args[i]) end
    return unpack(args, 1, args.n)
end

local function Guarded(call)
    return function(...) return call(GuardAll(...)) end
end

local env = {}
BBSimEnv = env

for _, name in ipairs({ "hooksecurefunc", "secureexecuterange", "securecallfunction" }) do env[name] = Guarded(_G[name]) end

env.securecallmethod = function(...)
    local args = Pack(...)
    return Guard(function() return securecallmethod(unpack(args, 1, args.n)) end)()
end

env.EventUtil = setmetatable({ ContinueOnAddOnLoaded = Guarded(EventUtil.ContinueOnAddOnLoaded) }, { __index = EventUtil })

local function Registrar(name)
    return function(_, ...) return EventRegistry[name](EventRegistry, GuardAll(...)) end
end
env.EventRegistry = setmetatable({
    RegisterCallback = Registrar("RegisterCallback"),
    RegisterFrameEventAndCallback = Registrar("RegisterFrameEventAndCallback"),
}, { __index = EventRegistry })

-- Menu descriptions and their submenus take callbacks of their own.
local function GuardMenu(item)
    for _, name in ipairs({ "CreateButton", "CreateRadio", "CreateCheckbox", "SetTooltip", "AddInitializer" }) do
        local original = item[name]
        if type(original) == "function" then
            item[name] = function(...)
                local made = original(GuardAll(...))
                if name:find("^Create") then GuardMenu(made) end
                return made
            end
        end
    end
end

local function Generator(fn)
    if type(fn) ~= "function" then return fn end
    return Guard(function(owner, root, ...)
        GuardMenu(root)
        return fn(owner, root, ...)
    end)
end

env.MenuUtil = setmetatable({
    CreateContextMenu = function(owner, generator, ...) return MenuUtil.CreateContextMenu(owner, Generator(generator), ...) end,
}, { __index = MenuUtil })

-- Widgets copy their mixins when made, so each one is wrapped.
env.CreateFrame = function(...)
    local frame = CreateFrame(...)
    local setupMenu, register = frame.SetupMenu, frame.RegisterCallback
    if setupMenu then frame.SetupMenu = function(self, generator) return setupMenu(self, Generator(generator)) end end
    if register then frame.RegisterCallback = Guarded(register) end
    return frame
end

env.CreateScrollBoxListLinearView = function(...)
    local view = CreateScrollBoxListLinearView(...)
    for _, name in ipairs({ "SetElementInitializer", "SetElementExtentCalculator", "SetElementFactory", "SetElementResetter" }) do
        view[name] = Guarded(view[name])
    end
    return view
end

-- Last: with __newindex in place, the assignments above would have replaced the real globals.
setmetatable(env, { __index = _G, __newindex = _G })
