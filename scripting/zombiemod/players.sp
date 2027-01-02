// Players who join, leave, spawn, die or try to change sides.

void Players_HookEvents()
{
	HookEvent("teamplay_round_start", Event_RoundStart, EventHookMode_PostNoCopy);
	HookEvent("teamplay_round_win", Event_RoundWin, EventHookMode_PostNoCopy);
	HookEvent("teamplay_round_stalemate", Event_RoundWin, EventHookMode_PostNoCopy);
	HookEvent("player_team", Event_TeamPre, EventHookMode_Pre);
	HookEvent("player_spawn", Event_Spawn);
	HookEvent("post_inventory_application", Event_Inventory);
	HookEvent("player_death", Event_Death);
	HookEvent("player_builtobject", Event_Built);
	AddCommandListener(Command_JoinTeam, "jointeam");
	AddCommandListener(Command_JoinTeam, "autoteam");
	AddCommandListener(Command_JoinTeam, "spectate");
	AddCommandListener(Command_Suicide, "kill");
	AddCommandListener(Command_Suicide, "explode");
	AddCommandListener(Command_JoinClass, "joinclass");
	AddCommandListener(Command_JoinClass, "join_class");
}

void Players_Reset(int client)
{
	delete g_Player[client].respawnTimer;
	Class_Forget(client);
	Special_Reset(client);
	g_Player[client].role = ZMRole_None;
	g_Player[client].marked = false;
	g_Player[client].markedLowest = 0;
	g_Player[client].infecting = false;
	g_Player[client].applying = false;
	g_Player[client].flesh = 0;
	g_Player[client].infections = 0;
	g_Player[client].kills = 0;
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
	Round_OnGameRound();
}

public void Event_RoundWin(Event event, const char[] name, bool dontBroadcast)
{
	Round_OnGameWin();
}

// The plugin moves players all the time: no "joined team" line for each of them.
public Action Event_TeamPre(Event event, const char[] name, bool dontBroadcast)
{
	if (g_State == ZMState_Off)
	{
		return Plugin_Continue;
	}
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client > 0 && event.GetInt("team") < TEAM_ZOMBIE)
	{
		g_Player[client].role = ZMRole_None;
		g_Player[client].marked = false;
		delete g_Player[client].respawnTimer;
		Round_QueueCheck();
	}
	event.BroadcastDisabled = true;
	return Plugin_Changed;
}

public void Event_Spawn(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (g_State == ZMState_Off || g_State == ZMState_Ended || client == 0 || !IsPlaying(client))
	{
		return;
	}
	g_Player[client].marked = false;
	if (g_State != ZMState_Running)
	{
		g_Player[client].role = ZMRole_Human;
	}
	else if (g_Player[client].role == ZMRole_None)
	{
		Players_JoinLate(client);
	}
	if (GetClientTeam(client) != (IsZombie(client) ? TEAM_ZOMBIE : TEAM_HUMAN))
	{
		RequestFrame(Frame_FixTeam, GetClientUserId(client));
	}
}

// Came in while the round was running.
void Players_JoinLate(int client)
{
	g_Player[client].role = ZMRole_Zombie;
	Chat(client, "%t", "Joined Late");
	LogMessage("Late join: a new zombie. Humans %d, zombies %d.", CountLivingHumans(), CountZombies());
}

public void Frame_FixTeam(any userid)
{
	int client = GetClientOfUserId(userid);
	if (client > 0 && g_State != ZMState_Off && g_State != ZMState_Ended && IsPlaying(client) && g_Player[client].role != ZMRole_None
		&& GetClientTeam(client) != (IsZombie(client) ? TEAM_ZOMBIE : TEAM_HUMAN))
	{
		Respawn_Now(client);
	}
}

public void Event_Inventory(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client > 0 && g_State != ZMState_Off && g_State != ZMState_Ended)
	{
		Class_QueueApply(client);
	}
}

