// The round: waiting, setup, running, ended. One timer runs once a second; nothing runs
// every frame.

static Handle g_hTick;
static int g_iRound;			// Goes up with every round, so an old request does nothing
static int g_iEndedFor;
static bool g_bCheckQueued;

void Round_OnMapStart()
{
	g_State = ZMState_Off;
	g_iHumanWins = 0;
	g_hTick = null;				// Ended with the last map
	Map_Forget();
}

void Round_OnMapEnd()
{
	g_State = ZMState_Off;
	g_bGameWaiting = false;
	Settings_ReturnGame();
}

void Round_SetEnabled(bool enabled)
{
	if (enabled == (g_State != ZMState_Off))
	{
		return;
	}
	if (enabled)
	{
		Settings_BorrowGame();
		Round_SetState(ZMState_Waiting);
		g_hTick = CreateTimer(1.0, Timer_Tick, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
		LogMessage("Zombie Mod %s is on.", PLUGIN_VERSION);
		if (CountPlayers() > 0)
		{
			ServerCommand("mp_restartgame 3");
		}
		return;
	}
	delete g_hTick;
	g_State = ZMState_Off;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			Mark_Clear(client);
			Class_Clear(client);
			Look_Clear(client);
		}
		Players_Reset(client);
	}
	Settings_ReturnGame();
	Bots_Clear();
	Map_Restore();
	if (CountPlayers() > 0)
	{
		ServerCommand("mp_restartgame 3");
	}
	LogMessage("Zombie Mod is off.");
}

static void Round_SetState(ZMState state)
{
	g_State = state;
	g_iEndedFor = 0;
}

// teamplay_round_start: the game has just rebuilt the map.
void Round_OnGameRound()
{
	g_iRound++;
	RequestFrame(Frame_Begin, g_iRound);
}

public void Frame_Begin(any round)
{
	if (round != g_iRound || g_State == ZMState_Off)
	{
		return;
	}
	Map_Prepare();
	Respawn_ForgetSpots();
	Round_SetState(ZMState_Waiting);
	Settings_FastBuild(false);
	if (Round_CanStart())
	{
		Round_StartSetup();
	}
}

static bool Round_CanStart()
{
	return !g_bGameWaiting && CountPlayers() >= g_cvMinPlayers.IntValue;
}

void Round_StartSetup()
{
	Round_SetState(ZMState_Setup);
	g_iTimeLeft = g_cvSetupTime.IntValue;
	Settings_FastBuild(g_cvFastBuild.BoolValue);
	Special_OnSetup();
	Bots_OnSetup();
	int players;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client))
		{
			continue;
		}
		g_Player[client].infections = 0;
		g_Player[client].kills = 0;
		if (!IsPlaying(client) || !HasClass(client))
		{
			g_Player[client].role = ZMRole_None;
			continue;
		}
		Mark_Clear(client);
		g_Player[client].role = ZMRole_Human;
		Respawn_Now(client);
		players++;
	}
	Sound_All("setup");
	ChatAll("%t", "Setup", g_iTimeLeft);
	Api_Call(g_hOnSetupStart, players);
	char map[PLATFORM_MAX_PATH];
	GetCurrentMap(map, sizeof(map));
	LogMessage("Setup: %d players on %s, %d s to build.", players, map, g_iTimeLeft);
}

static void Round_Release()
{
	Settings_FastBuild(false);
	Round_SetState(ZMState_Running);
	int players;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlaying(client) && HasClass(client))
		{
			g_Player[client].role = ZMRole_Human;
			if (!IsPlayerAlive(client))
			{
				Respawn_Now(client);
			}
			players++;
		}
	}
	g_iHumansAtStart = players;
	Bots_OnRelease();
	g_iTimeLeft = Min(g_cvTimeBase.IntValue + players * g_cvTimePerHuman.IntValue + g_iHumanWins * g_cvTimePerWin.IntValue,
		g_cvTimeMax.IntValue);
	g_iTimeFull = g_iTimeLeft;
	int wanted = Config_AlphaCount(players);
	int alphas;
	while (alphas < wanted && Round_PickAlpha(players))
	{
		alphas++;
	}
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			Look_Outline(client);
		}
	}
	Sound_All("start");
	CenterAll("%t", "Released");
	Api_Call(g_hOnRoundStart, players - alphas, alphas, _, 2);
	LogMessage("Round: %d humans against %d alphas, %d s on the clock.", players - alphas, alphas, g_iTimeLeft);
}

// A random human. Engineers with a sentry are left alone while someone else can be picked.
static bool Round_PickAlpha(int players)
{
	int all[MAXPLAYERS + 1], free[MAXPLAYERS + 1];
	int allCount, freeCount;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsLivingHuman(client))
		{
			continue;
		}
		all[allCount++] = client;
		if (players <= 2 || !Buildings_HasSentry(client))
		{
			free[freeCount++] = client;
		}
	}
	if (allCount < 2)
	{
		return false;
	}
	int client = freeCount > 0 ? free[GetRandomInt(0, freeCount - 1)] : all[GetRandomInt(0, allCount - 1)];
	return Infect(client, 0, true);
}

// An admin can set any time.
void Round_AddTime(int seconds)
{
	if (g_State == ZMState_Running || g_State == ZMState_Setup)
	{
		g_iTimeLeft = Max(g_iTimeLeft + seconds, 0);
		g_iTimeFull = Max(g_iTimeFull, g_iTimeLeft);
	}
}

// Infections add time and kills take it, but the clock never goes above where it began.
void Round_ShiftTime(int seconds)
{
	if (g_State == ZMState_Running)
	{
		g_iTimeLeft = Min(Max(g_iTimeLeft + seconds, 0), g_iTimeFull);
	}
}

