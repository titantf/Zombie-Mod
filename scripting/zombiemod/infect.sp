// Turning humans into zombies.

// The weapon icon in the kill feed: the stock melee weapon of the zombie's class.
static const char g_sFeedIcons[][] =
{
	"skull", "bat", "club", "shovel", "bottle", "bonesaw", "fists", "fireaxe", "knife", "wrench"
};

bool Infect(int client, int attacker, bool alpha)
{
	if (g_State != ZMState_Running || !IsPlaying(client) || !IsHuman(client))
	{
		return false;
	}
	Mark_Clear(client);
	Buildings_Remove(client);
	g_Player[client].infecting = false;
	g_Player[client].role = alpha ? ZMRole_Alpha : ZMRole_Zombie;

	bool inPlace = IsPlayerAlive(client);
	if (inPlace)
	{
		Infect_InPlace(client);
	}
	else
	{
		Respawn_Queue(client);
	}

	if (alpha)
	{
		ChatAll("%t", "Is Alpha", client);
		Center(client, "%t", "You Are Alpha");
		Chat(client, "%t", "Alpha Help");
		Api_Call(g_hOnAlphaChosen, client);
	}
	else
	{
		Round_ShiftTime(g_cvTimePerInfection.IntValue);
		if (attacker > 0)
		{
			g_Player[attacker].infections++;
			ChatAll("%t", "Infected By", client, attacker);
			if (inPlace)
			{
				Infect_Feed(client, attacker);
			}
		}
		else
		{
			ChatAll("%t", "Infected", client);
		}
		Center(client, "%t", "You Are Infected");
		Sound_At(client, "infected");
		Api_Call(g_hOnInfected, client, attacker, _, 2);
	}
	Infect_Log(client, attacker, alpha, inPlace);
	Round_QueueCheck();
	return true;
}

// The player stays where they are and only changes sides.
static void Infect_InPlace(int client)
{
	float origin[3], angles[3], velocity[3];
	GetClientAbsOrigin(client, origin);
	GetClientEyeAngles(client, angles);
	GetEntPropVector(client, Prop_Data, "m_vecAbsVelocity", velocity);
	bool ducked = GetEntProp(client, Prop_Send, "m_bDucked") != 0;

	SetTeam(client, TEAM_ZOMBIE);
	Respawn_PickBotClass(client);
	TF2_RespawnPlayer(client);
	if (ducked)
	{
		SetEntProp(client, Prop_Send, "m_bDucked", 1);
		SetEntityFlags(client, GetEntityFlags(client) | FL_DUCKING);
	}
	TeleportEntity(client, origin, angles, velocity);
}

// A line in the kill feed. The "dead ringer" flag tells other plugins that nobody died.
static void Infect_Feed(int client, int attacker)
{
	Event event = CreateEvent("player_death", true);
	if (event == null)
	{
		return;
	}
	event.SetInt("userid", GetClientUserId(client));
	event.SetInt("victim_entindex", client);
	event.SetInt("attacker", GetClientUserId(attacker));
	event.SetInt("inflictor_entindex", attacker);
	event.SetInt("assister", -1);
	event.SetString("weapon", g_sFeedIcons[view_as<int>(TF2_GetPlayerClass(attacker))]);
	event.SetString("weapon_logclassname", "infection");
	event.SetInt("death_flags", TF_DEATHFLAG_DEADRINGER);
	event.Fire();
}

static void Infect_Log(int client, int attacker, bool alpha, bool inPlace)
{
	char class[16], by[32] = "nobody";
	ClassName(TF2_GetPlayerClass(client), class, sizeof(class));
	if (attacker > 0)
	{
		ClassName(TF2_GetPlayerClass(attacker), by, sizeof(by));
		if (g_Player[attacker].role == ZMRole_Alpha)
		{
			StrCat(by, sizeof(by), " alpha");
		}
	}
	LogMessage("%s: %s%s, by %s, %s. Humans %d, zombies %d, %d s left.", alpha ? "Alpha" : "Infected", class,
		IsFakeClient(client) ? " bot" : "", by, inPlace ? "on the spot" : "after a death", CountLivingHumans(), CountZombies(),
		g_iTimeLeft);
}

// Changing sides inside a damage hook is not safe, so it waits for the next frame.
void Infect_NextFrame(int client, int attacker)
{
	if (g_Player[client].infecting)
	{
		return;
	}
	g_Player[client].infecting = true;
	DataPack pack = new DataPack();
	pack.WriteCell(GetClientUserId(client));
	pack.WriteCell(GetClientUserId(attacker));
	RequestFrame(Frame_Infect, pack);
}

public void Frame_Infect(any data)
{
	DataPack pack = view_as<DataPack>(data);
	pack.Reset();
	int client = GetClientOfUserId(pack.ReadCell());
	int attacker = GetClientOfUserId(pack.ReadCell());
	delete pack;
	if (client > 0)
	{
		g_Player[client].infecting = false;
		Infect(client, IsPlaying(attacker) && IsZombie(attacker) ? attacker : 0, false);
	}
}

// One of the humans becomes much stronger when all others are gone.
void Infect_SetLastHuman(int client)
{
	g_Player[client].role = ZMRole_LastHuman;
	TF2_RemoveCondition(client, TFCond_Cloaked);
	TF2_RemoveCondition(client, TFCond_Disguised);
	TF2_RemoveCondition(client, TFCond_Disguising);
	Class_QueueApply(client);
	Sound_All("last_human");
	ChatAll("%t", "Is Last Human", client);
	Center(client, "%t", "You Are Last Human");
	Api_Call(g_hOnLastHuman, client);
	LogMessage("One human is left, with %d s to go against %d zombies.", g_iTimeLeft, CountZombies());
}
