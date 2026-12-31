-- Venue order follows venues.luau. POI IDs come from VISE's world_poi_catalog.hpp.
-- Offsets are metres east/north of that venue's pin. These are suggestions,
-- not collision data. Verify ground, roads, water and occupied space at runtime.
-- Stops hold dx, dy, dwell seconds, preferred scenario and alternate scenario.
local call="stand_cellphone"
local map="stand_checkmap"
local photo="stand_camera_takephoto"
local selfie="stand_cellphone_camera_selfie"
local food="stand_eat_handheldfood"
local drink="stand_drink"
local smoke="stand_smoke"
local look="stand_inspect"
local notes="stand_write_notebook"
local list="stand_clipboard_inventory"
local view="stand_binoculars"
local read="stand_read_magazine"
local stretch="stand_stretch"
local function plan(poi,foot,stops,mode,guards,activity,route,shuttle)
    return {poi=poi,mode=mode or "foot",activity=activity or foot,fallback=foot,
        stops=stops,guards=guards,route=route,shuttle=shuttle}
end
return {
    -- Vice City and the beaches
    -- 1 • Robinsons Bakery
    plan(630,"Follow the coffee run toward Sipster.",
        {{-12,4,8,food,drink},{-27,14,6,drink,call},{-6,17,5,call,look}}),
    -- 2 • RON Car Wash - Bayside
    plan(637,"Check the pumps for someone on the phone.",
        {{-20,6,6,call,smoke},{-10,-11,8,list,look},{-27,-6,5,look,call}},
        "car",1,"Watch for a car circling the wash.",
        {{-24,-18},{-82,-21},{-80,53},{17,52}}),
    -- 3 • Pronto Art
    plan(2337,"Look for someone photographing the art.",
        {{8,-9,7,photo,call},{15,5,4,look,notes},{3,12,6,"stand_cellphone_camera",photo}}),
    -- 4 • Status Auto Imports
    plan(2482,"Check the cars near the charger.",
        {{13,-34,9,list,look},{2,-25,6,photo,call},{24,-19,5,call,notes}},
        "car",2,"Look for a short test drive by the showroom.",
        {{6,-34},{87,-19},{87,-91},{-11,-91}}),
    -- 5 • Dynamix Fitness
    plan(209,"Watch for a warm-up on the way to the deli.",
        {{-5,10,7,stretch,look},{-16,22,8,"stand_stretch_arms",stretch},{-23,9,6,"stand_proteinshake",drink}}),
    -- 6 • Y Hotel Outdoor Bar
    plan(752,"Look for a tourist posing for selfies.",
        {{12,-8,7,selfie,photo},{23,4,9,drink,call},{12,18,6,"stand_cellphone_camera",look}}),
    -- 7 • Mamma Cita's Cafe - Ocean Beach
    plan(542,"Watch the short walk between cafe and shops.",
        {{8,5,6,drink,food},{-9,8,8,"stand_browse_armscrossed",look},{-17,-6,5,call,drink}}),
    -- 8 • Vice City Pawn
    plan(255,"Look for a shopper comparing prices.",
        {{6,-8,6,notes,call},{21,-7,8,"stand_browse_armscrossed",look},{20,9,6,call,notes}}),
    -- 9 • Rideout Customs
    plan(59,"Look for someone inspecting the bodywork.",
        {{11,-15,7,look,notes},{22,-4,6,smoke,call},{5,8,6,call,photo}},
        "bike",0,"Watch for a lone rider testing a motorcycle.",
        {{2,-9},{95,-11},{95,47},{-36,46},{-39,-13}}),
    -- 10 • Black Spot Tattoo
    plan(218,"Watch for a selfie outside the tattoo shop.",
        {{6,9,7,selfie,call},{11,-7,6,look,smoke},{17,-19,6,call,selfie}}),
    -- 11 • Aural Expert
    plan(764,"Look for someone comparing electronics.",
        {{7,8,5,look,notes},{18,0,7,"stand_tablet",call},{10,-16,6,call,look}}),
    -- 12 • Galina Ballet Opera House Deli
    plan(457,"Watch the walk from deli to opera house.",
        {{-6,-7,7,food,drink},{-11,11,8,read,call},{9,21,6,photo,look}}),
    -- 13 • Wildland Zoo Beach Bar
    plan(742,"Watch for binoculars near the beach bar.",
        {{-17,15,8,view,photo},{2,23,6,drink,call},{14,7,6,photo,look}},
        "boat",1,"Look for a boat north of the beach bar.",
        {{-61,31},{-103,64},{-40,106},{45,84},{-12,72}}),
    -- 14 • Caribbean Cuisine
    plan(1684,"Follow a takeout order toward Hyper Ink.",
        {{5,-10,6,food,drink},{9,-29,7,look,smoke},{-5,-20,6,call,look}}),
    -- 15 • Muscle Sands
    plan(211,"Watch for a beach workout.",
        {{11,-9,7,"stand_squats",stretch},{13,12,7,stretch,call},{-2,17,8,"stand_burpee","stand_stretch_arms"}}),
    -- 16 • Las Palomas Restaurant
    plan(2075,"Look for a smoke break outside the restaurant.",
        {{-7,6,8,smoke,call},{-24,1,5,call,look},{-20,-14,6,"stand_armscrossed",look}}),
    -- 17 • Crust Fund - Downtown
    plan(405,"Follow the pizza break down the block.",
        {{-10,-6,7,food,drink},{-27,-4,5,call,look},{-21,10,6,drink,food}}),
    -- 18 • Lizzy's Glizzies
    plan(527,"Watch for someone heading to Blazed Burgers.",
        {{-3,-7,5,call,notes},{-6,-23,8,food,drink},{9,-12,6,drink,call}}),
    -- 19 • The Good Dough Bagel Co. - Downtown
    plan(686,"Watch for a bagel run past Simply Sound.",
        {{-6,-4,6,food,drink},{9,4,5,drink,call},{3,17,7,look,notes}}),
    -- 20 • Spire Theatre
    plan(2466,"Look for someone photographing the theatre.",
        {{12,-6,6,photo,look},{22,-15,5,call,notes},{19,4,8,"stand_cellphone_camera",photo}}),
    -- 21 • Romeo Cole Beachside Bar
    plan(632,"Watch the walk between cocktail huts.",
        {{8,-6,7,drink,call},{6,-19,8,"stand_drink_cellphone",drink},{-7,-29,5,selfie,call}}),
    -- 22 • Spicy Mermaid Outdoor Bar
    plan(654,"Watch for a detour to Volcano Coffee.",
        {{-7,6,5,call,look},{-21,7,9,drink,call},{-14,-6,6,read,drink}}),
    -- 23 • Gino's Nitrogen Ice Cream
    plan(460,"Watch for someone finishing a cold dessert.",
        {{8,-7,8,food,drink},{17,-16,6,selfie,call},{20,2,5,drink,look}}),
    -- 24 • Frank's Waffles
    plan(452,"Watch the takeout line for a phone call.",
        {{8,-11,8,call,look},{18,-5,5,food,drink},{11,8,6,smoke,call}}),
    -- 25 • Voodoo Tiki
    plan(738,"Look for a dancer near the bar.",
        {{4,-7,9,"stand_dance_latin_low",drink},{12,5,7,drink,call},{7,17,6,selfie,look}}),
    -- 26 • Reggie's Family Soul Food
    plan(621,"Watch for a food run toward the work site.",
        {{-9,-4,6,food,drink},{-25,-16,7,call,notes},{-27,-3,6,"stand_surveyconstruction",look}},
        "car",1,"Watch for a car circling the takeout spot.",
        {{-20,-13},{-73,-74},{2,-79},{20,-27},{-58,34}}),
    -- Key Lento and the Keys
    -- 27 • The Rusty Anchor Outdoor Bar
    plan(692,"Watch for a drink on the waterfront.",
        {{-17,6,8,drink,smoke},{-6,-10,6,call,drink},{10,-17,7,"stand_drink_gangvibe",look}},
        "boat",0,"Look west for a boat passing the Anchor.",
        {{-47,12},{-92,81},{-117,1},{-66,-72}}),
    -- 28 • The Inked Mermaid
    plan(2572,"Watch the tattoo shop for a smoke break.",
        {{-9,6,9,smoke,look},{-17,-10,5,call,notes},{-6,-19,7,"stand_cellphone_camera",look}}),
    -- 29 • Key Lento Yard Sale
    plan(118,"Look for a buyer checking the merchandise.",
        {{7,8,7,look,notes},{20,5,9,"stand_browse_armscrossed",look},{9,-6,6,notes,call}}),
    -- 30 • The Cheeky Mutineer
    plan(680,"Look for a party spilling outside.",
        {{10,-9,8,"stand_dance_rock_low",drink},{19,-3,7,drink,call},{14,12,6,"stand_drink_cellphone",smoke}}),
    -- 31 • Island Dreams Boat Charters
    plan(2002,"Watch the charter office for a clipboard.",
        {{-16,23,8,list,notes},{-8,30,7,map,look},{-23,19,6,call,look}},
        "boat",1,"Watch the charter boat off the southeast shore.",
        {{27,-33},{88,3},{100,-60},{18,-95}}),
    -- 32 • Key Lento Canoes & Kayaks
    plan(2037,"Look for someone plotting a paddle trip.",
        {{-7,4,8,map,call},{-11,20,5,photo,look},{3,14,6,"stand_cellphone_camera",call}}),
    -- 33 • Key Lento Candy
    plan(506,"Follow a snack run toward Nifty Threads.",
        {{-6,-8,6,food,drink},{-16,-20,7,look,notes},{-21,-6,5,call,look}}),
    -- 34 • Shrimp & Save
    plan(645,"Watch for a stock check by the mini-mart.",
        {{9,12,8,list,notes},{19,22,6,call,look},{21,4,7,"stand_tablet",notes}}),
    -- 35 • Psychic Fortune Teller
    plan(2338,"Look for someone pacing after a reading.",
        {{-9,-6,6,"stand_stressed",smoke},{5,3,6,call,look},{17,11,5,"stand_armscrossed",notes}}),
    -- 36 • The Siren's Chest
    plan(824,"Watch for a buyer pricing jewelry.",
        {{4,-10,7,"stand_browse_armscrossed",look},{-12,-17,6,notes,call},{-18,-4,6,call,look}}),
    -- County towns
    -- 37 • Lennie's Diner
    plan(523,"Look for a traveler studying a road map.",
        {{-20,6,9,map,call},{-7,17,6,drink,smoke},{13,8,5,call,look}},
        "bike",1,"Watch for a motorcycle on the diner road.",
        -- Follow the bend to the junction, then retrace the diner road.
        {{-38,0},{-10,33},{0,82},{0,130}},true),
    -- 38 • Paradise Wines Vineyard Bar
    plan(590,"Look for a survey of the vineyard.",
        {{-23,-22,7,view,look},{-28,0,8,notes,photo},{-10,-7,6,photo,call}},
        "heli",1,"Look up for a helicopter circling the vines.",
        {{-4,-24,49},{-108,23,58},{23,123,65},{114,-61,55}}),
    -- 39 • Thrillbilly Mud Club BBQ Tent
    plan(709,"Watch for a spectator cheering by the tents.",
        {{-9,8,8,"stand_cheer",photo},{7,14,7,"stand_cheer_drink",drink},{14,-5,6,"stand_cellphone_camera_overhead",photo}}),
    -- 40 • Blood Sugar Tattoo
    plan(219,"Watch the walk from tattoo shop to ShoreFront.",
        {{-5,-6,6,call,smoke},{-17,5,7,look,notes},{-7,14,5,selfie,photo}}),
    -- 41 • Game Horde
    plan(792,"Look for a shopper comparing game prices.",
        {{-10,-4,6,"stand_tablet",call},{-12,10,7,"stand_browse_armscrossed",look},{3,16,5,call,notes}}),
    -- 42 • Frontier Mini Golf
    plan(790,"Watch for someone checking a scorecard.",
        {{11,-7,9,"stand_golf_scorecard",notes},{7,13,6,look,call},{-12,17,8,"stand_golf_scorecard",notes}}),
    -- 43 • Leonida Truck Stop
    plan(524,"Check the pumps for a driver planning a route.",
        {{9,14,7,map,call},{19,2,6,list,look},{6,-12,8,smoke,drink}},
        "car",2,"Watch for a car driving past the Xero pumps.",
        {{4,26},{70,61},{85,-23},{11,-54}}),
    -- 44 • Swampy Sal's Safari
    plan(2502,"Look for a wildlife spotter on the bank.",
        {{-32,-21,8,view,look},{-19,-6,7,photo,call},{-11,-19,6,map,notes}},
        "airboat",0,"Watch the swamp west of Sal's for an airboat.",
        {{-65,-29},{-90,18},{-112,-61},{-44,-103}}),
    -- 45 • Gator Shack
    plan(458,"Look for a map reader by the hunting shop.",
        {{-6,9,7,map,look},{9,12,6,food,drink},{18,-1,8,smoke,call}}),
    -- 46 • Timeless Peculiars
    plan(827,"Watch for a collector photographing antiques.",
        {{7,-9,6,photo,look},{-10,-3,6,notes,call},{-17,13,7,"stand_cellphone_camera",look}}),
    -- 47 • Cash's Crawfish
    plan(371,"Follow a snack break toward the mini-mart.",
        {{10,3,9,food,drink},{19,16,6,call,look},{4,18,8,drink,call}}),
    -- Outer islands and western shore
    -- 48 • Draper Island
    plan(1128,"Look for someone surveying the island.",
        {{12,14,8,view,photo},{-7,21,6,notes,map},{-12,6,7,"stand_surveyconstruction",look}},
        "heli",0,"Look for a helicopter over the island.",
        {{2,-7,55},{-62,105,63},{92,-5,65},{-44,-114,58}}),
    -- 49 • Chicky's Tiki Bar
    plan(378,"Watch for a drink and a view of the water.",
        {{10,-15,8,drink,call},{-4,-19,7,photo,look},{-13,-7,6,"stand_drink_cellphone",drink}},
        "boat",1,"Look east for a boat passing the tiki bar.",
        {{46,-14},{98,21},{99,-61},{49,-75}}),
    -- 50 • Smooth Sand Meditation
    plan(1241,"Watch for a stretch on the sand.",
        {{-6,-16,8,stretch,look},{-16,-21,7,"stand_stretch_arms",stretch},{7,-16,7,"stand_stretch","stand_armscrossed"}}),
}
