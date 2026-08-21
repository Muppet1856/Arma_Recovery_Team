/*
  RT_fnc_debugLog
  Writes detailed Recovery Team telemetry only when globally enabled.

  Critical errors and recovery aborts intentionally use diag_log directly and
  remain visible regardless of RT_DEBUG_LOGGING.
*/
params [["_message", "", [""]]];

if (!(missionNamespace getVariable ["RT_DEBUG_LOGGING", false])) exitWith { false };

diag_log _message;
true
