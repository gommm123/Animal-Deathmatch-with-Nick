#include "BuildAnimalCommandlet.h"
#include "AssetRegistry/AssetRegistryModule.h"
#include "AnimalDeathmatch.h"
#include "Data/AnimalSpecies.h"
#include "Data/AnimalTuning.h"
#include "Dom/JsonObject.h"
#include "Engine/SkeletalMesh.h"
#include "InputAction.h"
#include "InputMappingContext.h"
#include "Misc/FileHelper.h"
#include "Misc/PackageName.h"
#include "Misc/Paths.h"
#include "PhysicsEngine/PhysicsAsset.h"
#include "PhysicsEngine/PhysicsConstraintTemplate.h"
#include "PhysicsEngine/SkeletalBodySetup.h"
#include "ReferenceSkeleton.h"
#include "Rendering/SkeletalMeshLODModel.h"
#include "Rendering/SkeletalMeshModel.h"
#include "Serialization/JsonReader.h"
#include "Serialization/JsonSerializer.h"
#include "Sim/AnimalActions.h"
#include "Sim/JointMotor.h"
#include "UObject/SavePackage.h"

namespace
{
	const TCHAR* GameFolder = TEXT("/Game/AnimalDeathmatch");

	TSharedPtr<FJsonObject> LoadJson(const FString& File)
	{
		FString Text;
		TSharedPtr<FJsonObject> Json;
		const FString Path = FPaths::ProjectDir() / TEXT("SourceAssets/data") / File;
		if (!FFileHelper::LoadFileToString(Text, *Path) || !FJsonSerializer::Deserialize(TJsonReaderFactory<>::Create(Text), Json))
		{
			UE_LOG(LogAnimal, Error, TEXT("Cannot read %s"), *Path);
		}
		return Json;
	}

	/** The asset at this path, made if it is not there yet. */
	template <typename T>
	T* Asset(const FString& Folder, const FString& Name)
	{
		const FString Path = FString(GameFolder) / Folder / Name;
		if (T* Existing = LoadObject<T>(nullptr, *(Path + TEXT(".") + Name), nullptr, LOAD_NoWarn | LOAD_Quiet))
		{
			return Existing;
		}
		UPackage* Package = CreatePackage(*Path);
		T* Made = NewObject<T>(Package, *Name, RF_Public | RF_Standalone);
		FAssetRegistryModule::AssetCreated(Made);
		return Made;
	}

	bool Save(UObject* Object)
	{
		UPackage* Package = Object->GetPackage();
		Package->MarkPackageDirty();
		FSavePackageArgs Args;
		Args.TopLevelFlags = RF_Public | RF_Standalone;
		const FString File = FPackageName::LongPackageNameToFilename(Package->GetName(), FPackageName::GetAssetPackageExtension());
		const bool bOk = UPackage::SavePackage(Package, Object, *File, Args);
		UE_LOG(LogAnimal, Display, TEXT("%s %s"), bOk ? TEXT("Saved") : TEXT("COULD NOT SAVE"), *Package->GetName());
		return bOk;
	}

	FVector Vec(const FJsonObject& J, const TCHAR* Key)
	{
		const TArray<TSharedPtr<FJsonValue>>& A = J.GetArrayField(Key);
		return FVector(A[0]->AsNumber(), A[1]->AsNumber(), A[2]->AsNumber());
	}

	float Num(const FJsonObject& J, const TCHAR* Key) { return J.GetNumberField(Key); }

	template <typename TEnum>
	TEnum Named(const FString& Text)
	{
		const int64 Value = StaticEnum<TEnum>()->GetValueByNameString(Text);
		checkf(Value != INDEX_NONE, TEXT("Unknown word in the animal data: %s"), *Text);
		return static_cast<TEnum>(Value);
	}
}

