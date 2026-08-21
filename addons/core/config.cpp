#include "script_version.hpp"

class CfgPatches
{
  class rt_core
  {
    name = "Recovery Team (Core)";
    author = "Muppet1856";
    requiredVersion = 2.06;
    requiredAddons[] = {"A3_Modules_F"};
    units[] = {"RT_Module_CallRecovery"};
    weapons[] = {};
    version = "1.9.10";
    versionAr[] = {MAJOR, MINOR, PATCHLVL};
  };
};

class CfgFunctions
{
  class RT
  {
    tag = "RT";
    class core
    {
      file = "\rt\addons\core\functions";
      class registerSettings { preInit = 1; };
      class init { postInit = 1; };
      class addWreckAction {};
      class deployRequestSmoke {};
      class extinguishWreckVisuals {};
      class tagWreck {};
      class startRecovery {};
      class processQueue {};
      class recoverWreck {};
      class recoverTeamByRope {};
      class nativePrecisionHover {};
      class spawnHelo {};
      class cleanup {};
      class tryFastRope {};
      class keybindCall {};
      class moduleCallRecovery {};
      class notify {};
    };
  };
};

class CfgFactionClasses
{
  class RT_Modules
  {
    displayName = "Recovery Team";
    priority = 2;
    side = 7;
  };
};

class CfgEditorCategories
{
  class RT_Editor
  {
    displayName = "Recovery Team";
  };
};

class CfgEditorSubcategories
{
  class RT_Editor_Modules
  {
    displayName = "Modules";
  };
};

class CfgVehicles
{
  class Module_F
  {
    class ModuleDescription;
  };

  class RT_Module_CallRecovery: Module_F
  {
    scope = 2;
    scopeCurator = 2;
    displayName = "Call Recovery (Nearest Wreck)";
    icon = "\A3\ui_f\data\map\markers\military\pickup_CA.paa";
    category = "RT_Editor";
    subCategory = "RT_Editor_Modules";
    faction = "RT_Modules";
    function = "RT_fnc_moduleCallRecovery";
    functionPriority = 1;
    isGlobal = 1;
    isTriggerActivated = 0;
    isDisposable = 1;
    curatorCanAttach = 1;

    class Arguments
    {
      class Radius
      {
        displayName = "Search Radius";
        description = "Meters to search for a destroyed vehicle near the module position.";
        typeName = "NUMBER";
        defaultValue = 50;
      };
    };
    class ModuleDescription: ModuleDescription
    {
      description = "Requests recovery for the nearest destroyed vehicle within the given radius.";
    };
  };
};
