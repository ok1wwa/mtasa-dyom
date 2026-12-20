-- Textures and world texture names from SnowMod 1.0.0 by Iron. Group i uses tex<i>.png.
local groups = {
    { -- tex1
        "bevflower1", "bevflower2", "starflower2", "starflower4",
    },
    { -- tex2
        "ivy4new", "kb_balcony_ferns", "kb_ivy2_256",
    },
    { -- tex3
        "kbplanter_plants1", "sm_minipalm1", "sm_Agave_bloom", "sm_Agave_2", "sm_Agave_1",
        "newtreeleaves128", "newtreeleavesb128", "sm_des_bush1",
    },
    { -- tex4
        "foliage256",
    },
    { -- tex5
        "hedge2",
    },
    { -- tex6
        "kb_ivy_256",
    },
    { -- tex7
        "Newtreed256",
    },
    { -- tex8
        "planta256",
    },
    { -- tex9
        "cos_hiwaymid_256", "cuntroad01_law", "desgreengrasstrckend", "desmudtrail", "desmudtrail2",
        "dirttracksforest", "dirttracksgrass256", "dt_road", "dt_road_stoplinea", "hiwayoutside_256",
        "roadnew4_256", "roadnew4_512", "sf_road5", "ws_freeway3", "snpedtest1",
        "sw_farmroad01", "Was_scrpyd_ground_track_crv",
    },
    { -- tex10
        "cw2_mountroad", "cw2_mounttrail", "des_1line256", "des_1lineend", "des_1linetar",
        "des_dirt2track", "des_dirt2trackr", "des_dirttrack1", "des_dirttrack1r", "des_dirttrackl",
        "des_pave_trackstart", "desert_1line256", "desert_1linetar", "Grass_path_law", "road2_256",
        "Tar_1line256HV", "Tar_1line256HVblend2", "Tar_1line256HVblenddrt", "Tar_1line256HVblenddrtdot", "Tar_1line256HVgtravel",
        "Tar_1line256HVlightsand", "Tar_1linefreewy", "Tar_freewyleft", "Tar_freewyright", "Tar_lineslipway",
        "Tar_venturasjoin",
    },
    { -- tex11
        "des_dirttrackx",
    },
    { -- tex12
        "ws_traintrax1",
    },
    { -- tex13
        "aamanbev96x", "aarprt8LAS", "acrooftop1256", "airportmetalwall256", "backstageceiling1_128",
        "backstagefloor1_256", "blendrock2grgrass", "BLOCK2", "boardwalk_la", "boardwalk2_la",
        "Bow_Abattoir_Conc2", "Bow_Abattoir_Floor_Clean", "Bow_Abpave_Gen", "Bow_church_dirt", "Bow_church_dirt_to_grass_side_t",
        "Bow_church_grass_alt", "Bow_church_grass_gen", "brickgrey", "brickred", "brickred2",
        "brngrss2stones", "brngrss2stonesB", "browntin1", "capitol1_LAwN", "carpark_128",
        "carpark_256128", "cityhallroof", "CJ_SLATEDWOOD", "cliffmid1", "cliffmid4",
        "compfence1_LAe", "comptroof1", "comptwall4", "conc_wall2_128H", "Concrete_rough_256",
        "concretedust2_line", "concretemanky", "concretenewb256", "concretenewb256128", "concretenewgery256",
        "Corner1_128", "corr_roof1", "corrRoof_64HV", "cos_hiwayins_256", "cos_hiwayout_256",
        "crackedgroundb", "cratetop128", "crazy paving", "crossing_law", "cs_rockdetail2",
        "cst_rock_coast_sfw", "ctmall07", "cw2_logwall", "cw2_mountboards1", "cw2_mountdirt",
        "cw2_mountdirt2forest", "cw2_mountdirt2grass", "cw2_mountdirtscree", "cw2_mountrock", "cw2_mounttrailblank",
        "cw2_weeroad1", "des_adobewall2", "des_adobewall3", "des_bullboards", "des_crackeddirt1",
        "des_dam_wall", "des_dirt1", "des_dirt1Grass", "des_dirt2", "des_dirt2dedgrass",
        "des_dirt2grass", "des_dirt2grgrass", "des_dirt2gygrass", "des_dirt2stones", "des_dirtgrassmix_grass4",
        "des_dirtgrassmixb", "des_dirtgrassmixbmp", "des_dirtgrassmixc", "des_dirtgravel", "des_dustconc",
        "des_flatlogs", "des_geyser", "des_grass2dirt1", "des_grass2scrub", "des_ntwnwall1",
        "des_oldrunway", "des_oldrunwayblend", "des_oldtinroof", "des_panelconc", "des_quarryrd",
        "des_quarryrdl", "des_quarryrdr", "des_redrock1", "des_redrock2", "des_redrockbot",
        "des_redrockmid", "des_ripplsand", "des_roadedge1", "des_roadedge2", "des_rocky1",
        "des_rocky1_dirt1", "des_rockyfill", "des_scrub1", "des_scrub1_dirt1", "des_shingles",
        "des_yelrock", "desclifftypebs", "desclifftypebsmix", "desertgravel256", "desertgravelgrass256",
        "desertgravelgrassroad", "desertgryard256", "desertgryard256grs2", "desertstones256", "desertstones256forestmix",
        "desertstones256grass", "desgrassbrn", "desgrassbrn_grn", "desgreengrass", "desgreengrassmix",
        "desmud", "desmud2forstfloor", "desmuddesgrsblend", "desmuddesgrsblend_sw", "desmudgrass",
        "desstones_dirt1", "dirt64b", "dirt64b2", "dirtblendlit", "dirtKB_64HV",
        "dockpave_256", "drvin_ground1", "dustyconcrete", "fancy_slab128", "FastFood1_LAe",
        "fence1", "ffbranch_mountdirt", "floor_tileone_256", "forest_rocks", "forestfloor_sones256",
        "forestfloor3", "forestfloor3_forest", "forestfloor4", "forestfloor256", "forestfloor256_blenddirt",
        "forestfloorblend", "forestfloorbranch256", "forestfloorgrass", "forumstand1_LAe", "GB_nastybar02",
        "GB_nastybar08", "genroof01_128", "genroof02_128", "gm_LAcarpark1", "gnhotelwall02_128",
        "Grass", "Grass_128HV", "Grass_concpath_128HV", "Grass_dry_64HV", "Grass_lawn_128HV",
        "Grass_path_128HV", "grass4_des_dirt2", "grass4dirtyb", "grass4dirty", "grass4dirtytrans",
        "grass10_grassdeep1", "grass10_stones256", "grass10des_dirt2", "grass10dirt", "grass10forest",
        "grassbrn2rockbrn", "grassbrn2rockbrnG", "grassbrn2rockbrnG2", "grassdead1", "grassdead1blnd",
        "grassdeep1", "grassdeep256", "grassdirtblend", "grassdry_128HV", "grassgrn256",
        "grassgrnbrn256", "grassgrnbrnx256", "grassshort2long256", "grasstype3", "grasstype3dirt",
        "grasstype4", "grasstype4_10", "grasstype4_forestblend", "grasstype4_mudblend", "grasstype4_staw",
        "grasstype4-3", "grasstype4blndtodirt", "grasstype4blndtomud", "grasstype5", "grasstype5_4",
        "grasstype5_desdirt", "grasstype5_dirt", "grasstype7", "grasstype10", "grasstype10_4blend",
        "grasstype510", "grasstype510_10", "gravelkb_128", "greycrossing", "greyground256",
        "greyground256sand", "greyground256128", "greymetal", "greystones01_128", "grifnewtex1x_LAS",
        "grifnewtex2x_LAS", "grn_window2_16", "hc_roofslates", "Heliconcrete", "helipad_grey1",
        "hiwayinside5_256", "hospital3_sfw", "Ind_Roadskank", "kbpavement_test", "LAroad_offroad1",
        "lasclifface", "lasjmscruffwall3", "LASLACMA6", "man_cellarfloor128", "mono1_sfe",
        "mono2_sfe", "motocross_256", "mountainskree_stones256", "newgrnd1_128", "newgrnd1brn_128",
        "NEWrockgrass_sfw", "parking1plain", "parking2", "parking2plain", "pav_brngrass",
        "pave_dirty", "Pave02_128", "pavea256", "pavebsand256", "pavebsand256grassblended",
        "pavebsandend", "pavepat2_128", "pavetilealley256128", "pier69_roof1", "pierbuild_roof1",
        "pinkpave", "plaintarmac1", "planks01", "poshground_sfw", "quarry_ground1",
        "redbrickground256", "redcliffroof_LA", "redclifftop256", "retainwall1", "roadblendcunt",
        "rock_country128", "rocktbrn_dirt2", "rocktbrn128", "rocktbrn128blnd", "rocktbrn128blndlit",
        "rocktq128", "rocktq128_dirt", "rocktq128_forestblend", "rocktq128_forestblend2", "rocktq128_grass4blend",
        "rocktq128blender", "rodeo3sjm", "roof04L256", "roof06L256", "roof09L256",
        "roof10L256", "roof11new", "rooftiles2", "rooftiles4", "rooftop_gz1",
        "rooftop_gz3", "roucghstonebrtb", "royaleroof01_64", "rufwaldock1", "sandgrnd128",
        "sandnew_law", "sandstonemixb", "sanpednhus1r", "sanpedock7", "sanruf",
        "scumtiles1_LAe", "sf_chinashopground", "SF_garden3", "sf_junction1", "sf_junction2",
        "sf_junction3", "sf_junction5", "sf_pave2", "sf_pave6", "sf_spray1",
        "sf_spray2", "sf_spray3", "sfn_grass1", "sfn_rock2", "sfn_rockgrass1",
        "sfn_rockgrass10", "sfn_rocktbrn128", "shingledblue_la", "shinglegrey_la", "shingles1",
        "shingles4", "shingles5", "shingles6", "shoptopa128", "sidelatino1_LAe",
        "sjmALLEY", "sjmbrwn3", "sjmcargr", "sjmgrund2b", "sjmhoodlawn9s",
        "sjmhoodlawn41", "sjmhoodlawn42", "sjmlahus26", "sjmlahus28", "sjmlahus29",
        "sjmlawarwall3", "sjmscorclawn", "sjmstair", "sl_flagstone1", "sl_LAbedingsoil",
        "sl_plazatile01", "sl_sfndirt01", "sl_sfngrass01", "sl_sfngrssdrt01", "sm_conc_hatch",
        "sm_quarry_belt_bad", "sm_quarry_conv_belt", "sm_rock2_desert", "snpdwargrn1", "stones256",
        "stones256128", "stormdrain2_nt", "stormdrain5_nt", "stormdrain6", "studwalltop_law",
        "sw_cabinroof", "sw_copgrass01", "sw_corrug", "sw_corrugtile", "sw_crops",
        "sw_dirt01", "sw_dirt01_forestblend", "sw_flatroof01", "sw_gasground", "sw_gasground2",
        "sw_grass01", "sw_grass01a", "sw_grassB01", "sw_newcorrug", "sw_path1",
        "sw_PDground", "sw_rock1a", "sw_rockgrass1", "sw_rockgrassB1", "sw_rockgrassB2",
        "sw_sand", "sw_sandgrass", "sw_sandgrass4", "sw_slate01", "sw_stairs1",
        "sw_stones", "sw_stonesgrass", "sw_traingravelB1", "sw_woodslat01", "swimpoolbtm1_128",
        "Tar_1line256HVtodirt", "tardor9", "tarmacplain_bank", "tarmacplain2_bank", "tarp_law",
        "tenniscourt1_256", "tilered", "trail_wall1", "Upt_Conc floorClean", "ven_house4",
        "venturas_fwend", "vgndwntwnrf1_256", "vgs_rockbot1a", "vgs_rockmid1a", "vgs_shopwall01_128",
        "vgspawnroof02_128", "wallwashv128", "Was_scrpyd_baler_floor", "Was_scrpyd_carhood", "Was_scrpyd_fence_wd_stain",
        "Was_scrpyd_floor_hangar", "Was_scrpyd_ground_engblox", "Was_scrpyd_ground_mud_cnr", "Was_scrpyd_ground_mud_edge", "Was_scrpyd_ground_mudcorner",
        "Was_scrpyd_ground_muddark", "Was_scrpyd_ground_muddier", "Was_scrpyd_ground_mudedge", "Was_scrpyd_shredder_side", "Was_scrpyd_wall_crgated",
        "Was_side", "whitewall256", "woodroof01_128", "ws_airpt_concrete", "ws_alley_conc1",
        "ws_alley_conc3", "ws_altz_wall7_top_burn", "ws_altz_wall7burn", "ws_altz_wall8_bot", "ws_asphalt",
        "ws_asphalt2", "ws_baseballdirt", "ws_bridgepavement2", "ws_cargoshipdoor", "ws_carparknew1",
        "ws_carparknew2", "ws_carparknew2a", "ws_carskidmarks", "ws_cityhall9", "ws_coppersheet",
        "ws_corr_1_tan", "ws_corr_2_plain", "ws_corr_metal1", "ws_corr_metal2", "ws_corr_metal3",
        "ws_corr_plastic", "ws_corrugated1", "ws_corrugated2", "ws_corrugated3", "ws_crashbarrier",
        "ws_decking1", "ws_drysand", "rocktb128", "ws_drysand2grass", "ws_floortiles2",
        "ws_floortiles4", "ws_football_lines2", "ws_nicepave", "ws_patchygravel", "ws_patio1",
        "ws_rooftarmac1", "ws_rooftarmac2", "ws_rotten_concrete1", "ws_rubble1b", "ws_runwaytarmac",
        "ws_shipmetal1", "ws_skidmarks", "ws_slatetiles", "ws_stationfloor", "ws_sub_pen_conc2",
        "ws_tantiles1btm", "ws_traingravel", "ws_trans_concr", "ws_vic_wood1", "ws_wetdryblendsand",
        "ws_wetsand", "ws_whiteplaster_top", "ws_woodyhedge", "yardgrass1",
    },
    { -- tex14
        "2laneverge", "alleygroundb256", "alleys_sfe", "bathtile01_int", "Bow_Abattoir_Conc2LOD",
        "Bow_church_dirtLOD", "cabin5", "CE_4laneverge", "CE_groundTP02", "CE_pizzaLOD",
        "CE_roadverge", "chatshade02_law", "chevron64HVa", "chtown5_sf", "chtown7_sf",
        "chtown9_sf", "comptroof1LOD", "comptroof3", "comptwall4LOD", "concretebigb256",
        "concretebigb256128", "concretemankyLOD", "crazypave", "cunt_botrock", "cunt_toprock",
        "cuntbrncliffbtmbmp", "cuntbrnclifftop", "cunte_roadwideside", "cunte_traintraxX2", "cuntetownroad1LOD",
        "cuntetownroad2LOD", "curbyell_64H", "cw2_mountdirt2grassLOD", "cw2_mountdirtLOD", "des_dirt1GrassLOD",
        "des_dirt1LOD", "des_dirt2 trackl", "des_dirt2blend", "des_dirt2grassLOD", "des_dirt2LOD",
        "des_dirt2trackLOD", "desertgravelgrass256LOD", "desertgryard256grs2LOD", "desertgryard256LOD", "desertstones256LOD",
        "desgrassbrnLOD", "desgreengrassLOD", "desgreengrassmixLOD", "desmudLOD", "desmudtrail2LOD",
        "dirtblendlitLOD", "dirtgaz64b", "dirttracksgrass256LOD", "forestfloor256LOD", "forestfloor256mudblend",
        "forestfloorblendb", "forestfloorblendded", "forestfloorgrassLOD", "fourlanefreeway", "gm_LAcarpark2",
        "grass4dirtybLOD", "grassbrn2rockbrnGLOD", "grassdead1blndLOD", "grassdead1LOD", "grassdeadbrn256",
        "grassgrnbrn256LOD", "greyground_lod", "gridchev_64HV", "hospunder_law", "indund_64",
        "metpat64", "monobloc_16", "newgrnd1brn_128LOD", "pavebsand256grassblended_LOD", "pierroof01_law",
        "rocktbrn128blLOD", "rooftiles1", "sanairtex3", "shingles2", "shingles3",
        "sl_cparkbarrier1", "stonesteps1", "studioroof", "sw_block07R_LOD", "sw_block09R_LOD",
        "sw_cropsLOD", "sw_dirt01LOD", "sw_farmroad01LOD", "sw_grass01aLOD", "sw_grass01LOD",
        "sw_grassB01LOD", "sw_med1R_LOD", "sw_newcorrugLOD", "sw_rockgrass1LOD", "sw_rockgrassB1LOD",
        "sw_rockgrassB2LOD", "sw_sandgrassLOD", "sw_sandLOD", "sw_stonesgrassLOD", "sw_stonesLOD",
        "Tar_1line256HV_LOD", "Tar_1lineblenddrt_LOD", "Tar_2line128", "Tar_blenddrtwhiteline", "Tar_LeftRight_LOD",
        "tw@t_wall1", "ws_drain_small", "ws_roof_lod", "ws_rooftarmac1LOD", "sidewgrass_fuked",
        "sidewgrass5", "sidewgrass2", "sidewgrass3", "sidewgrass1", "Grass_concpath2",
        "trainground3", "trainground1", "grassdry_path_128HV", "yardgrass2", "grasspave256",
        "grasspatch_64HV", "sidewgrass4", "backalley1_LAe", "stoneclad1", "dryhedge_128",
        "ws_rottenwall", "craproad3_LAe", "craproad7_LAe7", "craproad2_LAe", "craproad1_LAe",
        "craproad6_LAe", "pavemiddirt_law", "scumtiles3_LAe", "LAroad_centre1", "starpave_lawblend",
        "starpaveb_law", "starpave_law", "sidewalk4_LAe", "Newpavement", "golf_heavygrass",
        "sf_tramline2", "dt_road2grasstype4", "golf_fairway2", "golf_greengrass", "golf_fairway1",
        "golf_gravelpath", "dirty256", "rock_country128blnd", "golf_grassrock", "ws_carpark1",
        "ws_carpark2", "mudyforest256", "macpath_LAe", "grasslong256", "concretebig4256",
    },
    { -- tex15
        "hedgealphad1",
    },
    { -- tex16
        "tyre64a",
    },
    { -- tex17
        "vehicletyres128",
    },
    { -- tex18
        "kbtree4_test",
    },
    { -- tex19
        "pinelo128",
    },
    { -- tex20
        "sm_redwood_branch",
    },
    { -- tex21
        "tree19Mi",
    },
    { -- tex22
        "trunk3", "veg_bevtreebase",
    },
}

