// How zombies, alphas and humans look: zombie skins, size, color and outlines.

// The voodoo-cursed soul of each class: the item that carries TF2's zombie skin.
static const int g_iSouls[] = { 0, 5617, 5625, 5618, 5620, 5622, 5619, 5624, 5623, 5621 };

static Handle g_hEquipWearable;

void Look_Init()
{
	// CTFPlayer::EquipWearable sits right before RemoveWearable, which SourceMod keeps up to
	// date for its own use. gamedata/zombiemod.txt is the fallback.
	int offset = -1;
	GameData game = new GameData("sm-tf2.games");
	if (game != null)
	{
		offset = game.GetOffset("RemoveWearable");
		if (offset != -1)
		{
			offset--;
		}
		delete game;
	}
	if (offset == -1 && (game = new GameData("zombiemod")) != null)
	{
		offset = game.GetOffset("EquipWearable");
		delete game;
	}
	if (offset == -1)
	{
		LogError("No EquipWearable offset for this version of TF2. Zombies keep their normal skins.");
		return;
	}
	StartPrepSDKCall(SDKCall_Player);
	PrepSDKCall_SetVirtual(offset);
	PrepSDKCall_AddParameter(SDKType_CBaseEntity, SDKPass_Pointer);
	g_hEquipWearable = EndPrepSDKCall();
}

void Look_Apply(int client)
{
	Look_Clear(client);
	if (IsZombie(client))
	{
		if (g_cvZombieLook.BoolValue)
		{
			Look_Zombie(client);
		}
		if (g_Player[client].role == ZMRole_Alpha)
		{
			SetEntityRenderColor(client, 120, 255, 120, 255);
			Look_Resize(client, g_cvAlphaScale.FloatValue);
		}
	}
	Look_Outline(client);
}

void Look_Clear(int client)
{
	int soul = EntRefToEntIndex(g_Player[client].soul);
	g_Player[client].soul = 0;
	if (soul > MaxClients)
	{
		TF2_RemoveWearable(client, soul);
	}
	SetEntProp(client, Prop_Send, "m_bForcedSkin", 0);
	SetEntProp(client, Prop_Send, "m_nForcedSkin", 0);
	SetEntProp(client, Prop_Send, "m_bGlowEnabled", 0);
	SetEntPropFloat(client, Prop_Send, "m_flModelScale", 1.0);
	SetEntityRenderColor(client, 255, 255, 255, 255);
}

static void Look_Zombie(int client)
{
	TFClassType class = TF2_GetPlayerClass(client);
	if (class == TFClass_Unknown || g_hEquipWearable == null)
	{
		return;
	}
	int soul = CreateEntityByName("tf_wearable");
	if (soul == -1)
	{
		return;
	}
	SetEntProp(soul, Prop_Send, "m_iItemDefinitionIndex", g_iSouls[view_as<int>(class)]);
	SetEntProp(soul, Prop_Send, "m_bInitialized", 1);
	SetEntProp(soul, Prop_Send, "m_iEntityQuality", 13);
	SetEntProp(soul, Prop_Send, "m_iEntityLevel", 1);
	DispatchSpawn(soul);
	SetEntProp(soul, Prop_Send, "m_bValidatedAttachedEntity", 1);
	SDKCall(g_hEquipWearable, client, soul);
	g_Player[client].soul = EntIndexToEntRef(soul);
	SetEntProp(client, Prop_Send, "m_bForcedSkin", 1);
	SetEntProp(client, Prop_Send, "m_nForcedSkin", class == TFClass_Spy ? 22 : 4);
}

// A bigger body can get stuck in a wall or under a ceiling. Then it keeps its size.
static void Look_Resize(int client, float scale)
{
	float origin[3], mins[3], maxs[3];
	GetClientAbsOrigin(client, origin);
	GetClientMins(client, mins);
	GetClientMaxs(client, maxs);
	if (scale > 1.0)
	{
		ScaleVector(mins, scale);
		ScaleVector(maxs, scale);
		TR_TraceHullFilter(origin, origin, mins, maxs, MASK_PLAYERSOLID, Trace_NoPlayers);
		if (TR_DidHit())
		{
			return;
		}
	}
	SetEntPropFloat(client, Prop_Send, "m_flModelScale", scale);
}

public bool Trace_NoPlayers(int entity, int mask)
{
	return entity == 0 || entity > MaxClients;
}

// The game draws this outline by itself: nothing to do each frame.
void Look_Outline(int client)
{
	bool show;
	if (g_State == ZMState_Running && IsLivingHuman(client))
	{
		int who = g_cvOutline.IntValue;
		show = who == 2 || (who == 1 && g_Player[client].role == ZMRole_LastHuman);
		if (show && (TF2_IsPlayerInCondition(client, TFCond_Cloaked) || TF2_IsPlayerInCondition(client, TFCond_Disguised)
			|| TF2_IsPlayerInCondition(client, TFCond_Stealthed) || TF2_IsPlayerInCondition(client, TFCond_DeadRingered)))
		{
			show = false;
		}
	}
	SetEntProp(client, Prop_Send, "m_bGlowEnabled", show);
}

void Look_OnCondition(int client, TFCond condition)
{
	if (g_State != ZMState_Running || !IsHuman(client))
	{
		return;
	}
	if (condition == TFCond_Cloaked || condition == TFCond_Disguised || condition == TFCond_Stealthed
		|| condition == TFCond_DeadRingered)
	{
		Look_Outline(client);
	}
}
