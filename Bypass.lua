-- [[ AOID SAFE BYPASS | Anti-Kick & Remote Filter (Fixed) ]]
-- Kullanım: Ana scriptin en başına loadstring(bypass)() şeklinde ekle.

local Players = game:GetService("Players")
local player = Players.LocalPlayer
local environment = (getgenv and getgenv()) or _G

if environment.AoidSafeBypassActive then
    return
end
environment.AoidSafeBypassActive = true

local oldKick, oldShutdown, oldNamecall, hookedMt
local mtReadOnlyChanged = false

local blacklistedKeywords = {
    "kick", "ban", "flag", "cheat", "detect", "exploit", "hack",
    "anticheat", "ac_", "integrity", "violation", "suspend", "report"
}

---------------------------------------------------------
-- 1. KICK VE SHUTDOWN KORUMASI (Yerel Çaplı)
---------------------------------------------------------
if type(hookfunction) == "function" then
    pcall(function()
        oldKick = hookfunction(player.Kick, function(self, msg, ...)
            if self == player then
                warn("[Bypass] Yerel Kick engellendi! Sebep: " .. tostring(msg))
                return nil
            end
            return oldKick and oldKick(self, msg, ...) or nil
        end)
    end)

    pcall(function()
        if type(game.Shutdown) == "function" then
            oldShutdown = hookfunction(game.Shutdown, function(self, ...)
                warn("[Bypass] Oyun kapatılması engellendi!")
                return nil
            end)
        end
    end)
end

---------------------------------------------------------
-- 2. REMOTE FİLTRELEME (Güvenli Metatable Hook)
---------------------------------------------------------
local canHookNamecall = (type(getrawmetatable) == "function")
    and (type(setreadonly) == "function")
    and (type(newcclosure) == "function")
    and (type(getnamecallmethod) == "function")

if canHookNamecall then
    local ok, err = pcall(function()
        local mt = getrawmetatable(game)
        if not mt or type(mt.__namecall) ~= "function" then return end

        hookedMt = mt
        oldNamecall = mt.__namecall
        setreadonly(mt, false)
        mtReadOnlyChanged = true

        mt.__namecall = newcclosure(function(self, ...)
            local method = getnamecallmethod()
            if method == "FireServer" or method == "InvokeServer" then
                local remoteName = string.lower(tostring(self and self.Name or ""))
                for _, keyword in ipairs(blacklistedKeywords) do
                    if string.find(remoteName, keyword, 1, true) then
                        warn("[Bypass] Şüpheli Remote engellendi: " .. tostring(self and self.Name))
                        return nil
                    end
                end
            end
            return oldNamecall(self, ...)
        end)

        setreadonly(mt, true)
        mtReadOnlyChanged = false
    end)

    if not ok and mtReadOnlyChanged and hookedMt then
        pcall(function() setreadonly(hookedMt, true) end)
    end
    if not ok then
        warn("[Bypass] Namecall hook atlandı: " .. tostring(err))
    end
end

environment.AoidSafeBypassUnload = function()
    pcall(function()
        if hookedMt and oldNamecall and type(setreadonly) == "function" then
            setreadonly(hookedMt, false)
            hookedMt.__namecall = oldNamecall
            setreadonly(hookedMt, true)
        end
    end)
    environment.AoidSafeBypassActive = false
end

print("[Bypass] Safe Bypass hazır.")