int32 UBuildAnimalCommandlet::Main(const FString& Params)
{
	FString Animal = TEXT("bear");
	FString MeshPath;
	FParse::Value(*Params, TEXT("animal="), Animal);
	FParse::Value(*Params, TEXT("mesh="), MeshPath);
	const TSharedPtr<FJsonObject> Json = LoadJson(Animal + TEXT(".json"));
	if (!Json)
	{
		return 1;
	}
	const FString Name = Animal.Left(1).ToUpper() + Animal.Mid(1);
	UAnimalSpecies* Species = Asset<UAnimalSpecies>(TEXT("Data"), TEXT("DA_") + Name);
	if (!MeshPath.IsEmpty())
	{
		Species->Mesh = LoadObject<USkeletalMesh>(nullptr, *MeshPath);
	}
	if (!Species->Mesh)
	{
		UE_LOG(LogAnimal, Error, TEXT("No skeletal mesh; pass -mesh="));
		return 1;
	}
	if (!ReadSpecies(*Json, *Species) || !FitToMesh(*Species) || (FitFlesh(*Species), false) || !BuildPhysics(*Species, Name) || !Save(Species) || (FParse::Param(*Params, TEXT("input")) && !BuildInput()))
	{
		return 1;
	}
	// Tuning is hand-edited in the editor, so it is only filled in when missing or asked for.
	if ((FParse::Param(*Params, TEXT("resettuning")) || !FPackageName::DoesPackageExist(FString(GameFolder) / TEXT("Data/DA_Tuning"))) && !BuildTuning())
	{
		return 1;
	}
	UE_LOG(LogAnimal, Display, TEXT("%s: %d bodies, %.1f kg"), *Name, Species->Parts.Num(), Species->TotalMass());
	return 0;
}

