// Counts for tools/live-test.sh what the server sends about the zombies: flesh, bodies and entities.
// It also lets humans pick another class while the zombies are loose: they must stay alive.
// Only the test loads this plugin. It is not part of a release.
#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <tf2_stocks>

public Plugin myinfo = { name = "Zombie Mod look test", author = "titan.tf", description = "Counts bodies", version = "1.0", url = "" };

public void OnPluginStart()
{
	HookEvent("player_death", Event_Death);
	CreateTimer(10.0, Timer_Count, _, TIMER_REPEAT);
}

public void Event_Death(Event event, const char[] name, bool dontBroadcast)
{
	RequestFrame(Frame_Body, event.GetInt("userid"));
}

public void Frame_Body(any userid)
{
	int client = GetClientOfUserId(userid);
	int body = client > 0 ? GetEntPropEnt(client, Prop_Send, "m_hRagdoll") : -1;
	if (body > MaxClients && Flesh(client) != -1)
	{
		bool head = GetEntProp(body, Prop_Send, "m_iDamageCustom") == TF_CUSTOM_HEADSHOT_DECAPITATION;
		LogMessage("Body: %s", GetEntProp(body, Prop_Send, "m_bGib") ? "broke apart" : head ? "lost its head" : "whole");
	}
}

// Forward of Zombie Mod: the zombies are loose.
public void ZM_OnRoundStart(int humans, int alphas)
{
	CreateTimer(3.0, Timer_PickClass, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_PickClass(Handle timer)
{
	static const char names[][] = { "", "scout", "sniper", "soldier", "demoman", "medic", "heavyweapons", "pyro", "spy", "engineer" };
	int tried;
	for (int client = 1; client <= MaxClients && tried < 3; client++)
	{
		if (!IsClientInGame(client) || !IsPlayerAlive(client) || TF2_GetClientTeam(client) != TFTeam_Blue)
		{
			continue;
		}
		tried++;
		TFClassType before = TF2_GetPlayerClass(client);
		int pick = view_as<int>(before) % 9 + 1;
		FakeClientCommand(client, tried == 2 ? "join_class %s" : "joinclass %s", names[pick]);
		bool kept = IsPlayerAlive(client) && TF2_GetPlayerClass(client) == before && TF2_GetClientTeam(client) == TFTeam_Blue;
		bool later = GetEntProp(client, Prop_Send, "m_iDesiredPlayerClass") == pick;
		LogMessage("Class pick: %s, %s", kept ? "human stayed" : "human lost", later ? "class waits" : "class forgotten");
	}
	return Plugin_Stop;
}

public Action Timer_Count(Handle timer)
{
	int zombies, dressed, entities;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client) && GetEntProp(client, Prop_Send, "m_bForcedSkin"))
		{
			zombies++;
			int flesh = Flesh(client);
			if (flesh != -1 && GetEntPropEnt(flesh, Prop_Data, "m_pParent") == client && GetEntProp(flesh, Prop_Send, "m_fEffects") & 1)
			{
				dressed++;		// On the skeleton of its zombie
			}
		}
	}
	for (int entity = 0; entity < GetMaxEntities(); entity++)
	{
		entities += IsValidEdict(entity) ? 1 : 0;
	}
	LogMessage("Look: %d zombies, %d with flesh, %d entities", zombies, dressed, entities);
	return Plugin_Continue;
}

static int Flesh(int client)
{
	int item = -1;
	char model[PLATFORM_MAX_PATH];
	while ((item = FindEntityByClassname(item, "tf_wearable")) != -1)
	{
		GetEntPropString(item, Prop_Data, "m_ModelName", model, sizeof(model));
		if (StrContains(model, "_zombie.mdl") != -1 && GetEntPropEnt(item, Prop_Send, "m_hOwnerEntity") == client)
		{
			return item;
		}
	}
	return -1;
}
