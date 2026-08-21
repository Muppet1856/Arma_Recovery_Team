/* Removes client-local destruction emitters attached to the active wreck. */
params [["_wreck", objNull, [objNull]]];

if (isNull _wreck) exitWith { false };
if (isRemoteExecuted && {remoteExecutedOwner isNotEqualTo 2}) exitWith { false };
if ((_wreck getVariable ["RT_recoveryState", ""]) isNotEqualTo "ACTIVE") exitWith { false };

private _radius = ((sizeOf typeOf _wreck) max 8) min 30;
private _effects = (allMissionObjects "#destructioneffects") select {
  (_x distance _wreck) <= _radius
};
private _emitters =
  (allMissionObjects "#particlesource") +
  (allMissionObjects "#lightpoint");
private _deletedEmitters = 0;

{
  private _effect = _x;
  {
    if (
      attachedTo _x isEqualTo _effect ||
      {attachedTo _x isEqualTo _wreck}
    ) then {
      deleteVehicle _x;
      _deletedEmitters = _deletedEmitters + 1;
    };
  } forEach _emitters;
  deleteVehicle _effect;
} forEach _effects;

// Some vehicle configs attach their emitters directly without a destruction-
// effect parent, so remove those as a second pass. Smoke-shell emitters remain
// untouched because they are attached to their projectile, not to the wreck.
{
  if (!isNull _x && {attachedTo _x isEqualTo _wreck}) then {
    deleteVehicle _x;
    _deletedEmitters = _deletedEmitters + 1;
  };
} forEach _emitters;

[format [
  "[RT] Wreck visuals extinguished locally: destructionEffects=%1, emitters=%2, wreck=%3.",
  count _effects,
  _deletedEmitters,
  _wreck
]] call RT_fnc_debugLog;
true
