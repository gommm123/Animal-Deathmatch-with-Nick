using UnrealBuildTool;

public class AnimalDeathmatchEditorTarget : TargetRules
{
	public AnimalDeathmatchEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.V8;
		IncludeOrderVersion = EngineIncludeOrderVersion.Unreal5_9;
		ExtraModuleNames.AddRange(new string[] { "AnimalDeathmatch", "AnimalDeathmatchEditor" });
	}
}
