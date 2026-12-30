using UnrealBuildTool;

public class AnimalDeathmatchTarget : TargetRules
{
	public AnimalDeathmatchTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Game;
		DefaultBuildSettings = BuildSettingsVersion.V8;
		IncludeOrderVersion = EngineIncludeOrderVersion.Unreal5_9;
		ExtraModuleNames.AddRange(new string[] { "AnimalDeathmatch" });
	}
}
