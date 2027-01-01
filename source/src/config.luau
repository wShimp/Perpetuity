-- Perpetuity | Offline Story Mode | GTA VI 1.0.2.1 + VISE 1.2.6
-- Vacancies, offers and scheduled raids use the game calendar. Random disputes use playable seconds.
local Config = {
    startupSeconds = 2,
    alertLanguage = "en", -- Advance-party alerts only. Also accepts "fr" or "es".
    hunts = true,
    broker = "John Dog", intelKey = "U", raidHours = 3, firstText = 8, betweenJobs = 2*3600,
    promotionMin = 48, promotionMax = 72, -- game hours
    exitRange = 185, vacancy = 86400, autoAccept = false,
    takeoverFloor = 50, countIncapacitated = true,
    payEvery = 600, firstWar = 20*60, warGap = 20*60, warWindow = 180, safeTime = 900,
    -- Scale only the initial and recurring random street intervals. Leave scene length, travel and retries alone.
    streetIntervalScale = 4, firstEvent = 120, eventGap = 200, eventJitter = 70, eventTime = 105, visitRetry = 6,
    arrivalQuiet = 30, -- playable seconds after rapid travel or stepping out of a vehicle
    allowRaids = true, raidCapture = 50,
    streetGroups = true, sightingChance = 35, -- only temporary encounters outside operations
    territoryStep = 2, territoryCap = 15,
    alone = 15, clashChance = 18, clashGap = 360, patrolChance = 12,
    idleWeight = 35, passingWeight = 25, aheadWeight = 15, travelThreshold = 50,
    wars = true, encounters = true, bank = true, key = "F3", padOpen = true,
    spawnRange = 170, leaveRange = 215, radius = 62, saveKey = "campaign",
    tensionRise = 30, afterEvent = 40, fireMin = 50, fireMax = 55,
    respawnQuiet = 20, clashLine = -25, warLine = -35,
}
return Config