bool UBuildAnimalCommandlet::ReadSpecies(const FJsonObject& Json, UAnimalSpecies& S) const
{
	const FJsonObject& W = *Json.GetObjectField(TEXT("whole_animal"));
	S.Id = *Json.GetStringField(TEXT("id"));
	S.DisplayName = FText::FromString(Json.GetStringField(TEXT("display_name")));
	S.Title = FText::FromString(W.GetStringField(TEXT("title")));
	S.Accent = FLinearColor(FColor::FromHex(W.GetStringField(TEXT("accent"))));
	S.Blurb = W.GetStringField(TEXT("blurb"));
	S.Traits.Reset();
	for (const TSharedPtr<FJsonValue>& T : W.GetArrayField(TEXT("traits")))
	{
		S.Traits.Add(T->AsString());
	}
	S.Stats.Reset();
	for (const auto& Pair : W.GetObjectField(TEXT("stats"))->Values)
	{
		S.Stats.Add(FString(*Pair.Key), Pair.Value->AsNumber());
	}
	S.RearUp = Num(W, TEXT("rear_up_deg"));
	S.LeanDown = Num(W, TEXT("lean_down_deg"));
	S.RightingTorque = Num(W, TEXT("righting_torque"));
	S.Stability = Num(W, TEXT("stability"));
	S.GaitHz = Num(W, TEXT("gait_hz"));
	S.HipSwing = Num(W, TEXT("hip_swing_deg"));
	S.KneeLift = Num(W, TEXT("knee_lift_deg"));
	S.ShoulderSwing = Num(W, TEXT("shoulder_swing_deg"));
	S.ElbowLift = Num(W, TEXT("elbow_lift_deg"));
	S.WalkSpeedScale = Num(W, TEXT("walk_speed_scale"));
	S.FrontCarry = Num(W, TEXT("front_carry"));
	S.LeapSpeed = Num(W, TEXT("leap_speed"));
	S.LeapAngle = Num(W, TEXT("leap_angle_deg"));
	S.LeapChargeTime = Num(W, TEXT("leap_charge_time"));
	S.bLeapReach = W.GetBoolField(TEXT("leap_reach"));
	S.BitePower = Num(W, TEXT("bite_power"));
	S.JawGrip = Num(W, TEXT("jaw_grip"));
	S.JawHoldTime = Num(W, TEXT("jaw_hold_time"));
	S.JawForce = Num(W, TEXT("jaw_force"));
	S.CrushPower = Num(W, TEXT("crush_power"));
	S.RollPower = Num(W, TEXT("roll_power"));
	const TArray<TSharedPtr<FJsonValue>>& Mouth = W.GetArrayField(TEXT("mouth"));
	S.Mouth = FVector(Mouth[0]->AsNumber(), 0, -Mouth[1]->AsNumber()); // Written as a side view, y down.
	S.MouthRadius = Num(W, TEXT("mouth_radius"));
	S.MouthLength = Num(W, TEXT("mouth_length"));
	S.PawGrip = Num(W, TEXT("paw_grip"));
	S.ClawPower = Num(W, TEXT("claw_power"));
	S.BluntPower = Num(W, TEXT("blunt_power"));
	S.FracturePower = Num(W, TEXT("fracture_power"));
	S.OverhandBonus = Num(W, TEXT("overhand_bonus"));
	S.Blood = Num(W, TEXT("blood"));
	S.Skull = Num(W, TEXT("skull"));

	S.Sprawl = S.Weave = S.KickPower = S.HopLift = S.TailStand = S.Footwork = S.ClawHook = S.Charge = S.HeadSwing = S.SolidJaw = S.Hock = S.LegKick = S.Beak = S.Wings = 0.f;
	S.BleedPower = S.TurnPace = 1.f;
	S.KickDrive = 260.f;
	const TSharedPtr<FJsonObject> Changes = LoadJson(TEXT("unreal_changes.json"));
	const TSharedPtr<FJsonObject>* Mine = nullptr;
	if (Changes && Changes->TryGetObjectField(S.Id.ToString(), Mine))
	{
		for (const auto& Pair : (*Mine)->Values)
		{
			const FFloatProperty* Property = FindFProperty<FFloatProperty>(UAnimalSpecies::StaticClass(), *FString(*Pair.Key));
			checkf(Property, TEXT("unreal_changes.json: no such number: %s"), *FString(*Pair.Key));
			Property->SetPropertyValue_InContainer(&S, Pair.Value->AsNumber());
			UE_LOG(LogAnimal, Display, TEXT("  changed for Unreal: %s = %.2f"), *FString(*Pair.Key), Pair.Value->AsNumber());
		}
	}

	S.Parts.Reset();
	for (const TSharedPtr<FJsonValue>& Value : Json.GetArrayField(TEXT("bodies")))
	{
		const FJsonObject& B = *Value->AsObject();
		FAnimalPart& P = S.Parts.AddDefaulted_GetRef();
		P.Bone = *B.GetStringField(TEXT("bone"));
		P.Parent = *B.GetStringField(TEXT("parent"));
		P.Label = B.GetStringField(TEXT("label"));
		P.Group = Named<EAnimalGroup>(B.GetStringField(TEXT("group")));
		const FString Side = B.GetStringField(TEXT("side"));
		P.Side = Side == TEXT("l") ? EAnimalSide::Left : Side == TEXT("r") ? EAnimalSide::Right : EAnimalSide::Middle;
		P.RestLocation = Vec(B, TEXT("world_at_rest"));
		P.RestPitch = Num(B, TEXT("world_pitch_at_rest"));
		P.MeshPitchOffset = P.Group == EAnimalGroup::Jaw ? -Num(Json, TEXT("jaw_gape_in_mesh_deg")) : 0.f;
		P.Mass = Num(B, TEXT("mass"));
		P.CenterOfMass = Vec(B, TEXT("center_of_mass"));
		P.Inertia = Num(B, TEXT("inertia_kg_cm2"));
		P.Friction = Num(B, TEXT("friction"));
		for (const TSharedPtr<FJsonValue>& C : B.GetArrayField(TEXT("capsules")))
		{
			const FJsonObject& J = *C->AsObject();
			FAnimalShape& Shape = P.Shapes.AddDefaulted_GetRef();
			Shape.Tag = Named<EAnimalShapeTag>(J.GetStringField(TEXT("tag")));
			Shape.From = Vec(J, TEXT("from"));
			Shape.To = Vec(J, TEXT("to"));
			Shape.Radius = Num(J, TEXT("radius"));
		}
		const FJsonObject& Joint = *B.GetObjectField(TEXT("joint"));
		if (Joint.HasField(TEXT("max_torque")))
		{
			P.PitchMin = Num(Joint, TEXT("pitch_min"));
			P.PitchMax = Num(Joint, TEXT("pitch_max"));
			P.YawHalfRange = Num(Joint, TEXT("yaw_half_range"));
			P.RollHalfRange = Num(Joint, TEXT("roll_half_range"));
			P.MaxTorque = Num(Joint, TEXT("max_torque"));
			P.MaxSpeed = Num(Joint, TEXT("max_speed_deg_s"));
			if (S.Sprawl > 0.f && P.Group == EAnimalGroup::Leg && P.RollHalfRange <= 0.f && !P.Bone.ToString().StartsWith(TEXT("shin")))
			{
				P.RollHalfRange = S.Sprawl + 8.f; // Hips that can swing outward.
			}
		}
		const FJsonObject& Combat = *B.GetObjectField(TEXT("combat"));
		P.Weapon = Num(Combat, TEXT("weapon"));
		P.BoneStrength = Num(Combat, TEXT("bone_strength"));
		P.Toughness = Num(Combat, TEXT("toughness"));
		P.bVital = Combat.GetBoolField(TEXT("vital"));
		for (const TSharedPtr<FJsonValue>& R : B.GetArrayField(TEXT("regions")))
		{
			const FJsonObject& J = *R->AsObject();
			P.Regions.Add({ FName(*J.GetStringField(TEXT("id"))), J.GetStringField(TEXT("label")), Num(J, TEXT("bone_factor")), J.GetBoolField(TEXT("core")) });
		}
	}
	return S.Parts.Num() > 0;
}

