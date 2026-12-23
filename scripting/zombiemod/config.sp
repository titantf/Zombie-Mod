// configs/zombiemod.cfg: classes, stats, weapons, alphas and sounds.

enum struct ClassStats
{
	int humanHealth;
	float humanSpeed;
	int zombieHealth;
	float zombieSpeed;
}

enum struct Stat
{
	char name[64];
	float value;
}

enum struct AlphaStep
{
	int players;	// From this many players on
	int alphas;
}

// What the game itself gives each class, in TF2's own class order.
static const int g_iGameHealth[] = { 0, 125, 125, 200, 175, 150, 300, 175, 125, 125 };
static const float g_flGameSpeed[] = { 0.0, 400.0, 300.0, 240.0, 280.0, 320.0, 230.0, 300.0, 320.0, 300.0 };

ClassStats g_Class[sizeof(g_sClassNames)];
StringMap g_hWeapons;		// "human 60" or "zombie 44" -> "classname index"
StringMap g_hZombieKeeps;	// Weapon class names zombies may use next to their melee weapon
StringMap g_hSounds;		// Moment -> ArrayList of sound paths
static ArrayList g_hAlphas;

int Config_GameHealth(TFClassType class)
{
	return g_iGameHealth[view_as<int>(class)];
}

float Config_GameSpeed(TFClassType class)
{
	return g_flGameSpeed[view_as<int>(class)];
}

static void Config_Clear()
{
	Config_DeleteLists(g_hStats);
	Config_DeleteLists(g_hSounds);
	delete g_hStats;
	delete g_hSounds;
	delete g_hWeapons;
	delete g_hZombieKeeps;
	delete g_hAlphas;
	g_hStats = new StringMap();
	g_hSounds = new StringMap();
	g_hWeapons = new StringMap();
	g_hZombieKeeps = new StringMap();
	g_hAlphas = new ArrayList(sizeof(AlphaStep));
	for (int i = 0; i < sizeof(g_Class); i++)
	{
		g_Class[i].humanHealth = g_iGameHealth[i];
		g_Class[i].zombieHealth = g_iGameHealth[i];
		g_Class[i].humanSpeed = g_flGameSpeed[i];
		g_Class[i].zombieSpeed = g_flGameSpeed[i];
	}
}

static void Config_DeleteLists(StringMap map)
{
	if (map == null)
	{
		return;
	}
	StringMapSnapshot keys = map.Snapshot();
	for (int i = 0; i < keys.Length; i++)
	{
		char key[64];
		keys.GetKey(i, key, sizeof(key));
		ArrayList list;
		if (map.GetValue(key, list))
		{
			delete list;
		}
	}
	delete keys;
}

void Config_Load()
{
	Config_Clear();
	char path[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, path, sizeof(path), "configs/zombiemod.cfg");
	KeyValues kv = new KeyValues("ZombieMod");
	if (!kv.ImportFromFile(path))
	{
		LogError("Could not read %s. The mode runs with the game's own classes and weapons.", path);
		delete kv;
		return;
	}
	Config_LoadClasses(kv);
	Config_LoadStats(kv);
	Config_LoadWeapons(kv);
	Config_LoadAlphas(kv);
	Config_LoadSounds(kv);
	delete kv;
}

static void Config_LoadClasses(KeyValues kv)
{
	kv.Rewind();
	if (!kv.JumpToKey("classes"))
	{
		return;
	}
	for (int i = 1; i < sizeof(g_Class); i++)
	{
		if (!kv.JumpToKey(g_sClassNames[i]))
		{
			continue;
		}
		g_Class[i].humanHealth = kv.GetNum("human_health", g_Class[i].humanHealth);
		g_Class[i].zombieHealth = kv.GetNum("zombie_health", g_Class[i].zombieHealth);
		g_Class[i].humanSpeed = kv.GetFloat("human_speed", g_Class[i].humanSpeed);
		g_Class[i].zombieSpeed = kv.GetFloat("zombie_speed", g_Class[i].zombieSpeed);
		kv.GoBack();
	}
}

