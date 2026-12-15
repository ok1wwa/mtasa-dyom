-- Interior browser (Settings tab): jump to an interior to place elements in it.
-- Coordinates: MTA wiki 'Interior IDs'. Interior 0 is the normal world.
local interiors = {
    {1,"Ammu-Nation 1",289.7870,-35.7190,1003.5160},
    {1,"Burglary House 1",224.6351,1289.012,1082.141},
    {1,"The Wellcome Pump",681.65,-452.86,-25.62},
    {1,"Restaurant 1",446.6941,-9.7977,1000.7340},
    {1,"Caligula's Casino",2235.2524,1708.5146,1010.6129},
    {1,"Denise's Place",244.0892,304.8456,999.1484},
    {1,"Shamal cabin",1.6127,34.7411,1199.0},
    {1,"Liberty City",-750.80,491.00,1371.70},
    {1,"Sweet's House",2525.0420,-1679.1150,1015.4990},
    {1,"Transfender",621.7850,-12.5417,1000.9220},
    {1,"Safe House 4",2216.5400,-1076.2900,1050.4840},
    {1,"Trials Stadium",-1401.13,106.110,1032.273},
    {1,"Warehouse 1",1405.3120,-8.2928,1000.9130},
    {1,"Doherty Garage",-2042.42,178.59,28.84},
    {1,"Sindacco Abattoir",963.6078,2108.3970,1011.0300},
    {1,"Sub Urban",203.8173,-46.5385,1001.8050},
    {1,"Wu Zi Mu's Betting place",-2159.9260,641.4587,1052.3820},
    {2,"Ryder's House",2464.2110,-1697.9520,1013.5080},
    {2,"Angel Pine Trailer",0.3440,-0.5140,999.4284},
    {2,"The Pig Pen",1213.4330,-6.6830,1000.9220},
    {2,"BDups Crack Palace",1523.7510,-46.0458,1002.1310},
    {2,"Big Smoke's Crack Palace",2543.6610,-1303.9320,1025.0700},
    {2,"Burglary House 2",225.756,1240.000,1082.149},
    {2,"Burglary House 3",447.470,1398.348,1084.305},
    {2,"Burglary House 4",491.740,1400.541,1080.265},
    {2,"Katie's Place",267.2290,304.7100,999.1480},
    {2,"Loco Low Co.",612.5910,-75.6370,997.9920},
    {2,"Reece's Barbershop",411.6259,-21.4332,1001.8046},
    {2,"Safe House 17",2237.5900,-1080.8699,1049.0234},
    {3,"Jizzy's Pleasure Domes",-2636.7190,1402.9170,906.4609},
    {3,"Brothel",940.6520,-18.4860,1000.9300},
    {3,"Brothel 2",967.5334,-53.0245,1001.1250},
    {3,"BDups Apartment",1527.38,-11.02,1002.10},
    {3,"Bike School",1494.3350,1305.6510,1093.2890},
    {3,"Big Spread Ranch",1210.2570,-29.2986,1000.8790},
    {3,"LV Tattoo Parlour",-204.4390,-43.6520,1002.2990},
    {3,"LVPD HQ",289.7703,171.7460,1007.1790},
    {3,"OG Loc's House",516.8890,-18.4120,1001.5650},
    {3,"Pro-Laps",207.3560,-138.0029,1003.3130},
    {3,"Las Venturas Planning Dept.",374.6708,173.8050,1008.3893},
    {3,"Record Label Hallway",1038.2190,6.9905,1001.2840},
    {3,"Driving School",-2027.9200,-105.1830,1035.1720},
    {3,"Johnson House",2496.0500,-1693.9260,1014.7420},
    {3,"Burglary House 5",234.733,1190.391,1080.258},
    {3,"Gay Gordo's Barbershop",418.6530,-82.6390,1001.8050},
    {3,"Helena's Place",292.4459,308.7790,999.1484},
    {3,"Inside Track Betting",826.8863,5.5091,1004.4830},
    {3,"Sex Shop",-106.7268,-19.6444,1000.7190},
    {3,"Wheel Arch Angels",614.3889,-124.0991,997.9950},
    {4,"24/7 shop 1",-27.3769,-27.6416,1003.5570},
    {4,"Ammu-Nation 2",285.8000,-84.5470,1001.5390},
    {4,"Burglary House 6",-262.91,1454.966,1084.367},
    {4,"Burglary House 7",221.4296,1142.423,1082.609},
    {4,"Burglary House 8",261.1168,1286.519,1080.258},
    {4,"Diner 2",460.0,-88.43,999.62},
    {4,"Dirtbike Stadium",-1435.8690,-662.2505,1052.4650},
    {4,"Michelle's Place",302.6404,304.8048,999.1484},
    {5,"Madd Dogg's Mansion",1262.1451,-785.3298,1091.9063},
    {5,"Well Stacked Pizza Co.",377.7758,-126.2766,1001.4920},
    {5,"Victim",221.3310,-6.6169,1002.0078},
    {5,"Burning Desire House",2351.1540,-1180.5770,1027.9770},
    {5,"Barbara's Place",322.1979,302.4979,999.1484},
    {5,"Burglary House 9",22.79996,1404.642,1084.43},
    {5,"Burglary House 10",228.9003,1114.477,1080.992},
    {5,"Burglary House 11",140.5631,1369.051,1083.864},
    {5,"The Crack Den",322.1117,1119.3270,1083.8830},
    {5,"Police Station (Barbara's)",322.72,306.43,999.15},
    {5,"Diner 1",448.7435,-110.0457,1000.0772},
    {5,"Ganton Gym",768.0793,5.8606,1000.7160},
    {5,"Vank Hoff Hotel",2232.8210,-1110.0180,1050.8830},
    {6,"Ammu-Nation 3",297.4460,-109.9680,1001.5160},
    {6,"Ammu-Nation 4",317.2380,-168.0520,999.5930},
    {6,"LSPD HQ",246.4510,65.5860,1003.6410},
    {6,"Safe House 3",2333.0330,-1073.9600,1049.0230},
    {6,"Safe House 5",2194.2910,-1204.0150,1049.0230},
    {6,"Safe House 6",2308.8710,-1210.7170,1049.0230},
    {6,"Cobra Marital Arts Gym",774.0870,-47.9830,1000.5860},
    {6,"24/7 shop 2",-26.7180,-55.9860,1003.5470},
    {6,"Millie's Bedroom",344.5200,304.8210,999.1480},
    {6,"Fanny Batter's Brothel",744.2710,1437.2530,1102.7030},
    {6,"RC Zero's Shop",-2241.0700,128.5200,1035.4195},
    {6,"Restaurant 2",443.9810,-65.2190,1050.0000},
    {6,"Burglary House 15",234.319,1066.455,1084.208},
    {6,"Burglary House 16",-69.049,1354.056,1080.211},
    {7,"Ammu-Nation 5 (2 floors)",315.3850,-142.2420,999.6010},
    {7,"8-Track Stadium",-1417.8720,-276.4260,1051.1910},
    {7,"Below the Belt Gym",774.2430,-76.0090,1000.6540},
    {8,"Safe House 2",2365.2383,-1134.2969,1050.875},
    {8,"Colonel Fuhrberger's House",2807.8990,-1172.9210,1025.5700},
    {8,"Burglary House 22",-42.490,1407.644,1084.43},
    {9,"Unknown safe house",2253.1740,-1139.0100,1050.6330},
    {9,"Andromeda cargo hold",315.48,984.13,1959.11},
    {9,"Burglary House 12",85.32596,1323.585,1083.859},
    {9,"Burglary House 13",260.3189,1239.663,1084.258},
    {9,"Cluckin' Bell",365.67,-11.61,1002},
    {10,"Four Dragons Casino",2009.4140,1017.8990,994.4680},
    {10,"RC Zero's Battlefield",-975.5766,1061.1312,1345.6719},
    {10,"Burger Shot",366.4220,-73.4700,1001.5080},
    {10,"Burglary House 14",21.241,1342.153,1084.375},
    {10,"Four Dragons Maintenance",1891.3960,1018.1260,31.8820},
    {10,"Safe House 1",2262.83,-1137.71,1050.63},
    {10,"Hashbury safe house",2264.5231,-1210.5229,1049.0234},
    {10,"24/7 shop 3",6.0780,-28.6330,1003.5490},
    {10,"Abandoned AC Tower",419.6140,2536.6030,10.0000},
    {10,"SFPD HQ",246.4410,112.1640,1003.2190},
    {11,"Four Dragons Office",2011.6030,1017.0230,39.0910},
    {11,"Los Santos safe house",2282.9766,-1140.2861,1050.8984},
    {11,"Ten Green Bottles Bar",502.3310,-70.6820,998.7570},
    {12,"Budget Inn Motel Room",444.6469,508.2390,1001.4194},
    {12,"The Casino",1132.9450,-8.6750,1000.6800},
    {12,"Macisla's Barbershop",411.6410,-51.8460,1001.8980},
    {12,"Safe house 7",2324.3848,-1148.4805,1050.7101},
    {12,"Modern safe house",2324.4990,-1147.0710,1050.7100},
    {13,"LS Atrium",1724.33,-1625.784,20.211},
    {13,"CJ's Garage",-2043.966,172.932,28.835},
    {14,"Kickstart Stadium",-1464.5360,1557.6900,1052.5310},
    {14,"Didier Sachs",204.1789,-165.8740,1000.5230},
    {14,"Francis Airport (front)",-1827.1473,7.2074,1061.1435},
    {14,"Francis Airport (baggage / tickets)",-1855.5687,41.2631,1061.1435},
    {14,"San Fierro Chunk (cutscene place)",-2015.6600,148.2000,27.6875},
    {14,"Wardrobe",255.7190,-41.1370,1002.0230},
    {15,"Binco",207.5430,-109.0040,1005.1330},
    {15,"Blood Bowl Stadium",-1394.20,987.62,1023.96},
    {15,"Jefferson Motel",2217.6250,-1150.6580,1025.7970},
    {15,"Burglary House 17",-285.711,1470.697,1084.375},
    {15,"Burglary House 18",327.808,1479.74,1084.438},
    {15,"Burglary House 19",375.572,1417.439,1081.328},
    {15,"Burglary House 20",384.644,1471.479,1080.195},
    {15,"Burglary House 21",295.467,1474.697,1080.258},
    {16,"24/7 shop 4",-25.3730,-139.6540,1003.5470},
    {16,"LS Tattoo Parlour",-204.5580,-25.6970,1002.2730},
    {16,"Sumo ring stadium",-1400,1250,1040},
    {17,"24/7 shop 5",-25.3930,-185.9110,1003.5470},
    {17,"Club",493.4687,-23.0080,1000.6796},
    {17,"Rusty Brown's - Ring Donuts",377.0030,-192.5070,1000.6330},
    {17,"Sherman Dam generator hall",-942.1320,1849.1420,5.0050},
    {17,"Hemlock Tattoo",377.0030,-192.5070,1000.6330},
    {18,"Lil' Probe Inn",-227.0280,1401.2290,27.7690},
    {18,"24/7 shop 6",-30.9460,-89.6090,1003.5490},
    {18,"Atrium",1726.1370,-1645.2300,20.2260},
    {18,"Warehouse 2",1296.6310,0.5920,1001.0230},
    {18,"Zip",161.4620,-91.3940,1001.8050},
}