/** Finds which way the mesh faces and where each part's frame sits in its bone. */
bool UBuildAnimalCommandlet::FitToMesh(UAnimalSpecies& Species) const
{
	const FReferenceSkeleton& Skeleton = Species.Mesh->GetRefSkeleton();
	TArray<FTransform> Bones = Skeleton.GetRefBonePose();
	for (int32 i = 1; i < Bones.Num(); ++i)
	{
		Bones[i] = Bones[i] * Bones[Skeleton.GetParentIndex(i)];
	}
	const int32 Hips = Skeleton.FindBoneIndex(Species.Parts[0].Bone);
	const int32 Skull = Skeleton.FindBoneIndex(TEXT("head"));
	if (Hips == INDEX_NONE || Skull == INDEX_NONE)
	{
		UE_LOG(LogAnimal, Error, TEXT("The mesh has no %s or head bone"), *Species.Parts[0].Bone.ToString());
		return false;
	}
	const FVector Nose = Bones[Skull].GetLocation() - Bones[Hips].GetLocation();
	Species.MeshYaw = FMath::RoundToFloat(FMath::RadiansToDegrees(FMath::Atan2(Nose.Y, Nose.X)) / 90.0) * 90.f;
	const FTransform AnimalToMesh(FRotator(0, Species.MeshYaw, 0));
	double Worst = 0.0;
	for (FAnimalPart& P : Species.Parts)
	{
		const int32 Bone = Skeleton.FindBoneIndex(P.Bone);
		if (Bone == INDEX_NONE)
		{
			UE_LOG(LogAnimal, Error, TEXT("The mesh has no bone %s"), *P.Bone.ToString());
			return false;
		}
		const FTransform Part = FTransform(FRotator(P.RestPitch + P.MeshPitchOffset, 0, 0), P.RestLocation) * AnimalToMesh;
		Worst = FMath::Max(Worst, FVector::Dist(Part.GetLocation(), Bones[Bone].GetLocation()));
		P.PartInBone = Part.GetRelativeTransform(Bones[Bone]);
		P.PartInBone.SetScale3D(FVector::OneVector);
		UE_LOG(LogAnimal, Display, TEXT("  %-12s bone at %s, off by %.2f cm, scale %s"), *P.Bone.ToString(), *Bones[Bone].GetLocation().ToCompactString(), FVector::Dist(Part.GetLocation(), Bones[Bone].GetLocation()), *Bones[Bone].GetScale3D().ToCompactString());
	}
	Species.Ends.Reset();
	for (const FAnimalPart& P : Species.Parts)
	{
		if (P.Shapes.Num() < 2 || (P.Group != EAnimalGroup::Arm && P.Group != EAnimalGroup::Leg))
		{
			continue;
		}
		FString Suffix = P.Bone.ToString().Right(2);
		const FName BoneName(*((P.Group == EAnimalGroup::Arm ? TEXT("hand") : TEXT("foot")) + Suffix));
		const int32 Bone = Skeleton.FindBoneIndex(BoneName);
		if (Bone == INDEX_NONE)
		{
			UE_LOG(LogAnimal, Warning, TEXT("No %s bone: that paw will not hang loose when broken"), *BoneName.ToString());
			continue;
		}
		// The same axes as the limb it is on, with the joint at the wrist or ankle.
		FAnimalPart& End = Species.Ends.AddDefaulted_GetRef();
		End.Bone = BoneName;
		End.Parent = P.Bone;
		End.Label = P.Regions.Last().Label;
		End.Group = P.Group;
		End.Side = P.Side;
		End.RestPitch = P.RestPitch;
		End.RestLocation = AnimalToMesh.InverseTransformPosition(Bones[Bone].GetLocation());
		End.PartInBone = (FTransform(FRotator(P.RestPitch, 0, 0), End.RestLocation) * AnimalToMesh).GetRelativeTransform(Bones[Bone]);
		End.PartInBone.SetScale3D(FVector::OneVector);
		const FVector Offset = UAnimalSpecies::RestTransform(P).InverseTransformPosition(End.RestLocation);
		for (int32 i = 1; i < P.Shapes.Num(); ++i)
		{
			FAnimalShape& S = End.Shapes.Add_GetRef(P.Shapes[i]);
			S.From -= Offset;
			S.To -= Offset;
		}
		End.CenterOfMass = (End.Shapes[0].From + End.Shapes[0].To) * 0.5;
		End.Mass = P.Mass * 0.42f; // Light things between the ground and a bear get stretched.
		End.Inertia = End.Mass * 700.f;
		End.Friction = P.Friction;
		End.PitchMin = -38.f; // It gives, so that the sole can lie flat; FEndJoint holds it there.
		End.PitchMax = 38.f;
		UE_LOG(LogAnimal, Display, TEXT("  %-12s hangs from %s at %s"), *BoneName.ToString(), *P.Bone.ToString(), *Offset.ToCompactString());
	}
	UE_LOG(LogAnimal, Display, TEXT("Mesh faces %.0f degrees; bones match the data to %.2f cm"), Species.MeshYaw, Worst);
	return Worst < 1.0;
}

