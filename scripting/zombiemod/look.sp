// How zombies, alphas and humans look: zombie skins, size, color and outlines.

// The zombie skins have holes. The model of TF2's Voodoo-Cursed Souls fills them with flesh and bones.
// The item itself only works at Halloween and at full moon: the game takes it off at any other time.
static char g_sFlesh[][] =
{
	"", "scout", "sniper", "soldier", "demo", "medic", "heavy", "pyro", "spy", "engineer"
};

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

void Look_OnMapStart()
{
	char model[PLATFORM_MAX_PATH];
	for (int class = 1; class < sizeof(g_sFlesh); class++)
	{
		Look_FleshModel(class, model, sizeof(model));
		PrecacheModel(model);
	}
}

static void Look_FleshModel(int class, char[] model, int length)
{
	FormatEx(model, length, "models/player/items/%s/%s_zombie.mdl", g_sFlesh[class], g_sFlesh[class]);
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
			Look_Color(client, 120, 255, 120);
			Look_Resize(client, g_cvAlphaScale.FloatValue);
		}
		int kind = view_as<int>(Special_Kind(client));
		if (kind != 0)
		{
			Look_Color(client, g_Kind[kind].color[0], g_Kind[kind].color[1], g_Kind[kind].color[2]);
		}
	}
	Look_Outline(client);
}

static void Look_Color(int client, int red, int green, int blue)
{
	SetEntityRenderColor(client, red, green, blue, 255);
	int flesh = Look_Flesh(client);
	if (flesh != -1)
	{
		SetEntityRenderColor(flesh, red, green, blue, 255);
	}
}

void Look_Clear(int client)
{
	int flesh = Look_Flesh(client);
	g_Player[client].flesh = 0;
	if (flesh != -1)
	{
		TF2_RemoveWearable(client, flesh);
		SetEntProp(client, Prop_Send, "m_iPlayerSkinOverride", 0);
	}
	SetEntProp(client, Prop_Send, "m_bForcedSkin", 0);
	SetEntProp(client, Prop_Send, "m_nForcedSkin", 0);
	SetEntProp(client, Prop_Send, "m_bGlowEnabled", 0);
	SetEntPropFloat(client, Prop_Send, "m_flModelScale", 1.0);
	SetEntityRenderColor(client, 255, 255, 255, 255);
}

// The flesh this player wears, or -1.
int Look_Flesh(int client)
{
	int flesh = EntRefToEntIndex(g_Player[client].flesh);
	return flesh > MaxClients ? flesh : -1;
}

static void Look_Zombie(int client)
{
	TFClassType class = TF2_GetPlayerClass(client);
	if (class == TFClass_Unknown || g_hEquipWearable == null)
	{
		return;
	}
	int flesh = CreateEntityByName("tf_wearable");
	if (flesh == -1)
	{
		return;
	}
	char model[PLATFORM_MAX_PATH];
	Look_FleshModel(view_as<int>(class), model, sizeof(model));
	DispatchSpawn(flesh);
	SetEntityModel(flesh, model);
	SetEntProp(flesh, Prop_Send, "m_bValidatedAttachedEntity", 1);
	SDKCall(g_hEquipWearable, client, flesh);	// Ties it to the bones of the player, and later to those of the body
	g_Player[client].flesh = EntIndexToEntRef(flesh);
	SetEntProp(client, Prop_Send, "m_bForcedSkin", 1);
	SetEntProp(client, Prop_Send, "m_nForcedSkin", (class == TFClass_Spy ? 22 : 4) + GetClientTeam(client) - TEAM_ZOMBIE);
	SetEntProp(client, Prop_Send, "m_iPlayerSkinOverride", 1);	// What gives the dead body its zombie skin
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
