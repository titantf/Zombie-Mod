// Turns any map into a survival arena for the round: no objectives, no spawn rooms, no
// closed gates. The game puts everything back at the next round, so this runs every round.

static const char g_sObjectives[][] =
{
	"trigger_capture_area", "func_capturezone", "item_teamflag", "tf_logic_koth", "tf_logic_arena",
	"tf_logic_hybrid_ctf_cp", "team_train_watcher", "func_regenerate", "func_respawnroom",
	"func_respawnroomvisualizer"
};

// Moving door props of the game's own spawn rooms and gates.
static const char g_sDoorModels[][] =
{
	"door_slide", "door_grate", "main_entrance_door", "roller_door", "spawn_door", "garage_door"
};

static int g_iGameTypeBefore = -1;

void Map_Prepare()
{
	int removed = Map_RemoveObjectives();
	int doors;
	if (g_cvOpenDoors.BoolValue)
	{
		doors = Map_OpenDoors();
	}
	bool setup = Map_EndTimers();
	Map_ClearGameType();
	LogMessage("Map ready: %d objective and spawn room entities and %d doors out of the way%s.", removed, doors,
		setup ? ", the map's own setup time ended" : "");
}

static int Map_RemoveObjectives()
{
	int removed;
	for (int i = 0; i < sizeof(g_sObjectives); i++)
	{
		int entity = -1;
		while ((entity = FindEntityByClassname(entity, g_sObjectives[i])) != -1)
		{
			RemoveEntity(entity);
			removed++;
		}
	}
	return removed;
}

// Gates open when the map's own setup ends, so that is what the map gets told. The game itself has to know too: only
// the timer ends its setup time, and bots hold their fire for as long as that lasts. True when it was on.
static bool Map_EndTimers()
{
	int entity = -1;
	while ((entity = FindEntityByClassname(entity, "team_round_timer")) != -1)
	{
		FireEntityOutput(entity, "OnSetupFinished");
		RemoveEntity(entity);
	}
	bool setup = GameRules_GetProp("m_bInSetup") != 0;
	if (setup)
	{
		GameRules_SetProp("m_bInSetup", 0);
	}
	return setup;
}

static int Map_OpenDoors()
{
	int doors, entity = -1;
	while ((entity = FindEntityByClassname(entity, "func_door")) != -1)
	{
		RemoveEntity(entity);
		doors++;
	}
	entity = -1;
	while ((entity = FindEntityByClassname(entity, "func_door_rotating")) != -1)
	{
		AcceptEntityInput(entity, "Unlock");
		AcceptEntityInput(entity, "Open");
		doors++;
	}
	entity = -1;
	while ((entity = FindEntityByClassname(entity, "prop_dynamic")) != -1)
	{
		char model[PLATFORM_MAX_PATH];
		GetEntPropString(entity, Prop_Data, "m_ModelName", model, sizeof(model));
		for (int i = 0; i < sizeof(g_sDoorModels); i++)
		{
			if (StrContains(model, g_sDoorModels[i], false) != -1)
			{
				RemoveEntity(entity);
				doors++;
				break;
			}
		}
	}
	entity = -1;
	while ((entity = FindEntityByClassname(entity, "func_areaportal")) != -1)
	{
		AcceptEntityInput(entity, "Open");
	}
	return doors;
}

// Without a game type the game has no objective of its own, and bots hunt the enemy team.
static void Map_ClearGameType()
{
	int type = GameRules_GetProp("m_nGameType");
	if (type != 0)
	{
		g_iGameTypeBefore = type;
		GameRules_SetProp("m_nGameType", 0);
	}
	GameRules_SetProp("m_bPlayingKoth", 0);
}

void Map_Forget()
{
	g_iGameTypeBefore = -1;
}

void Map_Restore()
{
	if (g_iGameTypeBefore != -1)
	{
		GameRules_SetProp("m_nGameType", g_iGameTypeBefore);
		g_iGameTypeBefore = -1;
	}
}
