// Health, speed and stats of each class on each side. The numbers are in the config.

static ArrayList g_hApplied[MAXPLAYERS + 1];	// Stats this plugin put on the player

// Runs one frame after a spawn, when the game has handed out all items.
void Class_QueueApply(int client)
{
	if (!g_Player[client].applying)
	{
		g_Player[client].applying = true;
		RequestFrame(Frame_ClassApply, GetClientUserId(client));
	}
}

public void Frame_ClassApply(any userid)
{
	int client = GetClientOfUserId(userid);
	if (client == 0)
	{
		return;
	}
	g_Player[client].applying = false;
	if (g_State != ZMState_Off && IsPlaying(client) && IsPlayerAlive(client) && g_Player[client].role != ZMRole_None)
	{
		Weapons_Apply(client);
		Class_ApplyStats(client);
		Look_Apply(client);
	}
}

static void Class_ApplyStats(int client)
{
	Class_Clear(client);
	TFClassType class = TF2_GetPlayerClass(client);
	int index = view_as<int>(class);
	bool zombie = IsZombie(client);
	int health = zombie ? g_Class[index].zombieHealth : g_Class[index].humanHealth;
	float speed = (zombie ? g_Class[index].zombieSpeed : g_Class[index].humanSpeed) / Config_GameSpeed(class);
	char group[32];
	switch (g_Player[client].role)
	{
		case ZMRole_Alpha:
		{
			group = "alpha";
			health = Class_AlphaHealth();
		}
		case ZMRole_Zombie:
		{
			group = "zombie";
			int kind = view_as<int>(Special_Kind(client));
			if (kind != 0)
			{
				health = g_Kind[kind].health;
				speed = g_Kind[kind].speed / Config_GameSpeed(class);
				Class_AddGroup(client, "zombie", class, speed);
				strcopy(group, sizeof(group), g_sSpecialNames[kind]);
			}
		}
		case ZMRole_LastHuman:
		{
			group = "last human";
			health += Class_LastHumanHealth();
			Class_AddGroup(client, "human", class, speed);
		}
		default:
		{
			group = "human";
		}
	}
	Class_AddGroup(client, group, class, speed);
	Class_Add(client, "move speed bonus", speed);
	Class_Add(client, "max health additive bonus", float(health - Config_GameHealth(class)));
	if (g_cvZombieLook.BoolValue)
	{
		// Players only see dead zombies as zombies with the eyes TF2 gives everyone at Halloween
		Class_Add(client, "vision opt in flags", 2.0);
	}
	if (zombie && g_cvZombieLook.BoolValue)
	{
		Class_Add(client, "player skin override", 1.0);
		Class_Add(client, "zombiezombiezombiezombie", 1.0);
		Class_Add(client, "SPELL: Halloween voice modulation", 1.0);
	}
	SetEntityHealth(client, health);
	TF2_AddCondition(client, TFCond_SpeedBuffAlly, 0.01);	// Makes the game work out the speed again
}

// The stats of a group, then those of the group for one class ("human engineer").
static void Class_AddGroup(int client, const char[] group, TFClassType class, float &speed)
{
	char name[64], className[16];
	ClassName(class, className, sizeof(className));
	for (int i = 0; i < 2; i++)
	{
		FormatEx(name, sizeof(name), i == 0 ? "%s" : "%s %s", group, className);
		ArrayList list;
		if (!g_hStats.GetValue(name, list))
		{
			continue;
		}
		for (int j = 0; j < list.Length; j++)
		{
			Stat stat;
			list.GetArray(j, stat);
			if (StrEqual(stat.name, "move speed bonus"))
			{
				speed *= stat.value;	// On top of the speed of the class
			}
			else
			{
				Class_Add(client, stat.name, stat.value);
			}
		}
	}
}

static void Class_Add(int client, const char[] stat, float value)
{
	char name[64];
	strcopy(name, sizeof(name), stat);
	if (g_hApplied[client] == null)
	{
		g_hApplied[client] = new ArrayList(ByteCountToCells(sizeof(name)));
	}
	if (TF2Attrib_SetByName(client, name, value) && g_hApplied[client].FindString(name) == -1)
	{
		g_hApplied[client].PushString(name);
	}
}

void Class_Clear(int client)
{
	if (g_hApplied[client] == null)
	{
		return;
	}
	for (int i = 0; i < g_hApplied[client].Length; i++)
	{
		char name[64];
		g_hApplied[client].GetString(i, name, sizeof(name));
		TF2Attrib_RemoveByName(client, name);
	}
	g_hApplied[client].Clear();
}

void Class_Forget(int client)
{
	delete g_hApplied[client];
}

// The more humans there are, the more an alpha can take.
static int Class_AlphaHealth()
{
	int humans = CountLivingHumans();
	if (humans < 2)
	{
		humans = 2;
	}
	int health = RoundFloat(Pow((12.68 + float(humans)) * float(humans - 1), 1.0341));
	return health > g_cvAlphaMinHealth.IntValue ? health : g_cvAlphaMinHealth.IntValue;
}

static int Class_LastHumanHealth()
{
	int zombies = CountZombies();
	return zombies < 2 ? 0 : RoundFloat(Pow((6.34 + float(zombies)) * float(zombies - 1), 1.0341));
}
