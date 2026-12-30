using UnrealBuildTool;

public class AnimalDeathmatchEditor : ModuleRules
{
	public AnimalDeathmatchEditor(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		bUseUnity = false; // Each file by itself: which files share a unity file depends on what git calls changed, and private names then clash.
		PrivateDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine", "UnrealEd", "PhysicsCore", "Json", "AssetRegistry", "EnhancedInput", "InputCore", "AnimalDeathmatch" });
	}
}
