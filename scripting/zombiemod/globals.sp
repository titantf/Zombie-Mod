// What every module shares: the round, the players and small checks on them.

#define TEAM_ZOMBIE 2
#define TEAM_HUMAN 3

#define SLOT_MELEE 2
#define SLOT_COUNT 6

enum struct PlayerData
{
	ZMRole role;
	bool marked;			// A zombie hit this human: the next hit infects
	int markedLowest;		// Lowest health since the mark
	bool infecting;			// Turns into a zombie in the next frame
	bool applying;			// Gets its class set-up in the next frame
	Handle respawnTimer;
	int flesh;				// Entity reference of the flesh in the holes of the zombie skin
	int infections;
	int kills;
}

PlayerData g_Player[MAXPLAYERS + 1];

ZMState g_State = ZMState_Off;
int g_iTimeLeft;			// Seconds left in the setup or the round
int g_iTimeFull;			// Seconds on the clock when the round began
int g_iHumansAtStart;		// Players when the zombies were let loose
int g_iHumanWins;			// Rounds the humans won on this map
StringMap g_hStats;			// Group name, or "group class" -> ArrayList of Stat
bool g_bGameWaiting;		// TF2's own waiting for players time

char g_sClassNames[][] =
{
	"none", "scout", "sniper", "soldier", "demoman", "medic", "heavy", "pyro", "spy", "engineer"
};

// In the order of ZMSpecial. The config, the texts and the log use these names.
char g_sSpecialNames[][] =
{
	"none", "bloater", "leaper", "screamer", "spitter"
};

void ClassName(TFClassType class, char[] name, int length)
{
	strcopy(name, length, g_sClassNames[view_as<int>(class)]);
}

bool IsPlaying(int client)
{
	return client > 0 && client <= MaxClients && IsClientInGame(client) && !IsClientSourceTV(client)
		&& !IsClientReplay(client) && GetClientTeam(client) >= TEAM_ZOMBIE;
}

bool HasClass(int client)
{
	return GetEntProp(client, Prop_Send, "m_iDesiredPlayerClass") > 0;
}

bool IsZombie(int client)
{
	return g_Player[client].role == ZMRole_Zombie || g_Player[client].role == ZMRole_Alpha;
}

bool IsHuman(int client)
{
	return g_Player[client].role == ZMRole_Human || g_Player[client].role == ZMRole_LastHuman;
}

bool IsLivingHuman(int client)
{
	return IsPlaying(client) && IsHuman(client) && IsPlayerAlive(client);
}

int CountPlayers()
{
	int count;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlaying(client) && HasClass(client))
		{
			count++;
		}
	}
	return count;
}

int CountLivingHumans()
{
	int count;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsLivingHuman(client))
		{
			count++;
		}
	}
	return count;
}

// Zombies come back after a death, so the dead ones count too.
int CountZombies()
{
	int count;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlaying(client) && IsZombie(client))
		{
			count++;
		}
	}
	return count;
}

int MaxHealth(int client)
{
	int resource = GetPlayerResourceEntity();
	return resource > 0 ? GetEntProp(resource, Prop_Send, "m_iMaxHealth", _, client) : 0;
}

// Changes the team without killing the player and without a line in the chat.
void SetTeam(int client, int team)
{
	if (GetClientTeam(client) == team)
	{
		return;
	}
	int life = GetEntProp(client, Prop_Send, "m_lifeState");
	SetEntProp(client, Prop_Send, "m_lifeState", 2);
	ChangeClientTeam(client, team);
	SetEntProp(client, Prop_Send, "m_lifeState", life);
}
