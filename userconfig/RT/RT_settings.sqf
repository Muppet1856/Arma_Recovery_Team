/*
  Recovery Team dependency-free settings.
  These values are used only when CBA is not loaded.
*/
RT_ENABLE_FASTROPE       = true;
// Keep the recovery helicopter airborne throughout team operations.
RT_ALLOW_LANDING_FALLBACK = false;
// Detailed phase/controller telemetry. Keep false for normal deployment.
RT_DEBUG_LOGGING         = false;
RT_USE_AUTOSCAN          = false;
RT_AUTOSCAN_INTERVAL     = 60;
RT_WRECK_RETENTION       = 900;
// "RESPAWN": depart with and delete the wreck for mission respawn.
// "REPAIR": lower the wreck at the rally, repair it, and drive it home.
// Without the rally marker, every call uses off-map RESPAWN behavior.
RT_RECOVERY_MODE         = "REPAIR";
// Engineers walk back after delivery below this distance. Above it, the
// recovery helicopter collects them from the vehicle's mission origin.
RT_ENGINEER_HELI_PICKUP_DISTANCE = 750;

// ACE deployAI uses 34.5 m ropes by default. A 30 m native-AI recovery hover
// leaves rope margin while keeping the Huron above terrain and canopy. Native
// sling hookup remains on the same shelf.
RT_HOVER_ALT             = 30;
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
RT_BASE_MARKER           = "RT_Helicopter_Rally_Marker";
// Optional. When absent, ready personnel sit beside the rally marker.
RT_READY_ROOM_MARKER     = "RT_Ready_Room_Marker";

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
