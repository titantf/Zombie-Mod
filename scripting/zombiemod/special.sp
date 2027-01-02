// Special zombies: now and then a dead zombie comes back as something else for one life. What each one can do is in
// abilities.sp, the numbers are in the config. Real players get two to choose from, bots get a random one.

enum struct SpecialLife
{
	ZMSpecial kind;			// In this life
	ZMSpecial next;			// In the next one
	float ready;			// When the right click works again
	bool pressed;
	float burstAt;			// A Bloater that is about to burst
	int known;				// Kinds this player has been, as bits: the long help comes once
}

enum struct SpecialCount
{
	int came;
	int used;
	int reached;			// Humans covered, pinned or burnt, and zombies called
	int helped;				// Pins that a teammate ended
}

static SpecialLife g_Life[MAXPLAYERS + 1];
static SpecialCount g_Count[sizeof(g_sSpecialNames)];
static bool g_bWarned[sizeof(g_sSpecialNames)];		// The humans know about this kind in this round

ZMSpecial Special_Kind(int client)
{
	return g_Life[client].kind;
}

void Special_Count(int client, int what)
{
	Special_CountKind(g_Life[client].kind, what);
}

// what: 1 reached somebody, 2 was knocked off by a teammate
void Special_CountKind(ZMSpecial kind, int what)
{
	int index = view_as<int>(kind);
	g_Count[index].reached += what == 1 ? 1 : 0;
	g_Count[index].helped += what == 2 ? 1 : 0;
}

void Special_Reset(int client)
{
	Ability_Forget(client);
	g_Life[client].kind = ZMSpecial_None;
	g_Life[client].next = ZMSpecial_None;
	g_Life[client].ready = 0.0;
	g_Life[client].pressed = false;
	g_Life[client].burstAt = 0.0;
	g_Life[client].known = 0;
}

void Special_OnSetup()
{
	Ability_Clear();
	for (int client = 1; client <= MaxClients; client++)
	{
		int known = g_Life[client].known;
		Special_Reset(client);
		g_Life[client].known = known;
	}
	for (int i = 0; i < sizeof(g_Count); i++)
	{
		g_Count[i].came = 0;
		g_Count[i].used = 0;
		g_Count[i].reached = 0;
		g_Count[i].helped = 0;
		g_bWarned[i] = false;
	}
}

void Special_OnEnd()
{
	for (int i = 1; i < sizeof(g_Count); i++)
	{
		if (g_Kind[i].weight > 0.0 && g_cvSpecials.BoolValue)
		{
			LogMessage("Special: %s came %d times, used its ability %d times, reached %d, knocked off %d times.", g_sSpecialNames[i],
				g_Count[i].came, g_Count[i].used, g_Count[i].reached, g_Count[i].helped);
		}
	}
	Ability_Clear();
}

// ---- Who becomes one

static int Special_Living(int kind = 0)
{
	int count;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsPlaying(client) || !IsZombie(client))
		{
			continue;
		}
		int mine = view_as<int>(IsPlayerAlive(client) ? g_Life[client].kind : g_Life[client].next);
		if (kind == 0 ? mine != 0 : mine == kind)
		{
			count++;
		}
	}
	return count;
}

// A random kind that is not at its limit, or none.
static ZMSpecial Special_Pick(ZMSpecial except = ZMSpecial_None)
{
	float total;
	float weights[sizeof(g_sSpecialNames)];
	for (int i = 1; i < sizeof(weights); i++)
	{
		if (g_Kind[i].weight > 0.0 && i != view_as<int>(except) && Special_Living(i) < g_Kind[i].most)
		{
			weights[i] = g_Kind[i].weight;
			total += weights[i];
		}
	}
	float pick = GetRandomFloat(0.0, total);
	for (int i = 1; i < sizeof(weights); i++)
	{
		pick -= weights[i];
		if (weights[i] > 0.0 && pick <= 0.0)
		{
			return view_as<ZMSpecial>(i);
		}
	}
	return ZMSpecial_None;
}

// A zombie died, before its wait begins.
void Special_Choose(int client)
{
	if (!g_cvSpecials.BoolValue || g_Player[client].role != ZMRole_Zombie || g_Life[client].next != ZMSpecial_None
		|| GetRandomFloat() >= g_fSpecialChance || Special_Living() >= RoundToCeil(CountZombies() * g_fSpecialPart))
	{
		return;
	}
	g_Life[client].next = Special_Pick();
	if (g_Life[client].next != ZMSpecial_None && !IsFakeClient(client))
	{
		Special_Offer(client);
	}
}

