// The plugin's own settings, and the game settings it borrows while it runs.

ConVar g_cvEnabled;
ConVar g_cvMinPlayers;
ConVar g_cvSetupTime;
ConVar g_cvTimeBase;
ConVar g_cvTimePerHuman;
ConVar g_cvTimePerWin;
ConVar g_cvTimeMax;
ConVar g_cvTimePerInfection;
ConVar g_cvTimePerKill;
ConVar g_cvHealPerKill;
ConVar g_cvMark;
ConVar g_cvMarkHeal;
ConVar g_cvRespawnTime;
ConVar g_cvRespawnNear;
ConVar g_cvRespawnNearBots;
ConVar g_cvBotFighters;
ConVar g_cvBots;
ConVar g_cvBotEngineers;
ConVar g_cvBotBalance;
ConVar g_cvSpecials;
ConVar g_cvLastHuman;
ConVar g_cvOutline;
ConVar g_cvZombieLook;
ConVar g_cvZombieGibs;
ConVar g_cvZombieHeads;
ConVar g_cvAlphaScale;
ConVar g_cvAlphaMinHealth;
ConVar g_cvAlphaSpawn;
ConVar g_cvFastBuild;
ConVar g_cvMaxSentries;
ConVar g_cvSelfDamage;
ConVar g_cvTauntKills;
ConVar g_cvOpenDoors;
ConVar g_cvTips;

// Game settings the mode needs. The value from before comes back when it stops.
static const char g_sGameCvars[][] =
{
	"mp_autoteambalance", "mp_teams_unbalance_limit", "mp_scrambleteams_auto", "mp_stalemate_enable",
	"mp_stalemate_at_timelimit", "tf_arena_use_queue", "tf_dropped_weapon_lifetime",
	"tf_bot_keep_class_after_death",
	"tf_cheapobjects", "tf_fastbuild", "tf_obj_upgrade_per_hit"
};
static const char g_sGameValues[][] =
{
	"0", "0", "0", "0",
	"0", "0", "0",
	"1",
	"", "", ""			// Changed during the setup only
};
static char g_sGameBefore[sizeof(g_sGameCvars)][32];
static bool g_bBorrowed;

