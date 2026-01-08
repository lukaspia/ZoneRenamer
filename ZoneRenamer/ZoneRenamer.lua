-- #############################################################
-- ZoneRenamer.lua (Retail Full Version - TWW)
-- Naprawiono błędy eventów i zaktualizowano API mapy
-- #############################################################

local addonName = "ZoneRenamer"
local DEBUG = false

local LOCAL_FONT_PATH = "Interface\\AddOns\\ZoneRenamer\\fonts\\frizquadratatt_pl.ttf"

-- SavedVariables
ZoneRenamerMissing = ZoneRenamerMissing or {}

---------------------------------------------------------------
-- Utils
---------------------------------------------------------------
local function dbg(...)
    if not DEBUG then return end
    print("|cff00ff00[ZoneRenamer]|r", ...)
end

local function CleanText(s)
    if not s or type(s) ~= "string" then return s end
    s = s:gsub("|c%x%x%x%x%x%x%x%x(.-)|r", "%1")
    return s:match("^%s*(.-)%s*$")
end

---------------------------------------------------------------
-- Zone Names & Logic (Zintegrowane z danymi zewnętrznymi)
---------------------------------------------------------------
local ZoneNamesLower = {}
local ZoneNamesByID = {}

local function BuildZoneNameTables()
    ZoneNamesLower = {}
    ZoneNamesByID = {}
    if type(ZoneNames) ~= "table" then return end
    for k, v in pairs(ZoneNames) do
        if type(k) == "number" then
            ZoneNamesByID[k] = v
        elseif type(k) == "string" then
            ZoneNamesLower[string.lower(k)] = v
        end
    end
end

local function LookupReplacement(name, mapID)
    if mapID and ZoneNamesByID[mapID] then return ZoneNamesByID[mapID] end
    if not name then return nil end
    local clean = CleanText(name)
    if not clean then return nil end
    if ZoneNames and ZoneNames[clean] then return ZoneNames[clean] end
    return ZoneNamesLower[string.lower(clean)]
end

---------------------------------------------------------------
-- Retail Map API (C_Map)
---------------------------------------------------------------
local function GetCurrentMapID()
    return WorldMapFrame:GetMapID() or C_Map.GetBestMapForUnit("player")
end

local function GetMapNameFromID(mapID)
    if not mapID then return nil end
    local mapInfo = C_Map.GetMapInfo(mapID)
    return mapInfo and mapInfo.name or nil
end

---------------------------------------------------------------
-- UI: World Map Title
---------------------------------------------------------------
local function UpdateMapTitle()
    if not WorldMapFrame:IsShown() then return end

    -- W Retailu tytuł mapy to zazwyczaj TitleContainer.TitleText
    local titleFrame = WorldMapFrame.TitleContainer and WorldMapFrame.TitleContainer.TitleText
    if not titleFrame then return end

    local mapID = GetCurrentMapID()
    local mapName = GetMapNameFromID(mapID)

    if mapName then
        local rep = LookupReplacement(mapName, mapID)
        if rep and rep ~= "" then
            titleFrame:SetText(rep)
            titleFrame:SetFont(LOCAL_FONT_PATH, 14, "OUTLINE")
        end
    end
end

---------------------------------------------------------------
-- UI: Minimap
---------------------------------------------------------------
local function RenameMinimap()
    local mzt = _G["MinimapZoneText"]
    if not mzt then return end

    local txt = mzt:GetText()
    if not txt or txt == "" then return end

    local mapID = C_Map.GetBestMapForUnit("player")
    local rep = LookupReplacement(txt, mapID)

    if rep and txt ~= rep then
        mzt:SetText(rep)
        mzt:SetFont(LOCAL_FONT_PATH, 12, "OUTLINE")
    elseif not rep and not ZoneRenamerMissing[txt] then
        -- Logowanie brakujących nazw
        if txt:match("%a") then ZoneRenamerMissing[txt] = mapID or 0 end
    end
end

---------------------------------------------------------------
-- UI: Tooltips
---------------------------------------------------------------
local function ProcessTooltip(self)
    if self:IsForbidden() then return end
    local mapID = GetCurrentMapID()

    for i = 1, self:NumLines() do
        local line = _G[self:GetName() .. "TextLeft" .. i]
        local txt = line and line:GetText()
        if txt then
            local rep = LookupReplacement(txt, mapID)
            if rep and rep ~= txt then
                line:SetText(rep)
                -- Opcjonalnie zmiana czcionki: line:SetFont(LOCAL_FONT_PATH, 12, "")
            end
        end
    end
end

---------------------------------------------------------------
-- UI: NavBar (Okruszki nawigacji) - Poprawiona wersja
---------------------------------------------------------------
local function UpdateNavBar()
    if not WorldMapFrame or not WorldMapFrame.NavBar then return end

    local nav = WorldMapFrame.NavBar

    -- 1. Próbujemy bezpiecznie przejść przez buttonPool, jeśli istnieje
    if nav.buttonPool and nav.buttonPool.EnumerateActive then
        for button in nav.buttonPool:EnumerateActive() do
            local txt = button:GetText()
            if txt then
                local rep = LookupReplacement(txt)
                if rep and rep ~= txt then
                    button:SetText(rep)
                    if button.GetFontString then
                        local fs = button:GetFontString()
                        if fs then fs:SetFont(LOCAL_FONT_PATH, 12, "OUTLINE") end
                    end
                end
            end
        end
    end

    -- 2. Dodatkowo sprawdzamy dzieci, bo w Retailu przyciski bywają zagnieżdżone
    -- To jest fallback na wypadek, gdyby buttonPool był nil
    for _, child in ipairs({nav:GetChildren()}) do
        if child.GetText and child.SetText then
            local txt = child:GetText()
            if txt then
                local rep = LookupReplacement(txt)
                if rep and rep ~= txt then
                    child:SetText(rep)
                end
            end
        end
    end
end

---------------------------------------------------------------
-- Core Functions & Events
---------------------------------------------------------------
local function RenameAll()
    UpdateMapTitle()
    RenameMinimap()
    UpdateNavBar()
end

local f = CreateFrame("Frame")
-- Tylko eventy, które na pewno istnieją w Retail 11.0+
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ZONE_CHANGED")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("ZONE_CHANGED_INDOORS")
-- Zamiast MINIMAP_ZONE_CHANGED używamy zdarzeń aktualizacji danych mapy
f:RegisterEvent("AREA_POIS_UPDATED")

f:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        BuildZoneNameTables()
    end

    -- Opóźnienie, aby API mapy zdążyło pobrać poprawne ID po zmianie strefy
    C_Timer.After(0.1, RenameAll)
end)

-- Kluczowy Hook dla Mapy Świata (wywoływany przy każdej zmianie widoku mapy)
if WorldMapFrame then
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function()
        C_Timer.After(0.05, RenameAll)
    end)
end

-- Hook na tekst minimapy (aby reagował na zmiany nawet bez eventu)
if MinimapZoneText then
    hooksecurefunc(MinimapZoneText, "SetText", function(self, text)
        local mapID = C_Map.GetBestMapForUnit("player")
        local rep = LookupReplacement(text, mapID)
        if rep and text ~= rep then
            -- Używamy pcall, by uniknąć nieskończonej rekurencji, jeśli gra zablokuje zmianę
            pcall(self.SetText, self, rep)
            self:SetFont(LOCAL_FONT_PATH, 12, "OUTLINE")
        end
    end)
end

BuildZoneNameTables()
dbg("ZoneRenamer (Retail) załadowany bez błędów eventów.")