static void Config_LoadStats(KeyValues kv)
{
	kv.Rewind();
	if (!kv.JumpToKey("stats") || !kv.GotoFirstSubKey())
	{
		return;
	}
	do
	{
		char group[64];
		kv.GetSectionName(group, sizeof(group));
		ArrayList list = new ArrayList(sizeof(Stat));
		if (kv.GotoFirstSubKey(false))
		{
			do
			{
				Stat stat;
				kv.GetSectionName(stat.name, sizeof(Stat::name));
				stat.value = kv.GetFloat(NULL_STRING);
				list.PushArray(stat);
			}
			while (kv.GotoNextKey(false));
			kv.GoBack();
		}
		g_hStats.SetValue(group, list);
	}
	while (kv.GotoNextKey());
}

static void Config_LoadWeapons(KeyValues kv)
{
	static const char sides[][] = { "human", "zombie" };
	for (int i = 0; i < sizeof(sides); i++)
	{
		kv.Rewind();
		if (!kv.JumpToKey("weapons") || !kv.JumpToKey(sides[i]) || !kv.GotoFirstSubKey(false))
		{
			continue;
		}
		do
		{
			char index[16], key[32], item[64];
			kv.GetSectionName(index, sizeof(index));
			kv.GetString(NULL_STRING, item, sizeof(item));
			FormatEx(key, sizeof(key), "%s %s", sides[i], index);
			g_hWeapons.SetString(key, item);
		}
		while (kv.GotoNextKey(false));
	}
	kv.Rewind();
	if (kv.JumpToKey("weapons") && kv.JumpToKey("zombie_keeps") && kv.GotoFirstSubKey(false))
	{
		do
		{
			char class[64];
			kv.GetSectionName(class, sizeof(class));
			if (kv.GetNum(NULL_STRING) != 0)
			{
				g_hZombieKeeps.SetValue(class, true);
			}
		}
		while (kv.GotoNextKey(false));
	}
}

static void Config_LoadAlphas(KeyValues kv)
{
	kv.Rewind();
	if (!kv.JumpToKey("alphas") || !kv.GotoFirstSubKey(false))
	{
		return;
	}
	do
	{
		char players[16];
		AlphaStep step;
		kv.GetSectionName(players, sizeof(players));
		step.players = StringToInt(players);
		step.alphas = kv.GetNum(NULL_STRING);
		g_hAlphas.PushArray(step);
	}
	while (kv.GotoNextKey(false));
}

static void Config_LoadSounds(KeyValues kv)
{
	kv.Rewind();
	if (!kv.JumpToKey("sounds") || !kv.GotoFirstSubKey())
	{
		return;
	}
	do
	{
		char moment[64];
		kv.GetSectionName(moment, sizeof(moment));
		ArrayList list = new ArrayList(ByteCountToCells(PLATFORM_MAX_PATH));
		if (kv.GotoFirstSubKey(false))
		{
			do
			{
				char path[PLATFORM_MAX_PATH];
				kv.GetString(NULL_STRING, path, sizeof(path));
				list.PushString(path);
			}
			while (kv.GotoNextKey(false));
			kv.GoBack();
		}
		g_hSounds.SetValue(moment, list);
	}
	while (kv.GotoNextKey());
}

// How many alphas start a round. At least one human always stays.
int Config_AlphaCount(int players)
{
	int alphas = 1, from = -1;
	for (int i = 0; i < g_hAlphas.Length; i++)
	{
		AlphaStep step;
		g_hAlphas.GetArray(i, step);
		if (players >= step.players && step.players > from)
		{
			from = step.players;
			alphas = step.alphas;
		}
	}
	if (alphas < 1)
	{
		alphas = 1;
	}
	return alphas < players ? alphas : players - 1;
}