void Settings_Create()
{
	CreateConVar("zm_version", PLUGIN_VERSION, "Zombie Mod version", FCVAR_NOTIFY | FCVAR_DONTRECORD);
	g_cvEnabled = CreateConVar("zm_enabled", "1", "Turn Zombie Mod on or off.", _, true, 0.0, true, 1.0);
	g_cvMinPlayers = CreateConVar("zm_min_players", "2", "Players needed to start a round. Bots count.", _, true, 2.0);
	g_cvSetupTime = CreateConVar("zm_setup_time", "60", "Seconds the humans get to build before the zombies are let loose.", _, true, 5.0);
	g_cvTimeBase = CreateConVar("zm_time_base", "120", "Seconds every round has.", _, true, 10.0);
	g_cvTimePerHuman = CreateConVar("zm_time_per_human", "10", "Extra seconds for each human at the start.", _, true, 0.0);
	g_cvTimePerWin = CreateConVar("zm_time_per_win", "12", "Extra seconds for each round the humans already won on this map.", _, true, 0.0);
	g_cvTimeMax = CreateConVar("zm_time_max", "600", "Longest round in seconds.", _, true, 10.0);
	g_cvTimePerInfection = CreateConVar("zm_time_per_infection", "5", "Seconds added to the round when a human is infected.", _, true, 0.0);
	g_cvTimePerKill = CreateConVar("zm_time_per_kill", "1", "Seconds taken off the round when a zombie is killed.", _, true, 0.0);
	g_cvHealPerKill = CreateConVar("zm_heal_per_kill", "20", "Health a human gets for killing a zombie.", _, true, 0.0);
	g_cvMark = CreateConVar("zm_mark", "1", "1: the first zombie hit marks a human and the second one infects. 0: the first hit infects.", _, true, 0.0, true, 1.0);
	g_cvMarkHeal = CreateConVar("zm_mark_heal", "0.75", "Part of the full health a marked human must heal to, to lose the mark.", _, true, 0.1, true, 1.0);
	g_cvRespawnTime = CreateConVar("zm_respawn_time", "5", "Seconds before a dead zombie comes back.", _, true, 0.1);
	g_cvRespawnNear = CreateConVar("zm_respawn_near", "0.2", "Chance that a zombie comes back where humans were a while ago. Never for alphas.", _, true, 0.0, true, 1.0);
	g_cvRespawnNearBots = CreateConVar("zm_respawn_near_bots", "1.0", "The same chance for zombie bots, alphas too. With zm_bots they come back a short walk away, out of sight of every human.", _, true, 0.0, true, 1.0);
	g_cvBotFighters = CreateConVar("zm_bot_fighters", "1", "Zombie bots only play classes that run at the humans (no Engineer, Medic, Sniper or Spy).", _, true, 0.0, true, 1.0);
	g_cvBots = CreateConVar("zm_bots", "1", "Human bots spread out over the classes, build and hold one place together, and zombie bots hunt them. 0: TF2's own bots.", _, true, 0.0, true, 1.0);
	g_cvBotEngineers = CreateConVar("zm_bot_engineers", "3", "Most Engineers among the humans that bots fill up to. Never more than zm_max_sentries.", _, true, 0.0);
	g_cvBotBalance = CreateConVar("zm_bot_balance", "1", "Zombie bots push harder while the humans have it easy and after a round they won, and less in the other case. They come back sooner and closer, and hits by bots and their sentries hurt them less. Hits by real players always count in full.", _, true, 0.0, true, 1.0);
	g_cvSpecials = CreateConVar("zm_specials", "1", "Some dead zombies come back as a special one, with an ability of its own. configs/zombiemod.cfg has the numbers. 0: never.", _, true, 0.0, true, 1.0);
	g_cvLastHuman = CreateConVar("zm_last_human", "1", "Make the last human stronger.", _, true, 0.0, true, 1.0);
	g_cvOutline = CreateConVar("zm_outline", "2", "Show humans through walls. 0: never, 1: the last human only, 2: every human who is not cloaked or disguised.", _, true, 0.0, true, 2.0);
	g_cvZombieLook = CreateConVar("zm_zombie_look", "1", "Give zombies TF2's zombie skins with flesh and bones, and Halloween voices.", _, true, 0.0, true, 1.0);
	g_cvZombieGibs = CreateConVar("zm_zombie_gibs", "1", "Explosions break zombies apart.", _, true, 0.0, true, 1.0);
	g_cvZombieHeads = CreateConVar("zm_zombie_heads", "1", "Headshots take the head off a zombie.", _, true, 0.0, true, 1.0);
	g_cvAlphaScale = CreateConVar("zm_alpha_scale", "1.1", "Size of an alpha.", _, true, 0.5, true, 2.0);
	g_cvAlphaMinHealth = CreateConVar("zm_alpha_min_health", "400", "Lowest full health of an alpha. It grows with the number of humans.", _, true, 1.0);
	g_cvAlphaSpawn = CreateConVar("zm_alpha_spawn", "1", "Alphas start at the zombies' spawn. 0: nobody, they turn where they stand. 1: only bots. 2: everyone.", _, true, 0.0, true, 2.0);
	g_cvFastBuild = CreateConVar("zm_fast_build", "1", "Buildings are cheap, quick and fully upgraded by a single hit during the setup.", _, true, 0.0, true, 1.0);
	g_cvMaxSentries = CreateConVar("zm_max_sentries", "3", "Sentry guns the humans can have at one time. 0: no limit.", _, true, 0.0);
	g_cvSelfDamage = CreateConVar("zm_self_damage", "0", "Players hurt themselves with their own explosions.", _, true, 0.0, true, 1.0);
	g_cvTauntKills = CreateConVar("zm_taunt_kills", "0", "Taunts can kill.", _, true, 0.0, true, 1.0);
	g_cvOpenDoors = CreateConVar("zm_open_doors", "1", "Open the doors and gates of the map for the whole round.", _, true, 0.0, true, 1.0);
	g_cvTips = CreateConVar("zm_tips", "60", "Seconds between two tips in the chat. 0: no tips.", _, true, 0.0);
	AutoExecConfig(true, "zombiemod");
	g_cvEnabled.AddChangeHook(Settings_OnEnabled);
}

public void Settings_OnEnabled(ConVar convar, const char[] before, const char[] after)
{
	if (g_hStats != null)	// Before the first map start, OnConfigsExecuted does it
	{
		Round_SetEnabled(convar.BoolValue);
	}
}

void Settings_BorrowGame()
{
	if (g_bBorrowed)
	{
		return;
	}
	g_bBorrowed = true;
	for (int i = 0; i < sizeof(g_sGameCvars); i++)
	{
		ConVar convar = FindConVar(g_sGameCvars[i]);
		if (convar == null)
		{
			continue;
		}
		convar.GetString(g_sGameBefore[i], sizeof(g_sGameBefore[]));
		if (g_sGameValues[i][0] != '\0')
		{
			convar.SetString(g_sGameValues[i]);
		}
	}
}

void Settings_ReturnGame()
{
	if (!g_bBorrowed)
	{
		return;
	}
	g_bBorrowed = false;
	for (int i = 0; i < sizeof(g_sGameCvars); i++)
	{
		ConVar convar = FindConVar(g_sGameCvars[i]);
		if (convar != null)
		{
			convar.SetString(g_sGameBefore[i]);
		}
	}
}

void Settings_FastBuild(bool fast)
{
	if (!g_bBorrowed)
	{
		return;
	}
	for (int i = 0; i < sizeof(g_sGameCvars); i++)
	{
		if (g_sGameValues[i][0] != '\0')
		{
			continue;
		}
		ConVar convar = FindConVar(g_sGameCvars[i]);
		if (convar == null)
		{
			continue;
		}
		if (!fast)
		{
			convar.SetString(g_sGameBefore[i]);
		}
		else
		{
			convar.SetString(StrEqual(g_sGameCvars[i], "tf_obj_upgrade_per_hit") ? "200" : "1");
		}
	}
}
