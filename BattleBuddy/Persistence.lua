BattleBuddyPersistence = {}

local Persistence = BattleBuddyPersistence

Persistence.Status = "uninitialized"

function Persistence.Initialize(rawStore)
    local model = BattleBuddyTeams or BattleBuddyStore
    local store, classification = model.Initialize(rawStore)
    if not store then
        Persistence.Status = classification
        return nil, classification
    end

    Persistence.Status = classification
    return store, classification
end

local unreadable

--- Loads the saved data. Data that cannot be read is set aside for this session, and PutBack returns it untouched.
function Persistence.Load()
    local store, classification = Persistence.Initialize(BattleBuddyDB)
    unreadable = not store and BattleBuddyDB or nil
    BattleBuddyDB = store or BattleBuddyStore.New()
    return classification
end

function Persistence.PutBack()
    if unreadable ~= nil then BattleBuddyDB = unreadable end
end

if CreateFrame then
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("PLAYER_LOGOUT")
    frame:SetScript("OnEvent", Persistence.PutBack)
end