DyomSnow = {}
local active = {}
local mission,preview
local requested

local function release()
    for i,item in ipairs(active) do
        for j=1,item.applied do
            engineRemoveShaderFromWorldTexture(item.shader,groups[i][j])
        end
        if item.shader then destroyElement(item.shader) end
        if item.texture then destroyElement(item.texture) end
    end
    active={}
end

local function install()
    for i,names in ipairs(groups) do
        local item={applied=0}
        active[i]=item
        item.texture=dxCreateTexture("client/snow/tex"..i..".png")
        if not item.texture then return false end
        -- Keep player skins, cars and weapons independent of the map season.
        item.shader=dxCreateShader("client/snow/snow.fx",0,0,false,"world,object")
        if not item.shader or not dxSetShaderValue(item.shader,"gTexture",item.texture) then return false end
        for j,name in ipairs(names) do
            if not engineApplyShaderToWorldTexture(item.shader,name) then return false end
            item.applied=j
        end
    end
    return true
end

-- A lobby is cleared immediately before a mission starts. Resolve both events
-- together before drawing so the same textures survive the handoff and retries.
local function update()
    local enabled=mission
    if enabled==nil then
        enabled=DyomCoop.snowMode()
        if preview and not DyomCoop.roster() then
            enabled=DyomOptions.snowEnabled(preview,enabled)
        end
    end
    if enabled==requested then return end
    requested=enabled
    if not enabled then
        release()
    elseif not install() then
        release()
        outputChatBox("[DYOM] Snow Mode: could not load winter textures. Using the original map.",255,165,90)
    end
end

function DyomSnow.preview(mode)
    preview=mode
end

addEventHandler("dyom:started",resourceRoot,function(host,members,name,snow)
    mission=snow==true
end)
addEventHandler("dyom:ended",resourceRoot,function() mission=nil end)
addEventHandler("onClientPreRender",root,update)
addEventHandler("onClientResourceStop",resourceRoot,release)