// The first one is already theirs, so nobody has to choose in a hurry.
static void Special_Offer(int client)
{
	if (GetClientMenu(client) != MenuSource_None)
	{
		return;
	}
	ZMSpecial offers[3];
	offers[0] = g_Life[client].next;
	offers[1] = Special_Pick(offers[0]);
	Menu menu = new Menu(Menu_Special);
	menu.SetTitle("%T", "Special Offer", client);
	for (int i = 0; i < sizeof(offers); i++)
	{
		if (i == 1 && offers[i] == ZMSpecial_None)
		{
			continue;
		}
		char info[4], phrase[32], text[128];
		IntToString(view_as<int>(offers[i]), info, sizeof(info));
		FormatEx(phrase, sizeof(phrase), "%s offer", g_sSpecialNames[view_as<int>(offers[i])]);
		FormatEx(text, sizeof(text), "%T", phrase, client);
		menu.AddItem(info, text);
	}
	menu.ExitButton = false;
	menu.Display(client, RoundToCeil(Respawn_Wait(client)) + 1);
}

public int Menu_Special(Menu menu, MenuAction action, int client, int item)
{
	if (action == MenuAction_End)
	{
		delete menu;
	}
	else if (action == MenuAction_Select && g_State == ZMState_Running && g_Player[client].role == ZMRole_Zombie && !IsPlayerAlive(client))
	{
		char info[4];
		menu.GetItem(item, info, sizeof(info));
		g_Life[client].next = view_as<ZMSpecial>(StringToInt(info));
	}
	return 0;
}

// Right before a zombie spawns. The game takes the class from the one the player asked for, so this lends it one and
// returns the player's own, for Special_AfterSpawn.
int Special_BeforeSpawn(int client)
{
	Ability_Forget(client);
	g_Life[client].kind = g_Player[client].role == ZMRole_Zombie ? g_Life[client].next : ZMSpecial_None;
	g_Life[client].next = ZMSpecial_None;
	g_Life[client].burstAt = 0.0;
	int own = GetEntProp(client, Prop_Send, "m_iDesiredPlayerClass");
	int kind = view_as<int>(g_Life[client].kind);
	if (kind != 0)
	{
		SetEntProp(client, Prop_Send, "m_iDesiredPlayerClass", g_Kind[kind].class);
	}
	return own;
}

void Special_AfterSpawn(int client, int own)
{
	int kind = view_as<int>(g_Life[client].kind);
	if (kind == 0)
	{
		return;
	}
	SetEntProp(client, Prop_Send, "m_iDesiredPlayerClass", own);
	if (!IsPlayerAlive(client) || TF2_GetPlayerClass(client) != g_Kind[kind].class)
	{
		g_Life[client].kind = ZMSpecial_None;
		return;
	}
	g_Life[client].ready = GetGameTime() + 1.5;
	g_Count[kind].came++;
	char phrase[32], name[32];
	FormatEx(name, sizeof(name), "%T", g_sSpecialNames[kind], client);
	Center(client, "%t", "You Are Special", name);
	if (!(g_Life[client].known & (1 << kind)))
	{
		g_Life[client].known |= 1 << kind;
		FormatEx(phrase, sizeof(phrase), "%s help", g_sSpecialNames[kind]);
		Chat(client, "%t", phrase);
	}
	if (!g_bWarned[kind])
	{
		g_bWarned[kind] = true;
		FormatEx(phrase, sizeof(phrase), "%s warning", g_sSpecialNames[kind]);
		for (int human = 1; human <= MaxClients; human++)
		{
			if (IsLivingHuman(human))
			{
				Chat(human, "%t", phrase);
			}
		}
	}
	Api_Call(g_hOnSpecial, client, kind, _, 2);
}

// The special life of this player ends, and with it everything it does. Called on a death and on the way to the humans.
void Special_OnDeath(int client)
{
	int kind = view_as<int>(g_Life[client].kind);
	Ability_Forget(client);
	if (g_Life[client].kind == ZMSpecial_Bloater)
	{
		float origin[3];
		GetClientAbsOrigin(client, origin);
		Effect_At(Effect_Burst, origin, 40.0);
		Sound_At(client, "burst");
		g_Count[kind].reached += Ability_Slime(client, origin, g_Kind[kind].radius, g_Kind[kind].time);
	}
	g_Life[client].kind = ZMSpecial_None;
	g_Life[client].burstAt = 0.0;
}

// Made by an admin or another plugin: for the next spawn.
void Special_SetNext(int client, ZMSpecial kind)
{
	g_Life[client].next = kind;
}

// ---- The right click

// From OnPlayerRunCmd, for real players only. True when the command changed.
bool Special_Buttons(int client, int &buttons)
{
	if (g_Life[client].kind == ZMSpecial_None || g_State != ZMState_Running)
	{
		return false;
	}
	bool pressed = (buttons & IN_ATTACK2) != 0;
	if (pressed && !g_Life[client].pressed && IsPlayerAlive(client))
	{
		Special_Use(client);
	}
	g_Life[client].pressed = pressed;
	if (!pressed)
	{
		return false;
	}
	buttons &= ~IN_ATTACK2;		// The Heavy would also punch with it
	return true;
}

// Seconds until the ability is ready, 0 when it is.
int Special_Wait(int client)
{
	float left = g_Life[client].ready - GetGameTime();
	return left > 0.0 ? RoundToCeil(left) : 0;
}

