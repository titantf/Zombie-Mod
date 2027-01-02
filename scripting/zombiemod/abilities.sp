// What special zombies can do to others, in pieces that know nothing about who uses them: slime, a scream, a leap that
// pins somebody down, and a burning puddle. One timer runs while a leap or a puddle is there, and stops after it.

#define ABILITY_TICK 0.1
#define ABILITY_REACH 85.0			// A leap catches a human this close
#define ABILITY_LEAP_TIME 2.0		// The longest flight
#define ABILITY_PIN_REST 6.0		// After a pin nobody can pin the same human for so long
#define ABILITY_PUDDLES 12
#define ABILITY_BURN_EVERY 0.5
#define ABILITY_SPIT_GRAVITY 0.5	// Part of the normal gravity
#define ABILITY_SPIT_PASSES 0x2C		// Solid flags of triggers and of things that are not solid
#define ABILITY_SPIT_MODEL "models/weapons/w_models/w_cannonball.mdl"

enum struct Leap
{
	bool flying;
	float from;			// When it began
	float pinTime;		// How long it will hold somebody
	int victim;			// User id of the human it holds
	float until;
}

enum struct Puddle
{
	int owner;			// User id
	float origin[3];
	float radius;
	float damage;		// Each second
	float until;
	float nextBurn;
	float nextLook;
}

static Leap g_Leap[MAXPLAYERS + 1];
static float g_fPinnedLast[MAXPLAYERS + 1];
static Puddle g_Puddles[ABILITY_PUDDLES];
static ArrayList g_hSpits;			// Entity references of what is still in the air
static StringMap g_hSpitData;		// The same -> the puddle it leaves
static Handle g_hAbilities;

void Ability_OnMapStart()
{
	g_hAbilities = null;			// Ended with the last map
	PrecacheModel(ABILITY_SPIT_MODEL);
	Ability_Clear();
}

void Ability_Clear()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		Ability_Forget(client);
		g_fPinnedLast[client] = 0.0;
	}
	for (int i = 0; i < ABILITY_PUDDLES; i++)
	{
		g_Puddles[i].until = 0.0;
	}
	delete g_hSpits;
	delete g_hSpitData;
	g_hSpits = new ArrayList();
	g_hSpitData = new StringMap();
}