void UBuildAnimalCommandlet::FitFlesh(UAnimalSpecies& Species) const
{
	const FSkeletalMeshModel* Model = Species.Mesh->GetImportedModel();
	const FReferenceSkeleton& Skeleton = Species.Mesh->GetRefSkeleton();
	TArray<FTransform> Bones = Skeleton.GetRefBonePose();
	for (int32 i = 1; i < Bones.Num(); ++i)
	{
		Bones[i] = Bones[i] * Bones[Skeleton.GetParentIndex(i)];
	}
	TArray<int32> PartOf;
	PartOf.Init(INDEX_NONE, Bones.Num());
	const int32 N = Species.Parts.Num();
	TArray<FTransform> ToMesh;
	for (int32 p = 0; p < N; ++p)
	{
		const int32 Bone = Skeleton.FindBoneIndex(Species.Parts[p].Bone);
		PartOf[Bone] = p;
		ToMesh.Add(Species.Parts[p].PartInBone * Bones[Bone]);
		Species.Parts[p].Flesh.Reset();
	}
	for (FAnimalPart& E : Species.Ends)
	{
		PartOf[Skeleton.FindBoneIndex(E.Bone)] = Species.FindPart(E.Parent);
		E.Flesh.Reset();
	}
	struct FSpot { FVector At, Out; float Over; };
	TArray<TArray<FSpot>> Skin;
	Skin.SetNum(N);
	const FSkelMeshSection& Section = Model->LODModels[0].Sections[0]; // The skin; teeth and claws are meant to go in.
	auto Over = [&](const FVector& At)
	{
		double Gap = 1e9;
		for (int32 q = 0; q < N; ++q)
		{
			const FVector L = ToMesh[q].InverseTransformPosition(At);
			for (int32 i = 0; i < Species.Parts[q].NumSolid(); ++i)
			{
				const FAnimalShape& S = Species.Parts[q].Solid(i);
				Gap = FMath::Min(Gap, FMath::PointDistToSegment(L, S.From, S.To) - S.Radius);
			}
		}
		return float(Gap) + (At.Z < 11.0 ? 3.f : 0.f); // Closer round the soles: they stand on something.
	};
	const int32 Step = FMath::Max(1, Section.SoftVertices.Num() / 24000);
	for (int32 v = 0; v < Section.SoftVertices.Num(); v += Step)
	{
		const FSoftSkinVertex& V = Section.SoftVertices[v];
		int32 Best = 0;
		for (int32 i = 1; i < MAX_TOTAL_INFLUENCES; ++i)
		{
			Best = V.InfluenceWeights[i] > V.InfluenceWeights[Best] ? i : Best;
		}
		const int32 p = PartOf[Section.BoneMap[V.InfluenceBones[Best]]];
		if (p != INDEX_NONE)
		{
			const FVector At(V.Position);
			Skin[p].Add({ At, FVector(V.TangentZ.X, V.TangentZ.Y, V.TangentZ.Z).GetSafeNormal(), Over(At) });
		}
	}
	for (int32 p = 0; p < N; ++p)
	{
		FAnimalPart& Part = Species.Parts[p];
		if (Part.Group == EAnimalGroup::Jaw && Species.SolidJaw <= 0.f)
		{
			continue; // Its job is to go into things.
		}
		// Fur is longer than this; a mane is a great deal longer, and nobody's teeth stop at hair.
		const bool bMane = Species.ClawHook > 0.f && (Part.Group == EAnimalGroup::Neck || Part.Group == EAnimalGroup::Head || Part.Bone == TEXT("chest"));
		const float Enough = bMane ? 19.f : 6.f;
		float Before = 0.f;
		for (const FSpot& S : Skin[p]) { Before = FMath::Max(Before, S.Over); }
		for (int32 Tries = 0; Tries < 60 && Part.Flesh.Num() < 8; ++Tries)
		{
			FSpot* Worst = nullptr;
			for (FSpot& S : Skin[p])
			{
				if (S.Over > Enough && (!Worst || S.Over > Worst->Over)) { Worst = &S; }
			}
			if (!Worst)
			{
				break;
			}
			// The biggest ball that touches the skin here from inside without coming out elsewhere.
			float Radius = 0.f;
			FVector Centre;
			for (const float R : { 28.f, 22.f, 17.f, 13.f, 10.f, 7.5f, 5.5f })
			{
				const FVector C = Worst->At - Worst->Out * (R + 0.5f);
				if (C.Z - R < 1.0) // Never lower than the soles.
				{
					continue;
				}
				double Room = 1e9;
				for (const FSpot& S : Skin[p]) { Room = FMath::Min(Room, FVector::Dist(S.At, C)); }
				if (Room > R - 2.f)
				{
					Radius = R;
					Centre = C;
					break;
				}
			}
			if (Radius == 0.f)
			{
				Worst->Over = 0.f; // An ear, a fold: nothing fits in there.
				continue;
			}
			auto Put = [&](const FVector& Local)
			{
				FAnimalShape S;
				S.From = Local - FVector(0.5, 0, 0);
				S.To = Local + FVector(0.5, 0, 0);
				S.Radius = Radius;
				if (Part.Shapes.Num() > 1 && (Part.Group == EAnimalGroup::Arm || Part.Group == EAnimalGroup::Leg))
				{
					const int32 e = Species.Ends.IndexOfByPredicate([&Part](const FAnimalPart& E) { return E.Parent == Part.Bone; });
					if (e != INDEX_NONE)
					{
						const FTransform Rest = UAnimalSpecies::RestTransform(Part);
						const FVector Ankle = Rest.InverseTransformPosition(Species.Ends[e].RestLocation);
						const FVector Along = (Part.Shapes[0].To - Part.Shapes[0].From).GetSafeNormal();
						const FVector Below = Rest.InverseTransformVectorNoScale(FVector::DownVector);
						if (((Local - Ankle) | ((Along | Below) < 0.2 ? Along : Below)) > 0.0)
						{
							S.Tag = Part.Shapes[1].Tag; // Part of the paw: goes with it when it hangs.
							FAnimalShape& Same = Species.Ends[e].Flesh.Add_GetRef(S);
							Same.From -= Ankle;
							Same.To -= Ankle;
						}
					}
				}
				Part.Flesh.Add(S);
			};
			const FVector Local = ToMesh[p].InverseTransformPosition(Centre);
			Put(Local);
			if (Part.Side == EAnimalSide::Middle && FMath::Abs(Local.Y) > Radius * 0.3f)
			{
				Put(FVector(Local.X, -Local.Y, Local.Z));
			}
			for (FSpot& S : Skin[p])
			{
				if (S.Over > 0.f) { S.Over = FMath::Min(S.Over, Over(S.At)); }
			}
		}
		float After = 0.f;
		for (const FSpot& S : Skin[p]) { After = FMath::Max(After, S.Over); }
		UE_LOG(LogAnimal, Display, TEXT("  %-12s skin stuck out %.0f cm, now %.0f with %d more shapes"), *Part.Bone.ToString(), Before, After, Part.Flesh.Num());
	}
}