static bool Special_CanUse(int client)
{
	return g_State == ZMState_Running && g_Life[client].kind != ZMSpecial_None && GetGameTime() >= g_Life[client].ready
		&& g_Life[client].burstAt == 0.0 && !Ability_IsHolding(client) && !Ability_IsLeaping(client)
		&& !TF2_IsPlayerInCondition(client, TFCond_Dazed) && !TF2_IsPlayerInCondition(client, TFCond_Taunting);
}

// at: where a bot aims. Real players use it where they look.
bool Special_Use(int client, const float at[3] = NULL_VECTOR)
{
	if (!Special_CanUse(client))
	{
		return false;
	}
	int kind = view_as<int>(g_Life[client].kind);
	float origin[3], eyes[3], angles[3], velocity[3];
	GetClientAbsOrigin(client, origin);
	GetClientEyePosition(client, eyes);
	GetClientEyeAngles(client, angles);
	GetAngleVectors(angles, velocity, NULL_VECTOR, NULL_VECTOR);
	bool bot = !IsNullVector(at);
	switch (g_Life[client].kind)
	{
		case ZMSpecial_Bloater:
		{
			g_Life[client].burstAt = GetGameTime() + 0.8;
			Sound_At(client, "swell");
			CreateTimer(0.8, Timer_Burst, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
		}
		case ZMSpecial_Leaper:
		{
			if (!(GetEntityFlags(client) & FL_ONGROUND))
			{
				return false;
			}
			if (bot)
			{
				Ability_Arc(origin, at, g_Kind[kind].power, 1.0, velocity);
			}
			else
			{
				ScaleVector(velocity, g_Kind[kind].power);
				velocity[2] = velocity[2] < 260.0 ? 260.0 : velocity[2];
			}
			Effect_At(Effect_Leap, origin);
			Sound_At(client, "leap");
			Ability_Leap(client, velocity, g_Kind[kind].time);
		}
		case ZMSpecial_Screamer:
		{
			Effect_At(Effect_Scream, origin, 10.0);
			Sound_At(client, "scream");
			g_Count[kind].reached += Ability_Scream(client, origin, g_Kind[kind].radius, g_Kind[kind].time);
		}
		case ZMSpecial_Spitter:
		{
			if (bot)
			{
				Ability_Arc(eyes, at, g_Kind[kind].power, ABILITY_SPIT_GRAVITY, velocity);
			}
			else
			{
				ScaleVector(velocity, g_Kind[kind].power);
				velocity[2] += 80.0;
			}
			if (!Ability_Spit(client, eyes, velocity, g_Kind[kind].radius, g_Kind[kind].time, g_Kind[kind].damage))
			{
				return false;
			}
			Sound_At(client, "spit");
		}
	}
	g_Life[client].ready = GetGameTime() + g_Kind[kind].cooldown;
	g_Count[kind].used++;
	Api_Call(g_hOnSpecialUsed, client, kind, _, 2);
	return true;
}

// The Bloater had a moment to swell up, so humans hear it and can run.
public Action Timer_Burst(Handle timer, any userid)
{
	int client = GetClientOfUserId(userid);
	if (client > 0 && g_State == ZMState_Running && g_Life[client].kind == ZMSpecial_Bloater && g_Life[client].burstAt > 0.0
		&& IsPlaying(client) && IsZombie(client) && IsPlayerAlive(client))
	{
		ForcePlayerSuicide(client);		// The death does the rest
	}
	return Plugin_Stop;
}

// ---- Bots

// Called with every decision of a zombie bot. True when it must not do anything else right now.
bool Special_BotThinks(int client, const float origin[3], int human, const float there[3])
{
	if (Ability_IsHolding(client))
	{
		return true;
	}
	if (g_Life[client].kind == ZMSpecial_None || human == 0 || !Special_CanUse(client))
	{
		return false;
	}
	int kind = view_as<int>(g_Life[client].kind);
	float distance = GetVectorDistance(origin, there);
	switch (g_Life[client].kind)
	{
		case ZMSpecial_Bloater:
		{
			if (distance < g_Kind[kind].radius * 0.6)
			{
				Special_Use(client, there);
			}
		}
		case ZMSpecial_Leaper:
		{
			if (distance > 180.0 && distance < 600.0 && FloatAbs(there[2] - origin[2]) < 250.0)
			{
				Special_Use(client, there);
			}
		}
		case ZMSpecial_Screamer:
		{
			if (Special_Near(client, origin, g_Kind[kind].radius) >= 2)
			{
				Special_Use(client, there);
			}
		}
		case ZMSpecial_Spitter:
		{
			if (distance > 200.0)
			{
				Special_Use(client, there);
			}
		}
	}
	return false;
}

// Other zombies around it, and the dead ones who can come back.
static int Special_Near(int client, const float origin[3], float radius)
{
	int count;
	for (int zombie = 1; zombie <= MaxClients; zombie++)
	{
		if (zombie == client || !IsPlaying(zombie) || !IsZombie(zombie))
		{
			continue;
		}
		float there[3];
		GetClientAbsOrigin(zombie, there);
		if (!IsPlayerAlive(zombie) || GetVectorDistance(origin, there) < radius)
		{
			count++;
		}
	}
	return count;
}
