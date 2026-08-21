/*
  Recovery Team dependency-free settings.
  These values are used only when CBA is not loaded.
*/
RT_ENABLE_FASTROPE       = true;
RT_USE_AUTOSCAN          = false;
RT_AUTOSCAN_INTERVAL     = 60;
RT_WRECK_RETENTION       = 900;
// "RESPAWN": depart with and delete the wreck for mission respawn.
// "REPAIR": return the wreck to mrk_recovery_base and repair it automatically.
RT_RECOVERY_MODE         = "RESPAWN";

// Native AI hover command. Keep below 10 so helicopter collision avoidance
// does not force a much higher altitude shelf near the target.
RT_HOVER_ALT             = 9.9;
RT_CRUISE_ALT            = 60;
RT_LIFT_ALT              = 40;
RT_APPROACH_SLOW         = true;

RT_ALLOW_ATTACH_FALLBACK = true;
RT_SLING_DUMMY_CLASS     = "CargoNet_01_box_F";
RT_SMOKE_TYPE            = "SmokeShellBlue";

RT_HELI_CLASS            = "B_Heli_Transport_03_F";
RT_TEAM_CLASS            = "B_engineer_F";
RT_TEAM_SIZE             = 4;
RT_SIDE                  = west;
RT_BASE_MARKER           = "mrk_recovery_base";

RT_AUTO_FACTION          = true;
RT_HELI_CLASS_WEST       = "B_Heli_Transport_03_F";
RT_HELI_CLASS_EAST       = "O_Heli_Transport_04_F";
RT_HELI_CLASS_RESIST     = "I_Heli_Transport_02_F";
RT_HELI_CLASS_CIV        = "C_Heli_Light_01_civil_F";
RT_TEAM_CLASS_WEST       = "B_engineer_F";
RT_TEAM_CLASS_EAST       = "O_engineer_F";
RT_TEAM_CLASS_RESIST     = "I_engineer_F";
RT_TEAM_CLASS_CIV        = "C_man_w_worker_F";

RT_TRANSIT_TIMEOUT       = 600;
RT_LANDING_TIMEOUT       = 120;
RT_RIG_TIMEOUT           = 120;
RT_RTB_TIMEOUT           = 600;
