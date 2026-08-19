params [
  ["_heli", objNull, [objNull]],
  ["_teamGroup", grpNull, [grpNull]],
  ["_ropeHeight", 18, [0]]
];

if (!isServer || {isNull _heli} || {isNull _teamGroup} || {!RT_ENABLE_FASTROPE}) exitWith { false };

private _used = false;
private _hasACE = isClass (configFile >> "CfgPatches" >> "ace_fastroping");
private _hasACEFunctions =
  !isNil { missionNamespace getVariable "ace_fastroping_fnc_equipFRIES" } &&
  {!isNil { missionNamespace getVariable "ace_fastroping_fnc_deployAI" }};

if (_hasACE && {_hasACEFunctions}) then {
  {
    if (alive _x && {vehicle _x isNotEqualTo _heli}) then {
      _x assignAsCargo _heli;
      _x moveInCargo _heli;
    };
  } forEach units _teamGroup;

  [_heli] call (missionNamespace getVariable "ace_fastroping_fnc_equipFRIES");
  _heli flyInHeightASL [_ropeHeight max 12, _ropeHeight max 12, _ropeHeight max 12];
  (group effectiveCommander _heli) setSpeedMode "LIMITED";
  [_heli] call (missionNamespace getVariable "ace_fastroping_fnc_deployAI");
  _used = true;
};

if (!_used) then {
  private _hasAdvancedRappelling = isClass (configFile >> "CfgPatches" >> "AR_AdvancedRappelling");
  private _hasRappelFunction = !isNil { missionNamespace getVariable "AR_Rappel_All_Cargo" };
  if (_hasAdvancedRappelling && {_hasRappelFunction}) then {
    {
      if (alive _x && {vehicle _x isNotEqualTo _heli}) then {
        _x assignAsCargo _heli;
        _x moveInCargo _heli;
      };
    } forEach units _teamGroup;

    _heli flyInHeightASL [_ropeHeight max 15, _ropeHeight max 15, _ropeHeight max 15];
    (group effectiveCommander _heli) setSpeedMode "LIMITED";
    [_heli, _ropeHeight max 15, getPosASL _heli] call (missionNamespace getVariable "AR_Rappel_All_Cargo");
    _used = true;
  };
};

_used
