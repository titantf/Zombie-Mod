// Measures for tools/live-test.sh how long the bots stand still while the zombies are loose, and which human bots run at
// zombies. It only looks at the players, so it measures every version of Zombie Mod, and TF2's own bots, in the same way.
// Only the test loads this plugin. It is not part of a release.
#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <tf2_stocks>

#define STEP 0.5			// Seconds between two looks
#define STILL 60.0			// Moved less than this: still in the same place
#define LONG 10.0			// Seconds that are too many
#define CLOSE 450.0			// A zombie this close is a close one

public Plugin myinfo = { name = "Zombie Mod still test", author = "titan.tf", description = "Finds bots that stand still", version = "1.0", url = "" };

static float g_fPlace[MAXPLAYERS + 1][3];
static float g_fStill[MAXPLAYERS + 1];
static float g_fLast[MAXPLAYERS + 1][3];
static bool g_bWas[MAXPLAYERS + 1];
static bool g_bRunning;
static float g_fAlive[2], g_fStood[2];		// Zombies, humans: seconds of all bots together
static int g_iLong[2], g_iPushed[2], g_iShown;
static int g_iCloseLooks, g_iToward, g_iMelee, g_iDeaths, g_iDeathsNear;

public void OnPluginStart()
{
	HookEvent("player_death", Event_Death, EventHookMode_Pre);
	CreateTimer(STEP, Timer_Look, _, TIMER_REPEAT);
}

public void ZM_OnRoundStart(int humans, int alphas)
{
	g_bRunning = true;
	g_iShown = g_iCloseLooks = g_iToward = g_iMelee = g_iDeaths = g_iDeathsNear = 0;
	for (int i = 0; i < 2; i++)
	{
		g_fAlive[i] = g_fStood[i] = 0.0;
		g_iLong[i] = g_iPushed[i] = 0;
	}
	for (int client = 1; client <= MaxClients; client++)
	{
		g_bWas[client] = false;
	}
}

public void ZM_OnRoundEnd(bool humansWon, int survivors)
{
	g_bRunning = false;
	static const char sides[][] = { "zombies", "humans" };
	for (int i = 0; i < 2; i++)
	{
		LogMessage("Still: %s %.0f%% of %.0f s, %d times over %.0f s, %d of these while trying to walk", sides[i],
			g_fAlive[i] > 0.0 ? g_fStood[i] / g_fAlive[i] * 100.0 : 0.0, g_fAlive[i], g_iLong[i], LONG, g_iPushed[i]);
	}
	LogMessage("Charge: %d of %d looks at a close zombie show a human bot going toward it, %d of them with a melee weapon out. %d human bots lost, %d of them within 150 units of a zombie",
		g_iToward, g_iCloseLooks, g_iMelee, g_iDeaths, g_iDeathsNear);
}

public void Event_Death(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (g_bRunning && client > 0 && IsFakeClient(client) && g_bWas[client] && TF2_GetClientTeam(client) == TFTeam_Blue)
	{
		float origin[3], there[3];
		GetClientAbsOrigin(client, origin);
		g_iDeaths++;
		g_iDeathsNear += Nearest(client, origin, there) < 150.0 ? 1 : 0;
	}
}

public Action Timer_Look(Handle timer)
{
	if (!g_bRunning)
	{
		return Plugin_Continue;
	}
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || !IsFakeClient(client) || !IsPlayerAlive(client) || GetClientTeam(client) < 2)
		{
			g_bWas[client] = false;
			continue;
		}
		float origin[3], there[3];
		GetClientAbsOrigin(client, origin);
		int side = TF2_GetClientTeam(client) == TFTeam_Blue ? 1 : 0;
		float enemy = Nearest(client, origin, there);
		if (!g_bWas[client])
		{
			g_bWas[client] = true;
			g_fPlace[client] = origin;
			g_fLast[client] = origin;
			g_fStill[client] = 0.0;
			continue;
		}
		if (side == 1 && enemy < CLOSE)
		{
			Charge(client, origin, there);
		}
		g_fLast[client] = origin;
		g_fAlive[side] += STEP;
		bool busy = side == 0 && (enemy < 150.0 || NearBuilding(origin));
		if (busy || GetVectorDistance(origin, g_fPlace[client]) > STILL)
		{
			g_fPlace[client] = origin;
			g_fStill[client] = 0.0;
			continue;
		}
		g_fStill[client] += STEP;
		g_fStood[side] += g_fStill[client] > 2.0 ? STEP : 0.0;
		if (g_fStill[client] == LONG)
		{
			bool pushes = (GetClientButtons(client) & (IN_FORWARD | IN_BACK | IN_MOVELEFT | IN_MOVERIGHT)) != 0;
			g_iLong[side]++;
			g_iPushed[side] += pushes ? 1 : 0;
			if (side == 0 && g_iShown++ < 15)
			{
				LogMessage("Still: a zombie (class %d) %s at %.0f %.0f %.0f, %.0f units from the nearest human", TF2_GetPlayerClass(client),
					pushes ? "tries to walk" : "stands", origin[0], origin[1], origin[2], enemy);
			}
		}
	}
	return Plugin_Continue;
}

// Did this human bot get closer by its own steps? The zombie is taken where it is now, so its run does not count.
static void Charge(int client, const float origin[3], const float there[3])
{
	g_iCloseLooks++;
	if (GetVectorDistance(g_fLast[client], there) - GetVectorDistance(origin, there) > 60.0)
	{
		g_iToward++;
		int weapon = GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon");
		g_iMelee += weapon != -1 && weapon == GetPlayerWeaponSlot(client, TFWeaponSlot_Melee) ? 1 : 0;
	}
}

static float Nearest(int client, const float origin[3], float there[3])
{
	float nearest = 99999.0;
	for (int other = 1; other <= MaxClients; other++)
	{
		if (other == client || !IsClientInGame(other) || !IsPlayerAlive(other) || GetClientTeam(other) < 2
			|| GetClientTeam(other) == GetClientTeam(client))
		{
			continue;
		}
		float place[3];
		GetClientAbsOrigin(other, place);
		float distance = GetVectorDistance(origin, place);
		if (distance < nearest)
		{
			nearest = distance;
			there = place;
		}
	}
	return nearest;
}

static bool NearBuilding(const float origin[3])
{
	static const char classes[][] = { "obj_sentrygun", "obj_dispenser", "obj_teleporter" };
	for (int i = 0; i < sizeof(classes); i++)
	{
		int building = -1;
		while ((building = FindEntityByClassname(building, classes[i])) != -1)
		{
			float place[3];
			GetEntPropVector(building, Prop_Send, "m_vecOrigin", place);
			if (GetVectorDistance(origin, place) < 130.0)
			{
				return true;
			}
		}
	}
	return false;
}