bool UBuildAnimalCommandlet::BuildPhysics(UAnimalSpecies& Species, const FString& Name) const
{
	UPhysicsAsset* Physics = Asset<UPhysicsAsset>(TEXT("Physics"), TEXT("PHYS_") + Name);
	Physics->SkeletalBodySetups.Reset();
	Physics->ConstraintSetup.Reset();
	Physics->CollisionDisableTable.Reset();
	Physics->SetPreviewMesh(Species.Mesh, false);
	TArray<FAnimalPart> All = Species.Parts;
	All.Append(Species.Ends);
	for (const FAnimalPart& P : All)
	{
		USkeletalBodySetup* Body = NewObject<USkeletalBodySetup>(Physics, NAME_None, RF_Transactional);
		Body->BoneName = P.Bone;
		Body->CollisionTraceFlag = CTF_UseSimpleAsComplex;
		Body->bConsiderForBounds = true;
		for (int32 i = 0; i < P.NumSolid(); ++i)
		{
			const FAnimalShape& S = P.Solid(i);
			const FVector From = P.PartInBone.TransformPosition(S.From);
			const FVector To = P.PartInBone.TransformPosition(S.To);
			FKSphylElem& Capsule = Body->AggGeom.SphylElems.Emplace_GetRef(S.Radius, FVector::Dist(From, To));
			Capsule.Center = (From + To) * 0.5;
			Capsule.Rotation = FQuat::FindBetweenNormals(FVector::UpVector, (To - From).GetSafeNormal(UE_SMALL_NUMBER, FVector::UpVector)).Rotator();
			Capsule.SetName(*StaticEnum<EAnimalShapeTag>()->GetNameStringByValue(static_cast<int64>(S.Tag)));
		}
		Body->DefaultInstance.SetMassOverride(P.Mass, true);
		Body->DefaultInstance.LinearDamping = 0.05f;
		Body->DefaultInstance.AngularDamping = 0.5f;
		Body->DefaultInstance.bUseCCD = P.Group == EAnimalGroup::Arm || P.Group == EAnimalGroup::Tail;
		Physics->SkeletalBodySetups.Add(Body);
	}
	Physics->UpdateBodySetupIndexMap();
	Physics->UpdateBoundsBodiesArray();
	for (int32 a = 0; a < All.Num(); ++a)
	{
		for (int32 b = a + 1; b < All.Num(); ++b)
		{
			// Neighbours share a joint, and a spare paw sits inside its limb. Everything else is
			// solid to everything else; FFightSim allows for what already overlaps at rest.
			if (b >= Species.Parts.Num() || All[a].Parent == All[b].Bone || All[b].Parent == All[a].Bone)
			{
				Physics->DisableCollision(a, b);
			}
		}
	}
	for (const FAnimalPart& P : All)
	{
		const int32 ParentIndex = Species.FindPart(P.Parent);
		if (ParentIndex == INDEX_NONE)
		{
			continue;
		}
		const FAnimalPart& Up = Species.Parts[ParentIndex];
		UPhysicsConstraintTemplate* Joint = NewObject<UPhysicsConstraintTemplate>(Physics, NAME_None, RF_Transactional);
		FConstraintInstance& C = Joint->DefaultInstance;
		C.JointName = P.Bone;
		C.ConstraintBone1 = P.Bone;
		C.ConstraintBone2 = Up.Bone;
		const FTransform Rest = UAnimalSpecies::RestTransform(P).GetRelativeTransform(UAnimalSpecies::RestTransform(Up));
		const float Middle = -FMath::DegreesToRadians(P.PitchMin + P.PitchMax) * 0.5f;
		C.SetRefFrame(EConstraintFrame::Frame1, FTransform(FJointMotor::ChildFrame()) * P.PartInBone);
		C.SetRefFrame(EConstraintFrame::Frame2, FTransform(FJointMotor::ParentFrame(Rest.GetRotation(), Middle), Rest.GetLocation()) * Up.PartInBone);
		C.SetLinearLimits(LCM_Locked, LCM_Locked, LCM_Locked, 0.f);
		C.SetAngularTwistLimit(P.PitchMax > P.PitchMin ? ACM_Limited : ACM_Locked, (P.PitchMax - P.PitchMin) * 0.5f);
		C.SetAngularSwing1Limit(P.YawHalfRange > 0.f ? ACM_Limited : ACM_Locked, P.YawHalfRange);
		C.SetAngularSwing2Limit(P.RollHalfRange > 0.f ? ACM_Limited : ACM_Locked, P.RollHalfRange);
		C.ProfileInstance.ConeLimit.bSoftConstraint = false;
		C.ProfileInstance.TwistLimit.bSoftConstraint = false;
		C.SetDisableCollision(true);
		C.SetAngularDriveMode(EAngularDriveMode::TwistAndSwing);
		C.SetAngularVelocityDriveTwistAndSwing(true, true);
		C.SetAngularDriveParams(0.f, P.MaxTorque * 8.f, P.MaxTorque);
		Joint->SetDefaultProfile(C);
		Physics->ConstraintSetup.Add(Joint);
	}
	Species.Physics = Physics;
	Species.Mesh->SetPhysicsAsset(Physics);
	return Save(Physics) && Save(Species.Mesh);
}

