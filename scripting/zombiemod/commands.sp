// Chat and admin commands.

void Commands_Create()
{
	RegConsoleCmd("sm_zombiemod", Command_Help, "Shows how Zombie Mod works");
	RegAdminCmd("sm_zm_infect", Command_Infect, ADMFLAG_SLAY, "sm_zm_infect <player> [alpha]: turns a human into a zombie");
	RegAdminCmd("sm_zm_special", Command_Special, ADMFLAG_SLAY, "sm_zm_special <player> <bloater|leaper|screamer|spitter>: a zombie comes back as this kind");
	RegAdminCmd("sm_zm_time", Command_Time, ADMFLAG_GENERIC, "sm_zm_time <seconds>: adds time to the round, or takes it off with a minus");
	RegAdminCmd("sm_zm_restart", Command_Restart, ADMFLAG_GENERIC, "Starts a new round");
	RegAdminCmd("sm_zm_status", Command_Status, ADMFLAG_GENERIC, "Shows the round and who is on which side");
}

public Action Command_Help(int client, int args)
{
	if (client == 0)
	{
		ReplyToCommand(client, "[Zombie Mod] %s", PLUGIN_VERSION);
		return Plugin_Handled;
	}
	Chat(client, "%t", "Help 1");
	Chat(client, "%t", "Help 2");
	Chat(client, "%t", "Help 3");
	return Plugin_Handled;
}

public Action Command_Infect(int client, int args)
{
	if (args < 1)
	{
		ReplyToCommand(client, "[Zombie Mod] sm_zm_infect <player> [alpha]");
		return Plugin_Handled;
	}
	char pattern[MAX_NAME_LENGTH], mode[16], name[MAX_TARGET_LENGTH];
	GetCmdArg(1, pattern, sizeof(pattern));
	GetCmdArg(2, mode, sizeof(mode));
	int targets[MAXPLAYERS];
	bool translated;
	int count = ProcessTargetString(pattern, client, targets, sizeof(targets), COMMAND_FILTER_ALIVE, name, sizeof(name), translated);
	if (count <= 0)
	{
		ReplyToTargetError(client, count);
		return Plugin_Handled;
	}
	int infected;
	for (int i = 0; i < count; i++)
	{
		if (Infect(targets[i], 0, StrEqual(mode, "alpha", false)))
		{
			infected++;
		}
	}
	LogAction(client, -1, "\"%L\" infected %d players", client, infected);
	ReplyToCommand(client, "[Zombie Mod] %t", "Admin Infected", infected);
	return Plugin_Handled;
}

public Action Command_Special(int client, int args)
{
	char pattern[MAX_NAME_LENGTH], kindName[16], name[MAX_TARGET_LENGTH];
	GetCmdArg(1, pattern, sizeof(pattern));
	GetCmdArg(2, kindName, sizeof(kindName));
	int kind;
	for (int i = 1; i < sizeof(g_sSpecialNames); i++)
	{
		if (StrEqual(kindName, g_sSpecialNames[i], false) && g_Kind[i].health > 0)
		{
			kind = i;
		}
	}
	if (kind == 0)
	{
		ReplyToCommand(client, "[Zombie Mod] sm_zm_special <player> <bloater|leaper|screamer|spitter>");
		return Plugin_Handled;
	}
	int targets[MAXPLAYERS];
	bool translated;
	int count = ProcessTargetString(pattern, client, targets, sizeof(targets), 0, name, sizeof(name), translated);
	if (count <= 0)
	{
		ReplyToTargetError(client, count);
		return Plugin_Handled;
	}
	int changed;
	for (int i = 0; i < count; i++)
	{
		if (g_State == ZMState_Running && IsPlaying(targets[i]) && g_Player[targets[i]].role == ZMRole_Zombie)
		{
			Special_SetNext(targets[i], view_as<ZMSpecial>(kind));
			if (IsPlayerAlive(targets[i]))
			{
				Respawn_Now(targets[i]);
			}
			changed++;
		}
	}
	LogAction(client, -1, "\"%L\" made %d zombies a %s", client, changed, g_sSpecialNames[kind]);
	ReplyToCommand(client, "[Zombie Mod] %t", "Admin Special", changed);
	return Plugin_Handled;
}

public Action Command_Time(int client, int args)
{
	char seconds[16];
	GetCmdArg(1, seconds, sizeof(seconds));
	Round_AddTime(StringToInt(seconds));
	LogAction(client, -1, "\"%L\" changed the round time by %d s", client, StringToInt(seconds));
	ReplyToCommand(client, "[Zombie Mod] %t", "Admin Time", ZMState_Ended == g_State ? 0 : g_iTimeLeft);
	return Plugin_Handled;
}

public Action Command_Restart(int client, int args)
{
	LogAction(client, -1, "\"%L\" restarted the round", client);
	ServerCommand("mp_restartgame 1");
	return Plugin_Handled;
}

public Action Command_Status(int client, int args)
{
	static const char states[][] = { "off", "waiting for players", "setup", "running", "ended" };
	static const char roles[][] = { "watching", "human", "last human", "zombie", "alpha" };
	ReplyToCommand(client, "[Zombie Mod] %s, %d s left, %d living humans, %d zombies", states[view_as<int>(g_State)], g_iTimeLeft,
		CountLivingHumans(), CountZombies());
	for (int player = 1; player <= MaxClients; player++)
	{
		if (IsClientInGame(player))
		{
			char class[16], weapon[64] = "none";
			ClassName(TF2_GetPlayerClass(player), class, sizeof(class));
			int active = IsPlayerAlive(player) ? GetEntPropEnt(player, Prop_Send, "m_hActiveWeapon") : -1;
			if (active != -1)
			{
				GetEntityClassname(active, weapon, sizeof(weapon));
			}
			ReplyToCommand(client, "#%d %s, %s%s, health %d, %s", player, class, roles[view_as<int>(g_Player[player].role)],
				g_Player[player].marked ? " (marked)" : "", IsPlayerAlive(player) ? GetClientHealth(player) : 0, weapon);
		}
	}
	return Plugin_Handled;
}
