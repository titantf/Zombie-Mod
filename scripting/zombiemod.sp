// Zombie Mod for Team Fortress 2: humans against zombies, with infection.
// Copyright (C) titan.tf. Licensed under the GNU General Public License v3.0.
//
// This file loads the modules and passes the game's events on to them.
// scripting/zombiemod/ holds one file for each part of the mode.

#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <tf2>
#include <tf2_stocks>
#undef REQUIRE_PLUGIN		// This plugin is the library itself
#include <zombiemod>
#define REQUIRE_PLUGIN
#tryinclude <titan_build>

#if defined TITAN_BUILD_VERSION
	#define PLUGIN_VERSION TITAN_BUILD_VERSION
#else
	#define PLUGIN_VERSION "dev"
#endif

#include "zombiemod/attributes.sp"
#include "zombiemod/globals.sp"
#include "zombiemod/settings.sp"
#include "zombiemod/config.sp"
#include "zombiemod/chat.sp"
#include "zombiemod/sound.sp"
#include "zombiemod/api.sp"
#include "zombiemod/map.sp"
#include "zombiemod/look.sp"
#include "zombiemod/death.sp"
#include "zombiemod/buildings.sp"
#include "zombiemod/weapons.sp"
#include "zombiemod/classes.sp"
#include "zombiemod/mark.sp"
#include "zombiemod/respawn.sp"
#include "zombiemod/infect.sp"
#include "zombiemod/damage.sp"
#include "zombiemod/effects.sp"
#include "zombiemod/abilities.sp"
#include "zombiemod/special.sp"
#include "zombiemod/hud.sp"
#include "zombiemod/navmesh.sp"
#include "zombiemod/botmove.sp"
#include "zombiemod/bots.sp"
#include "zombiemod/round.sp"
#include "zombiemod/players.sp"
#include "zombiemod/commands.sp"

public Plugin myinfo =
{
	name = "Zombie Mod",
	author = "myst, titan.tf",
	description = "Humans against zombies: survive the infection until the time runs out",
	version = PLUGIN_VERSION,
	url = "https://github.com/titantf/Zombie-Mod"
};

public APLRes AskPluginLoad2(Handle self, bool late, char[] error, int length)
{
	if (GetEngineVersion() != Engine_TF2)
	{
		strcopy(error, length, "Zombie Mod runs on Team Fortress 2 only");
		return APLRes_Failure;
	}
	Api_Create();
	return APLRes_Success;
}

public void OnPluginStart()
{
	LoadTranslations("common.phrases");
	LoadTranslations("zombiemod.phrases");
	Settings_Create();
	Look_Init();
	Hud_Init();
	Commands_Create();
	Players_HookEvents();
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			OnClientPutInServer(client);
		}
	}
}

public void OnMapStart()
{
	Look_OnMapStart();
	Effects_Prepare();
	Ability_OnMapStart();
	Round_OnMapStart();
	Bots_OnMapStart();
}

public void OnConfigsExecuted()
{
	Config_Load();
	Sound_Prepare();
	Round_SetEnabled(g_cvEnabled.BoolValue);
}

public void OnMapEnd()
{
	Round_OnMapEnd();
}

public void OnPluginEnd()
{
	Round_SetEnabled(false);
}

public void TF2_OnWaitingForPlayersStart()
{
	g_bGameWaiting = true;
}

public void TF2_OnWaitingForPlayersEnd()
{
	g_bGameWaiting = false;
}

public void OnClientPutInServer(int client)
{
	Players_Reset(client);
	SDKHook(client, SDKHook_OnTakeDamage, Damage_OnTake);
	SDKHook(client, SDKHook_OnTakeDamagePost, Damage_OnTakePost);
	SDKHook(client, SDKHook_WeaponCanSwitchTo, Weapons_CanSwitchTo);
	SDKHook(client, SDKHook_WeaponEquipPost, Weapons_OnEquip);
}

public void OnClientDisconnect(int client)
{
	Players_Reset(client);
	Round_QueueCheck();
}

public void TF2_OnConditionAdded(int client, TFCond condition)
{
	Look_OnCondition(client, condition);
}

public void TF2_OnConditionRemoved(int client, TFCond condition)
{
	Look_OnCondition(client, condition);
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon, int &subtype,
	int &cmdnum, int &tickcount, int &seed, int mouse[2])
{
	if (!IsFakeClient(client))
	{
		return Special_Buttons(client, buttons) ? Plugin_Changed : Plugin_Continue;
	}
	return BotMove_Run(client, buttons, vel, angles);
}