bool UBuildAnimalCommandlet::BuildTuning() const
{
	const TSharedPtr<FJsonObject> Json = LoadJson(TEXT("game_numbers.json"));
	if (!Json)
	{
		return false;
	}
	UAnimalTuningAsset* Tuning = Asset<UAnimalTuningAsset>(TEXT("Data"), TEXT("DA_Tuning"));
	int32 Set = 0;
	for (const auto& Pair : Json->GetObjectField(TEXT("tuning"))->Values)
	{
		const FString Key = FString(*Pair.Key).Replace(TEXT("_"), TEXT("")); // Property names ignore case.
		if (const FFloatProperty* Property = FindFProperty<FFloatProperty>(FAnimalTuning::StaticStruct(), *Key))
		{
			Property->SetPropertyValue_InContainer(&Tuning->Values, Pair.Value->AsNumber());
			++Set;
		}
	}
	UE_LOG(LogAnimal, Display, TEXT("Tuning: %d values"), Set);
	return Save(Tuning);
}

bool UBuildAnimalCommandlet::BuildInput() const
{
	UInputMappingContext* Contexts[3] = {
		Asset<UInputMappingContext>(TEXT("Input"), TEXT("IMC_Solo")),
		Asset<UInputMappingContext>(TEXT("Input"), TEXT("IMC_SharedPlayer1")),
		Asset<UInputMappingContext>(TEXT("Input"), TEXT("IMC_SharedPlayer2")),
	};
	for (UInputMappingContext* C : Contexts)
	{
		C->UnmapAll();
	}
	bool bOk = true;
	for (int32 i = 0; i < NumAnimalActions; ++i)
	{
		const FAnimalActionInfo& Info = AnimalActionInfo(i);
		UInputAction* Actions[2];
		for (int32 Fighter = 0; Fighter < 2; ++Fighter)
		{
			UInputAction* Action = Asset<UInputAction>(TEXT("Input/Actions"), FString(Fighter == 0 ? TEXT("IA_") : TEXT("IA_P2_")) + Info.Name);
			Action->ValueType = EInputActionValueType::Boolean;
			Action->ActionDescription = FText::FromString(Info.Label);
			bOk &= Save(Action);
			Actions[Fighter] = Action;
		}
		const TCHAR* Keys[3] = { Info.SoloKey, Info.P1Key, Info.P2Key };
		for (int32 k = 0; k < 3; ++k)
		{
			const FKey Key(Keys[k]);
			if (!Key.IsValid())
			{
				UE_LOG(LogAnimal, Error, TEXT("No such key: %s"), Keys[k]);
				bOk = false;
			}
			Contexts[k]->MapKey(Actions[k == 2 ? 1 : 0], Key);
		}
	}
	for (UInputMappingContext* C : Contexts)
	{
		bOk &= Save(C);
	}
	return bOk;
}