local returnPoint
local function say(text) outputChatBox("[DYOM] "..text,255,220,120) end

local function jump(interior,x,y,z)
    local px,py,pz = getElementPosition(localPlayer)
    if interior ~= 0 and getElementInterior(localPlayer) == 0 then returnPoint = {px,py,pz} end
    if interior == 0 and returnPoint then x,y,z = unpack(returnPoint) end
    if interior == 0 and not returnPoint then return say("No saved outdoor position yet.") end
    setElementInterior(localPlayer,interior)
    setCameraInterior(interior)
    setElementPosition(localPlayer,x,y,z+0.5)
    setElementFrozen(localPlayer,false)
    say(interior == 0 and "Back in the normal world." or ("Interior %d - placed items use this interior."):format(interior))
end

-- interior groups as {name=,items={{label=,value=}}}; value 0 = back to the normal world
function dyomInteriorGroups()
    local groups = {{name="Normal world",items={{label="Return to the normal world",value=0}}}}
    local byId = {}
    for index,row in ipairs(interiors) do
        local group = byId[row[1]]
        if not group then
            group = {name="Interior "..row[1],items={}}
            byId[row[1]] = group
            groups[#groups+1] = group
        end
        group.items[#group.items+1] = {label=row[2],value=index}
    end
    return groups
end

function dyomInteriorPosition(value)
    local row=interiors[value]
    if row then return row[3],row[4],row[5]+0.5,row[1] end
end

function dyomJumpToInterior(value)
    local row = interiors[value]
    if value == 0 then jump(0,0,0,0) elseif row then jump(row[1],row[3],row[4],row[5]) else return false end
    return true
end

function dyomOpenInteriorBrowser(onJump)
    DyomPicker.open{title="Browse interiors",groups=dyomInteriorGroups(),onPick=function(value)
        if not dyomJumpToInterior(value) then return end
        if onJump then onJump() end
    end}
end
