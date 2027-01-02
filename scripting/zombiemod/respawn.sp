// Dead zombies come back after a short wait: at their spawn, or now and then where
// humans were a while ago, so the fight does not stop for a long walk. Zombie bots come back
// a short walk from the humans, where none of them looks.

#define SPOT_COUNT 64
#define SPOT_MIN_AGE 20.0
#define SPOT_MAX_AGE 150.0
#define SPOT_MIN_DISTANCE 500.0

enum struct Spot
{
	float origin[3];
	float time;
}

static Spot g_Spots[SPOT_COUNT];
static int g_iNextSpot;

void Respawn_ForgetSpots()
{
	g_iNextSpot = 0;
	for (int i = 0; i < SPOT_COUNT; i++)
	{
		g_Spots[i].time = 0.0;
	}
}

// Once in a few seconds: where is a human standing right now?
void Respawn_RecordSpots()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsLivingHuman(client) || !(GetEntityFlags(client) & FL_ONGROUND) || GetEntityFlags(client) & (FL_DUCKING | FL_INWATER))
		{
			continue;
		}
		GetClientAbsOrigin(client, g_Spots[g_iNextSpot].origin);
		g_Spots[g_iNextSpot].time = GetGameTime();
		g_iNextSpot = (g_iNextSpot + 1) % SPOT_COUNT;
	}
}

static bool Respawn_FindSpot(int client, float origin[3])
{
	float now = GetGameTime();
	int start = GetRandomInt(0, SPOT_COUNT - 1);
	for (int i = 0; i < SPOT_COUNT; i++)
	{
		int spot = (start + i) % SPOT_COUNT;
		float age = now - g_Spots[spot].time;
		if (g_Spots[spot].time <= 0.0 || age < SPOT_MIN_AGE || age > SPOT_MAX_AGE)
		{
			continue;
		}
		origin = g_Spots[spot].origin;
		if (Respawn_IsFree(client, origin))
		{
			return true;
		}
	}
	return false;
}

bool Respawn_IsFree(int client, const float origin[3])
{
	for (int other = 1; other <= MaxClients; other++)
	{
		float place[3];
		if (IsLivingHuman(other))
		{
			GetClientAbsOrigin(other, place);
			if (GetVectorDistance(origin, place) < SPOT_MIN_DISTANCE)
			{
				return false;
			}
		}
	}
	static const float mins[3] = { -24.0, -24.0, 0.0 };
	static const float maxs[3] = { 24.0, 24.0, 82.0 };
	TR_TraceHullFilter(origin, origin, mins, maxs, MASK_PLAYERSOLID, Trace_NotSelf, client);
	return !TR_DidHit();
}

public bool Trace_NotSelf(int entity, int mask, any self)
{
	return entity != self;
}

// Zombie bots wait longer when the zombies win all the time, and shorter when the humans do.
float Respawn_Wait(int client)
{
	float wait = g_cvRespawnTime.FloatValue;
	int push = IsFakeClient(client) ? BotMove_PushBack() : 0;
	wait -= push > 0 ? push * 1.0 : push * 2.5;
	return wait > 1.0 ? wait : 1.0;
}

void Respawn_Queue(int client)
{
	delete g_Player[client].respawnTimer;
	float wait = g_State == ZMState_Running ? Respawn_Wait(client) : 1.0;
	g_Player[client].respawnTimer = CreateTimer(wait, Timer_Respawn, GetClientUserId(client));
}

// The player is gone, but the ended timer can still be in their place. Deleting it later is a
// script error, and the next player there would not be reset.
static void Respawn_ForgetTimer(Handle timer)
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (g_Player[client].respawnTimer == timer)
		{
			g_Player[client].respawnTimer = null;
		}
	}
}

// Comes back in a second. False when it was about to anyway.
bool Respawn_Hurry(int client)
{
	if (g_Player[client].respawnTimer == null)
	{
		return false;
	}
	delete g_Player[client].respawnTimer;
	g_Player[client].respawnTimer = CreateTimer(1.0, Timer_Respawn, GetClientUserId(client));
	return true;
}

public Action Timer_Respawn(Handle timer, any userid)
{
	int client = GetClientOfUserId(userid);
	if (client == 0)
	{
		Respawn_ForgetTimer(timer);
		return Plugin_Stop;
	}
	g_Player[client].respawnTimer = null;
	if (g_State != ZMState_Off && g_State != ZMState_Ended && IsPlaying(client) && HasClass(client) && !IsPlayerAlive(client))
	{
		Respawn_Now(client);
	}
	return Plugin_Stop;
}

void Respawn_Now(int client)
{
	bool zombie = IsZombie(client);
	SetTeam(client, zombie ? TEAM_ZOMBIE : TEAM_HUMAN);
	if (zombie)
	{
		Respawn_PickBotClass(client);
	}
	int own = Special_BeforeSpawn(client);
	TF2_RespawnPlayer(client);
	Special_AfterSpawn(client, own);
	if (!zombie || !IsPlayerAlive(client))
	{
		return;
	}
	bool bot = IsFakeClient(client);
	float origin[3];
	bool near;
	if (GetRandomFloat() < (bot ? g_cvRespawnNearBots.FloatValue : g_cvRespawnNear.FloatValue))
	{
		near = (bot && BotMove_FindAmbush(client, origin)) || (g_Player[client].role == ZMRole_Zombie && Respawn_FindSpot(client, origin));
	}
	if (near)
	{
		TeleportEntity(client, origin, NULL_VECTOR, view_as<float>({ 0.0, 0.0, 0.0 }));
	}
	if (bot)
	{
		BotMove_NoteBack(near);
	}
}

// Bots of these four classes hide, heal or build. As zombies they would do nothing.
void Respawn_PickBotClass(int client)
{
	if (!IsFakeClient(client) || !g_cvBotFighters.BoolValue)
	{
		return;
	}
	static const TFClassType fighters[] = { TFClass_Scout, TFClass_Soldier, TFClass_Pyro, TFClass_DemoMan, TFClass_Heavy };
	switch (view_as<TFClassType>(GetEntProp(client, Prop_Send, "m_iDesiredPlayerClass")))	// A special zombie had a class that was not its own
	{
		case TFClass_Engineer, TFClass_Medic, TFClass_Sniper, TFClass_Spy:
		{
			TF2_SetPlayerClass(client, fighters[GetRandomInt(0, sizeof(fighters) - 1)]);
		}
	}
}