public Action Timer_Tick(Handle timer)
{
	switch (g_State)
	{
		case ZMState_Waiting:
		{
			if (Round_CanStart())
			{
				Round_StartSetup();
			}
		}
		case ZMState_Setup:
		{
			if (CountPlayers() < g_cvMinPlayers.IntValue)
			{
				Settings_FastBuild(false);
				Round_SetState(ZMState_Waiting);
			}
			else if (--g_iTimeLeft <= 0)
			{
				Round_Release();
			}
			else
			{
				Round_Countdown("setup");
			}
		}
		case ZMState_Running:
		{
			g_iTimeLeft = Max(g_iTimeLeft - 1, 0);
			Round_Countdown("round");
			Mark_Check();
			Bots_OnTick();
			if (g_iTimeLeft % 4 == 0)
			{
				Respawn_RecordSpots();
			}
			Round_ReviveForgotten();
			Round_Check();
		}
		case ZMState_Ended:
		{
			// The game starts the next round by itself. This is for when it does not.
			if (++g_iEndedFor == 40)
			{
				LogMessage("The game did not start a new round, so this plugin does.");
				ServerCommand("mp_restartgame 1");
			}
		}
	}
	if (g_State != ZMState_Ended)
	{
		Hud_Show();
		Hud_Tips();
	}
	return Plugin_Continue;
}

// Sounds named "round 60", "setup 10" and so on in the config.
static void Round_Countdown(const char[] phase)
{
	char moment[32];
	FormatEx(moment, sizeof(moment), "%s %d", phase, g_iTimeLeft);
	Sound_All(moment);
}

// Someone who died in a way the events did not show, or joined without spawning.
static void Round_ReviveForgotten()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlaying(client) && HasClass(client) && !IsPlayerAlive(client) && g_Player[client].respawnTimer == null)
		{
			if (g_Player[client].role == ZMRole_None)
			{
				Players_JoinLate(client);
			}
			else if (IsHuman(client))
			{
				g_Player[client].role = ZMRole_Zombie;
			}
			Respawn_Queue(client);
		}
	}
}

// In the next frame, when everything that belongs to one infection or exit is done.
void Round_QueueCheck()
{
	if (!g_bCheckQueued)
	{
		g_bCheckQueued = true;
		RequestFrame(Frame_Check);
	}
}

public void Frame_Check()
{
	g_bCheckQueued = false;
	Round_Check();
}

static void Round_Check()
{
	if (g_State != ZMState_Running)
	{
		return;
	}
	int humans = CountLivingHumans();
	if (humans == 0)
	{
		Round_End(false, "no humans left");
		return;
	}
	if (g_iTimeLeft <= 0)
	{
		Round_End(true, "time is up");
		return;
	}
	if (CountZombies() == 0)
	{
		// Zombies always come back, so this means they all left the game.
		if (!Round_PickAlpha(humans))
		{
			Round_End(true, "no zombies left");
		}
		return;
	}
	if (humans == 1 && g_iHumansAtStart > 2 && g_cvLastHuman.BoolValue)
	{
		for (int client = 1; client <= MaxClients; client++)
		{
			if (IsLivingHuman(client) && g_Player[client].role == ZMRole_Human && !g_Player[client].infecting)
			{
				Infect_SetLastHuman(client);
			}
		}
	}
}

static void Round_End(bool humansWon, const char[] reason)
{
	int survivors = CountLivingHumans();
	Bots_OnEnd(survivors);
	Special_OnEnd();
	Round_SetState(ZMState_Ended);
	if (humansWon)
	{
		g_iHumanWins++;
	}
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			Mark_Clear(client);
			Look_Outline(client);
		}
	}
	int win = CreateEntityByName("game_round_win");
	if (win != -1)
	{
		DispatchKeyValue(win, "force_map_reset", "1");
		DispatchKeyValue(win, "switch_teams", "0");
		DispatchSpawn(win);
		SetVariantInt(humansWon ? TEAM_HUMAN : TEAM_ZOMBIE);
		AcceptEntityInput(win, "SetTeam");
		AcceptEntityInput(win, "RoundWin");
	}
	Sound_All(humansWon ? "humans_win" : "zombies_win");
	CenterAll("%t", humansWon ? "Humans Win" : "Zombies Win");
	Round_ShowBest();
	Api_Call(g_hOnRoundEnd, humansWon, survivors, _, 2);
	LogMessage("Round over: %s won, %s. Survivors %d, %d s left.", humansWon ? "humans" : "zombies", reason, survivors,
		g_iTimeLeft);
}

static void Round_ShowBest()
{
	int infector, killer;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client))
		{
			continue;
		}
		if (g_Player[client].infections > g_Player[infector].infections)
		{
			infector = client;
		}
		if (g_Player[client].kills > g_Player[killer].kills)
		{
			killer = client;
		}
	}
	if (infector > 0)
	{
		ChatAll("%t", "Best Zombie", infector, g_Player[infector].infections);
	}
	if (killer > 0)
	{
		ChatAll("%t", "Best Human", killer, g_Player[killer].kills);
	}
}

// The map or another plugin ended the round.
void Round_OnGameWin()
{
	if (g_State == ZMState_Running || g_State == ZMState_Setup)
	{
		LogMessage("Round over: the game ended it.");
		Settings_FastBuild(false);
		Round_SetState(ZMState_Ended);
	}
}

static int Min(int a, int b)
{
	return a < b ? a : b;
}

static int Max(int a, int b)
{
	return a > b ? a : b;
}