static void Ability_StartTimer()
{
	if (g_hAbilities == null)
	{
		g_hAbilities = CreateTimer(ABILITY_TICK, Timer_Abilities, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
}

public Action Timer_Abilities(Handle timer)
{
	float now = GetGameTime();
	bool busy;
	if (g_State == ZMState_Running)
	{
		for (int client = 1; client <= MaxClients; client++)
		{
			if (g_Leap[client].flying)
			{
				busy = true;
				Ability_Fly(client, now);
			}
			else if (g_Leap[client].victim != 0)
			{
				busy = true;
				Ability_Hold(client, now);
			}
		}
		for (int i = 0; i < ABILITY_PUDDLES; i++)
		{
			if (g_Puddles[i].until > now)
			{
				busy = true;
				Ability_Burn(i, now);
			}
		}
	}
	if (!busy)
	{
		g_hAbilities = null;
		return Plugin_Stop;
	}
	return Plugin_Continue;
}

// ---- Slime

// Covers every human in sight. Zombies heal on them, zombie bots run at them first, and they are slow for a moment.
int Ability_Slime(int owner, const float origin[3], float radius, float time)
{
	float center[3];
	center = origin;
	center[2] += 45.0;
	int covered;
	for (int human = 1; human <= MaxClients; human++)
	{
		if (!IsLivingHuman(human) || Damage_IsProtected(human))
		{
			continue;
		}
		float there[3];
		GetClientEyePosition(human, there);
		if (GetVectorDistance(center, there) > radius || !Ability_InSight(center, there))
		{
			continue;
		}
		TF2_AddCondition(human, TFCond_Milked, time, IsClientInGame(owner) ? owner : 0);
		TF2_StunPlayer(human, time * 0.35, 0.35, TF_STUNFLAG_SLOWDOWN);
		Ability_FadeScreen(human, time * 0.35);
		Center(human, "%t", "Slimed");
		covered++;
	}
	return covered;
}

// Its eyes are full of it: green, and clear again after the time.
static void Ability_FadeScreen(int client, float time)
{
	if (IsFakeClient(client))
	{
		return;
	}
	Handle message = StartMessageOne("Fade", client);
	if (message == null)
	{
		return;
	}
	BfWriteShort(message, RoundFloat(time * 0.5 * 512.0));		// Fading out
	BfWriteShort(message, RoundFloat(time * 0.5 * 512.0));		// Staying before that
	BfWriteShort(message, 0x0001);		// From the color to clear
	BfWriteByte(message, 70);
	BfWriteByte(message, 110);
	BfWriteByte(message, 20);
	BfWriteByte(message, 190);
	EndMessage();
}

static bool Ability_InSight(const float from[3], const float to[3])
{
	TR_TraceRayFilter(from, to, MASK_SOLID, RayType_EndPoint, Trace_NoPlayers);
	return !TR_DidHit() || TR_GetFraction() > 0.97;
}

// ---- Scream

// Zombies around it run faster, and the dead ones come back at once.
int Ability_Scream(int owner, const float origin[3], float radius, float time)
{
	int reached;
	for (int zombie = 1; zombie <= MaxClients; zombie++)
	{
		if (!IsPlaying(zombie) || !IsZombie(zombie))
		{
			continue;
		}
		if (!IsPlayerAlive(zombie))
		{
			reached += Respawn_Hurry(zombie) ? 1 : 0;
			continue;
		}
		float there[3];
		GetClientAbsOrigin(zombie, there);
		if (GetVectorDistance(origin, there) <= radius)
		{
			TF2_AddCondition(zombie, TFCond_SpeedBuffAlly, time, owner);
			reached++;
		}
	}
	return reached;
}

// ---- Leap

void Ability_Leap(int client, const float velocity[3], float pinTime)
{
	g_Leap[client].flying = true;
	g_Leap[client].from = GetGameTime();
	g_Leap[client].pinTime = pinTime;
	g_Leap[client].victim = 0;
	TeleportEntity(client, NULL_VECTOR, NULL_VECTOR, velocity);
	Ability_StartTimer();
}

static void Ability_Fly(int client, float now)
{
	float passed = now - g_Leap[client].from;
	if (!IsPlaying(client) || !IsPlayerAlive(client) || !IsZombie(client) || passed > ABILITY_LEAP_TIME)
	{
		g_Leap[client].flying = false;
		return;
	}
	float origin[3], there[3];
	GetClientAbsOrigin(client, origin);
	for (int human = 1; human <= MaxClients; human++)
	{
		if (!IsLivingHuman(human) || now - g_fPinnedLast[human] < ABILITY_PIN_REST || Damage_IsProtected(human))
		{
			continue;
		}
		GetClientAbsOrigin(human, there);
		if (GetVectorDistance(origin, there) < ABILITY_REACH && Ability_InSightOf(client, human))
		{
			Ability_Pin(client, human, now);
			return;
		}
	}
	if (passed > 0.25 && GetEntityFlags(client) & FL_ONGROUND)
	{
		g_Leap[client].flying = false;
	}
}

static bool Ability_InSightOf(int client, int other)
{
	float from[3], to[3];
	GetClientEyePosition(client, from);
	GetClientEyePosition(other, to);
	return Ability_InSight(from, to);
}

static void Ability_Pin(int client, int human, float now)
{
	float time = g_Leap[client].pinTime;
	g_Leap[client].flying = false;
	g_Leap[client].victim = GetClientUserId(human);
	g_Leap[client].until = now + time;
	g_fPinnedLast[human] = now + time;
	TeleportEntity(client, NULL_VECTOR, NULL_VECTOR, view_as<float>({ 0.0, 0.0, 0.0 }));
	TF2_StunPlayer(client, time, 1.0, TF_STUNFLAG_SLOWDOWN | TF_STUNFLAG_NOSOUNDOREFFECT);
	TF2_StunPlayer(human, time, 0.0, TF_STUNFLAG_BONKSTUCK | TF_STUNFLAG_NOSOUNDOREFFECT, client);
	Sound_At(human, "pin");
	Center(human, "%t", "Pinned");
	Special_Count(client, 1);
}

static void Ability_Hold(int client, float now)
{
	int human = GetClientOfUserId(g_Leap[client].victim);
	if (human == 0 || !IsLivingHuman(human) || !IsPlaying(client) || !IsPlayerAlive(client) || !IsZombie(client))
	{
		Ability_Release(client);
		return;
	}
	if (now < g_Leap[client].until)
	{
		// It holds on with both hands
		SetEntPropFloat(client, Prop_Send, "m_flNextAttack", now + 0.4);
		return;
	}
	Ability_Release(client);
	if (Damage_IsProtected(human))
	{
		return;
	}
	if (g_Player[human].marked || !g_cvMark.BoolValue)
	{
		Infect(human, client, false);
	}
	else
	{
		Mark_Set(human, client);
	}
}

// Lets go of the human, if it holds one. True when it did.
bool Ability_Release(int client)
{
	int human = GetClientOfUserId(g_Leap[client].victim);
	bool held = g_Leap[client].victim != 0;
	g_Leap[client].victim = 0;
	g_Leap[client].flying = false;
	if (!held)
	{
		return false;
	}
	if (human > 0 && IsClientInGame(human))
	{
		TF2_RemoveCondition(human, TFCond_Dazed);
		g_fPinnedLast[human] = GetGameTime();
	}
	if (IsClientInGame(client))
	{
		TF2_RemoveCondition(client, TFCond_Dazed);
	}
	return true;
}

// The player left or starts a new life.
void Ability_Forget(int client)
{
	if (g_Leap[client].victim != 0)
	{
		Ability_Release(client);
	}
	g_Leap[client].flying = false;
}

bool Ability_IsLeaping(int client)
{
	return g_Leap[client].flying;
}

bool Ability_IsHolding(int client)
{
	return g_Leap[client].victim != 0;
}

// A human hit the zombie that holds somebody: it falls off. The one it holds cannot do that.
void Ability_OnHurt(int client, int attacker)
{
	if (g_Leap[client].victim == 0 || GetClientUserId(attacker) == g_Leap[client].victim)
	{
		return;
	}
	int human = GetClientOfUserId(g_Leap[client].victim);
	Ability_Release(client);
	if (human > 0)
	{
		Center(human, "%t", "Freed");
		Chat(human, "%t", "Freed By", attacker);
	}
	Special_Count(client, 2);
}

// ---- Spit

// Flies in an arc and leaves a burning puddle. It is a rocket for the game, so a Pyro can blow it away.
bool Ability_Spit(int client, const float origin[3], const float velocity[3], float radius, float time, float damage)
{
	int spit = CreateEntityByName("tf_projectile_rocket");
	if (spit == -1)
	{
		return false;
	}
	float angles[3];
	GetVectorAngles(velocity, angles);
	SetEntPropEnt(spit, Prop_Send, "m_hOwnerEntity", client);
	SetEntProp(spit, Prop_Send, "m_iTeamNum", GetClientTeam(client));
	TeleportEntity(spit, origin, angles, NULL_VECTOR);
	DispatchSpawn(spit);
	SetEntityModel(spit, ABILITY_SPIT_MODEL);
	SetEntityRenderColor(spit, 120, 220, 60, 255);
	SetEntityMoveType(spit, MOVETYPE_FLYGRAVITY);
	SetEntityGravity(spit, ABILITY_SPIT_GRAVITY);
	TeleportEntity(spit, NULL_VECTOR, NULL_VECTOR, velocity);
	SDKHook(spit, SDKHook_Touch, Spit_OnTouch);

	Puddle puddle;
	puddle.owner = GetClientUserId(client);
	puddle.radius = radius;
	puddle.damage = damage;
	puddle.until = time;
	int ref = EntIndexToEntRef(spit);
	char key[16];
	IntToString(ref, key, sizeof(key));
	g_hSpits.Push(ref);
	g_hSpitData.SetArray(key, puddle, sizeof(puddle));
	return true;
}

// Every touch ends here, so the rocket never explodes.
public Action Spit_OnTouch(int spit, int other)
{
	int ref = EntIndexToEntRef(spit);
	int index = g_hSpits.FindValue(ref);
	if (index == -1)
	{
		RemoveEntity(spit);		// It landed already, or the round is over
		return Plugin_Handled;
	}
	if (other == GetEntPropEnt(spit, Prop_Send, "m_hOwnerEntity"))
	{
		return Plugin_Handled;
	}
	if (other > 0 && HasEntProp(other, Prop_Send, "m_usSolidFlags") && GetEntProp(other, Prop_Send, "m_usSolidFlags") & ABILITY_SPIT_PASSES)
	{
		return Plugin_Handled;		// A trigger of the map, not something to hit
	}
	char key[16];
	Puddle puddle;
	IntToString(ref, key, sizeof(key));
	bool known = g_hSpitData.GetArray(key, puddle, sizeof(puddle));
	g_hSpits.Erase(index);
	g_hSpitData.Remove(key);
	float origin[3];
	GetEntPropVector(spit, Prop_Data, "m_vecAbsOrigin", origin);
	// A Pyro who blew it away made it one of the humans'
	if (known && g_State == ZMState_Running && GetEntProp(spit, Prop_Send, "m_iTeamNum") == TEAM_ZOMBIE)
	{
		Effect_At(Effect_Splash, origin);
		puddle.origin = origin;
		Ability_AddPuddle(puddle);
	}
	RemoveEntity(spit);
	return Plugin_Handled;
}

static void Ability_AddPuddle(Puddle puddle)
{
	float up[3];
	up = puddle.origin;
	up[2] += 10.0;
	TR_TraceRayFilter(up, view_as<float>({ 90.0, 0.0, 0.0 }), MASK_SOLID, RayType_Infinite, Trace_NoPlayers);
	if (!TR_DidHit())
	{
		return;
	}
	TR_GetEndPosition(puddle.origin);
	up = puddle.origin;
	up[2] += 4.0;
	if (TR_GetPointContents(up) & MASK_WATER)
	{
		return;		// Water puts it out
	}
	float now = GetGameTime();
	int oldest;
	for (int i = 1; i < ABILITY_PUDDLES; i++)
	{
		oldest = g_Puddles[i].until < g_Puddles[oldest].until ? i : oldest;
	}
	g_Puddles[oldest].owner = puddle.owner;
	g_Puddles[oldest].origin = puddle.origin;
	g_Puddles[oldest].radius = puddle.radius;
	g_Puddles[oldest].damage = puddle.damage;
	g_Puddles[oldest].until = now + puddle.until;
	g_Puddles[oldest].nextBurn = now;
	g_Puddles[oldest].nextLook = now;
	Sound_Place("puddle", puddle.origin);
	Ability_StartTimer();
}

static void Ability_Burn(int index, float now)
{
	if (now >= g_Puddles[index].nextLook)
	{
		g_Puddles[index].nextLook = now + 0.8;
		Effect_At(Effect_Fire, g_Puddles[index].origin, 4.0);
	}
	if (now < g_Puddles[index].nextBurn)
	{
		return;
	}
	g_Puddles[index].nextBurn = now + ABILITY_BURN_EVERY;
	if (Ability_IsBlownOut(g_Puddles[index].origin))
	{
		g_Puddles[index].until = 0.0;
		return;
	}
	int owner = GetClientOfUserId(g_Puddles[index].owner);
	int attacker = owner > 0 && IsPlaying(owner) && IsZombie(owner) ? owner : 0;
	for (int human = 1; human <= MaxClients; human++)
	{
		if (!IsLivingHuman(human) || g_Player[human].infecting)
		{
			continue;
		}
		float there[3];
		GetClientAbsOrigin(human, there);
		if (FloatAbs(there[2] - g_Puddles[index].origin[2]) < 60.0 && Ability_Flat(there, g_Puddles[index].origin) < g_Puddles[index].radius)
		{
			Special_CountKind(ZMSpecial_Spitter, 1);
			SDKHooks_TakeDamage(human, attacker, attacker, g_Puddles[index].damage * ABILITY_BURN_EVERY, DMG_BURN | DMG_PREVENT_PHYSICS_FORCE);
		}
	}
}

// A Pyro who blows air at it.
static bool Ability_IsBlownOut(const float origin[3])
{
	for (int human = 1; human <= MaxClients; human++)
	{
		if (!IsLivingHuman(human) || TF2_GetPlayerClass(human) != TFClass_Pyro || !(GetClientButtons(human) & IN_ATTACK2))
		{
			continue;
		}
		int weapon = GetEntPropEnt(human, Prop_Send, "m_hActiveWeapon");
		char class[32];
		if (weapon == -1 || weapon != GetPlayerWeaponSlot(human, 0) || !GetEntityClassname(weapon, class, sizeof(class))
			|| !StrEqual(class, "tf_weapon_flamethrower"))
		{
			continue;
		}
		float eyes[3], angles[3], ahead[3], way[3];
		GetClientEyePosition(human, eyes);
		GetClientEyeAngles(human, angles);
		GetAngleVectors(angles, ahead, NULL_VECTOR, NULL_VECTOR);
		SubtractVectors(origin, eyes, way);
		if (NormalizeVector(way, way) < 350.0 && GetVectorDotProduct(way, ahead) > 0.6)
		{
			return true;
		}
	}
	return false;
}

// The puddle somebody at this place stands in, or is about to. -1 when there is none.
int Ability_PuddleAt(const float origin[3], float extra, float middle[3])
{
	float now = GetGameTime();
	for (int i = 0; i < ABILITY_PUDDLES; i++)
	{
		if (g_Puddles[i].until > now && FloatAbs(origin[2] - g_Puddles[i].origin[2]) < 80.0
			&& Ability_Flat(origin, g_Puddles[i].origin) < g_Puddles[i].radius + extra)
		{
			middle = g_Puddles[i].origin;
			return i;
		}
	}
	return -1;
}

static float Ability_Flat(const float a[3], const float b[3])
{
	return SquareRoot((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]));
}

// The push that lands something at a place, for a flight at this speed over the ground. Part of the normal gravity.
void Ability_Arc(const float from[3], const float to[3], float speed, float gravity, float velocity[3])
{
	float distance = Ability_Flat(from, to);
	float time = distance / speed;
	if (time < 0.1)
	{
		time = 0.1;
	}
	velocity[0] = (to[0] - from[0]) / time;
	velocity[1] = (to[1] - from[1]) / time;
	velocity[2] = (to[2] - from[2]) / time + 0.5 * FindConVar("sv_gravity").FloatValue * gravity * time;
}
