// Natives and forwards of scripting/include/zombiemod.inc.

GlobalForward g_hOnSetupStart;
GlobalForward g_hOnRoundStart;
GlobalForward g_hOnAlphaChosen;
GlobalForward g_hOnInfected;
GlobalForward g_hOnAlphaDamaged;
GlobalForward g_hOnZombieKilled;
GlobalForward g_hOnLastHuman;
GlobalForward g_hOnRoundEnd;
GlobalForward g_hOnSpecial;
GlobalForward g_hOnSpecialUsed;

void Api_Create()
{
	RegPluginLibrary("zombiemod");
	CreateNative("ZM_GetState", Native_GetState);
	CreateNative("ZM_GetRole", Native_GetRole);
	CreateNative("ZM_IsMarked", Native_IsMarked);
	CreateNative("ZM_GetTimeLeft", Native_GetTimeLeft);
	CreateNative("ZM_Infect", Native_Infect);
	CreateNative("ZM_GetSpecial", Native_GetSpecial);
	CreateNative("ZM_SetSpecial", Native_SetSpecial);
	g_hOnSetupStart = new GlobalForward("ZM_OnSetupStart", ET_Ignore, Param_Cell);
	g_hOnRoundStart = new GlobalForward("ZM_OnRoundStart", ET_Ignore, Param_Cell, Param_Cell);
	g_hOnAlphaChosen = new GlobalForward("ZM_OnAlphaChosen", ET_Ignore, Param_Cell);
	g_hOnInfected = new GlobalForward("ZM_OnInfected", ET_Ignore, Param_Cell, Param_Cell);
	g_hOnAlphaDamaged = new GlobalForward("ZM_OnAlphaDamaged", ET_Ignore, Param_Cell, Param_Cell, Param_Any);
	g_hOnZombieKilled = new GlobalForward("ZM_OnZombieKilled", ET_Ignore, Param_Cell, Param_Cell, Param_Cell);
	g_hOnLastHuman = new GlobalForward("ZM_OnLastHuman", ET_Ignore, Param_Cell);
	g_hOnRoundEnd = new GlobalForward("ZM_OnRoundEnd", ET_Ignore, Param_Cell, Param_Cell);
	g_hOnSpecial = new GlobalForward("ZM_OnSpecial", ET_Ignore, Param_Cell, Param_Cell);
	g_hOnSpecialUsed = new GlobalForward("ZM_OnSpecialUsed", ET_Ignore, Param_Cell, Param_Cell);
}

// The first parameter as a client, or 0 (always an empty player) after an error.
static int Api_Client()
{
	int client = GetNativeCell(1);
	if (client < 1 || client > MaxClients)
	{
		ThrowNativeError(SP_ERROR_NATIVE, "Client index %d is invalid", client);
		return 0;
	}
	return client;
}

public any Native_GetState(Handle plugin, int params)
{
	return g_State;
}

public any Native_GetRole(Handle plugin, int params)
{
	return g_Player[Api_Client()].role;
}

public any Native_IsMarked(Handle plugin, int params)
{
	return g_Player[Api_Client()].marked;
}

public any Native_GetTimeLeft(Handle plugin, int params)
{
	return g_State == ZMState_Setup || g_State == ZMState_Running ? g_iTimeLeft : 0;
}

public any Native_Infect(Handle plugin, int params)
{
	int client = Api_Client();
	int attacker = GetNativeCell(2);
	return IsPlaying(client) && Infect(client, IsPlaying(attacker) ? attacker : 0, GetNativeCell(3));
}

public any Native_GetSpecial(Handle plugin, int params)
{
	return Special_Kind(Api_Client());
}

public any Native_SetSpecial(Handle plugin, int params)
{
	int client = Api_Client();
	int kind = GetNativeCell(2);
	if (kind < 0 || kind >= sizeof(g_sSpecialNames))
	{
		return ThrowNativeError(SP_ERROR_NATIVE, "Special zombie %d is invalid", kind);
	}
	if (!IsPlaying(client) || g_Player[client].role != ZMRole_Zombie || (kind != 0 && g_Kind[kind].health == 0))
	{
		return false;
	}
	Special_SetNext(client, view_as<ZMSpecial>(kind));
	return true;
}

void Api_Call(GlobalForward which, any first, any second = 0, any third = 0, int count = 1)
{
	Call_StartForward(which);
	Call_PushCell(first);
	if (count > 1)
	{
		Call_PushCell(second);
	}
	if (count > 2)
	{
		Call_PushCell(third);
	}
	Call_Finish();
}