public void Event_Death(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client == 0 || event.GetInt("death_flags") & TF_DEATHFLAG_DEADRINGER)
	{
		return;
	}
	if (g_State == ZMState_Waiting || g_State == ZMState_Setup)
	{
		Respawn_Queue(client);
		return;
	}
	if (g_State != ZMState_Running)
	{
		return;
	}
	int attacker = GetClientOfUserId(event.GetInt("attacker"));
	if (attacker == client || !IsPlaying(attacker))
	{
		attacker = 0;
	}
	if (IsHuman(client))
	{
		Infect(client, attacker > 0 && IsZombie(attacker) ? attacker : 0, false);
		return;
	}
	Special_OnDeath(client);
	Players_ZombieDied(client, attacker > 0 && IsHuman(attacker) ? attacker : 0);
	Special_Choose(client);
	Respawn_Queue(client);
}

static void Players_ZombieDied(int client, int attacker)
{
	if (attacker > 0)
	{
		g_Player[attacker].kills++;
		Round_ShiftTime(-g_cvTimePerKill.IntValue);
		int health = GetClientHealth(attacker);
		int most = MaxHealth(attacker);
		if (IsPlayerAlive(attacker) && health < most)
		{
			health += g_cvHealPerKill.IntValue;
			SetEntityHealth(attacker, health < most ? health : most);
		}
	}
	bool alpha = g_Player[client].role == ZMRole_Alpha;
	Api_Call(g_hOnZombieKilled, client, attacker, alpha, 3);
	if (alpha)
	{
		LogMessage("An alpha was killed. It comes back in %.0f s.", Respawn_Wait(client));
	}
}

public void Event_Built(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client > 0 && g_State != ZMState_Off && g_State != ZMState_Ended)
	{
		Buildings_OnBuilt(client, event.GetInt("index"));
	}
}

// The plugin decides the side: human before the zombies are loose, zombie after that.
public Action Command_JoinTeam(int client, const char[] command, int args)
{
	if (g_State == ZMState_Off || g_State == ZMState_Ended || client == 0 || !IsClientInGame(client))
	{
		return Plugin_Continue;
	}
	char team[16];
	GetCmdArg(1, team, sizeof(team));
	if (StrEqual(command, "spectate") || StrEqual(team, "spectate", false) || StrEqual(team, "spectator", false))
	{
		return Plugin_Continue;
	}
	if (IsPlaying(client))
	{
		Chat(client, "%t", "No Team Change");
		return Plugin_Handled;
	}
	bool running = g_State == ZMState_Running;
	ChangeClientTeam(client, running ? TEAM_ZOMBIE : TEAM_HUMAN);
	ShowVGUIPanel(client, running ? "class_red" : "class_blue");
	return Plugin_Handled;
}

public Action Command_Suicide(int client, const char[] command, int args)
{
	if (g_State == ZMState_Running && client > 0 && IsLivingHuman(client))
	{
		Chat(client, "%t", "No Suicide");
		return Plugin_Handled;
	}
	return Plugin_Continue;
}

// The game kills a player who picks another class away from a spawn room, and this mode takes the spawn rooms away.
// A living human keeps the class for the next spawn instead.
public Action Command_JoinClass(int client, const char[] command, int args)
{
	if (g_State != ZMState_Running || client == 0 || args < 1 || !IsLivingHuman(client))
	{
		return Plugin_Continue;
	}
	char name[24];
	GetCmdArg(1, name, sizeof(name));
	for (int i = 0; name[i]; i++)
	{
		name[i] = CharToLower(name[i]);
	}
	bool random = StrEqual(name, "random") || StrEqual(name, "auto");
	TFClassType class = random ? view_as<TFClassType>(GetRandomInt(1, 9)) : TF2_GetClass(name);
	if (class != TFClass_Unknown)
	{
		SetEntProp(client, Prop_Send, "m_iDesiredPlayerClass", class);
		if (class != TF2_GetPlayerClass(client))
		{
			Chat(client, "%t", "Class Later");
		}
	}
	return Plugin_Handled;
}
