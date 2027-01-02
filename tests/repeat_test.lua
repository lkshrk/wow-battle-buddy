local root = (... or ".")
dofile(root .. "/tests/support/repeat_env.lua")(root)
local Next = BattleBuddyRepeat.Next

local function Expect(step, state, what)
    local got = Next(state)
    if got ~= step then error(("%s: expected %s, got %s"):format(what, step, tostring(got)), 2) end
end

Expect("wait", { wait = true, wrongTeam = true, hurt = true, reviveReady = true }, "while the last step takes effect")
Expect("load", { wrongTeam = true, hurt = true, reviveReady = true }, "another team in the slots")
Expect("revive", { hurt = true, reviveReady = true, buff = {} }, "a scratch with the free spell ready")
Expect("talk", { hurt = true, item = 1, targeted = true }, "a scratch without the spell")
Expect("item", { hurt = true, bad = true, item = 1, targeted = true }, "a badly hurt pet without the spell")
Expect("stableTarget", { hurt = true, bad = true, item = 1, stable = "untargeted" }, "free healing before items")
Expect("stableTalk", { hurt = true, bad = true, item = 1, stable = "near" }, "beside the stable master")
Expect("stableHeal", { hurt = true, bad = true, item = 1, stable = "dialog" }, "in the stable master's dialog")
Expect("item", { hurt = true, bad = true, dead = true, item = 1, stable = "far" }, "the stable master is out of reach")
Expect("stableWalk", { hurt = true, bad = true, dead = true, stable = "far" }, "out of reach and nothing to use")
Expect("rest", { hurt = true, bad = true, dead = true }, "a dead pet and nothing to heal it")
Expect("target", { hurt = true, bad = true }, "badly hurt, alive and nothing to heal it")
Expect("buff", { buff = {}, dialog = true, option = 7 }, "a missing buff before the battle")
Expect("fight", { dialog = true, option = 7 }, "the enemy's dialog")
Expect("choose", { dialog = true }, "a dialog with unknown options")
Expect("walk", { targeted = true, near = false }, "a target out of reach")
Expect("talk", { targeted = true }, "a target in reach")

print("repeat tests passed")
