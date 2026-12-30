using UnrealBuildTool;

public class AnimalDeathmatch : ModuleRules
{
	public AnimalDeathmatch(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		bUseUnity = false; // Each file by itself: which files share a unity file depends on what git calls changed, and private names then clash.
		PublicIncludePaths.Add(ModuleDirectory);
		PublicDependencyModuleNames.AddRange(new string[] { "Core", "CoreUObject", "Engine", "InputCore", "EnhancedInput", "PhysicsCore", "Chaos" });
		PrivateDependencyModuleNames.AddRange(new string[] { "Json", "RenderCore", "RHI", "Slate", "SlateCore", "AudioMixer" });
		if (Target.Platform == UnrealTargetPlatform.Win64)
		{
			PublicSystemLibraries.Add("dxgi.lib"); // The benchmark asks how much graphics memory is in use.
		}
	}
}
