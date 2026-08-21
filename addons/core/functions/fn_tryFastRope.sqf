params [
  ["_heli", objNull, [objNull]],
  ["_team", [], [[], grpNull]],
  ["_ropeHeight", 30, [0]]
];

private _teamUnits = if (_team isEqualType grpNull) then {
  if (isNull _team) then {[]} else {units _team}
} else {
  +_team
};
if (!isServer || {isNull _heli} || {_teamUnits isEqualTo []} || {!RT_ENABLE_FASTROPE}) exitWith { false };

private _safeHeight = ((_ropeHeight max 10) min 32);
private _minimumSafeHeight = ((_safeHeight - 3) max 7);
private _heliVelocity = velocity _heli;
private _horizontalSpeed = sqrt (((_heliVelocity # 0) ^ 2) + ((_heliVelocity # 1) ^ 2));
private _heightATL = (getPosATL _heli) # 2;

// ACE deployAI does not position the aircraft or validate its altitude. Its
// default rope is 34.5 m, so validate around the requested insertion shelf and
// keep several metres of margin below the rope's full reach.
if (
  _heightATL < _minimumSafeHeight ||
  {_heightATL > (_safeHeight + 3)} ||
  {_horizontalSpeed > 4} ||
  {abs (_heliVelocity # 2) > 2}
) exitWith {
  [format [
    "[RT] Fast-rope deployment rejected as unsafe: height=%1m, horizontalSpeed=%2m/s, verticalSpeed=%3m/s.",
    _heightATL,
    _horizontalSpeed,
    _heliVelocity # 2
  ]] call RT_fnc_debugLog;
  false
};

private _deploymentUnits = _teamUnits select {
  alive _x && {vehicle _x isEqualTo _heli}
};
if (_deploymentUnits isEqualTo []) exitWith { false };

private _protectDeployment = {
  params ["_units"];
  {
    _x allowDamage false;
  } forEach _units;

  [_units] spawn {
    params ["_units"];
    private _deadline = diag_tickTime + 120;
    waitUntil {
      uiSleep 0.5;
      (_units findIf {
        alive _x && {((getPosATL _x) # 2) > 3}
      }) < 0 ||
      {diag_tickTime > _deadline}
    };
    {
      if (!isNull _x) then {
        _x allowDamage true;
      };
    } forEach _units;
  };
};

private _used = false;
private _hasACE = isClass (configFile >> "CfgPatches" >> "ace_fastroping");
private _hasACEFunctions =
  !isNil { missionNamespace getVariable "ace_fastroping_fnc_equipFRIES" } &&
  {!isNil { missionNamespace getVariable "ace_fastroping_fnc_deployAI" }};
private _aceMode = getNumber (configOf _heli >> "ace_fastroping_enabled");

if (_hasACE && {_hasACEFunctions} && {_aceMode > 0}) then {
  if (_aceMode isEqualTo 2 && {
    isNull (_heli getVariable ["ace_fastroping_FRIES", objNull])
  }) then {
    [_heli] call (missionNamespace getVariable "ace_fastroping_fnc_equipFRIES");
    private _friesDeadline = diag_tickTime + 3;
    waitUntil {
      uiSleep 0.1;
      !isNull (_heli getVariable ["ace_fastroping_FRIES", objNull]) ||
      {diag_tickTime > _friesDeadline}
    };
  };

  if (_aceMode isNotEqualTo 2 || {
    !isNull (_heli getVariable ["ace_fastroping_FRIES", objNull])
  }) then {
    [_deploymentUnits] call _protectDeployment;
    // Preserve the recovery team group; ACE otherwise moves deployed units to
    // a new group and the recovery state machine loses track of them.
    [_heli, false, false] call (missionNamespace getVariable "ace_fastroping_fnc_deployAI");
    [_heli] spawn {
      params ["_deployedHeli"];
      private _ropeDeadline = diag_tickTime + 10;
      waitUntil {
        uiSleep 0.1;
        (_deployedHeli getVariable ["ace_fastroping_ropeLength", -1]) > 0 ||
        {diag_tickTime >= _ropeDeadline}
      };
      [format [
        "[RT] ACE rope profile active: length=%1m.",
        _deployedHeli getVariable ["ace_fastroping_ropeLength", -1]
      ]] call RT_fnc_debugLog;
    };
    [format [
      "[RT] ACE fast-rope deployment started at %1m ATL for %2 personnel.",
      _heightATL,
      count _deploymentUnits
    ]] call RT_fnc_debugLog;
    _used = true;
  };
};

if (!_used) then {
  private _hasAdvancedRappelling = isClass (configFile >> "CfgPatches" >> "AR_AdvancedRappelling");
  private _hasRappelFunction = !isNil { missionNamespace getVariable "AR_Rappel_All_Cargo" };
  if (_hasAdvancedRappelling && {_hasRappelFunction}) then {
    [_deploymentUnits] call _protectDeployment;
    [_heli, _safeHeight, getPosASL _heli] call (missionNamespace getVariable "AR_Rappel_All_Cargo");
    [format [
      "[RT] Advanced Rappelling deployment started at %1m ATL for %2 personnel.",
      _heightATL,
      count _deploymentUnits
    ]] call RT_fnc_debugLog;
    _used = true;
  };
};

_used
