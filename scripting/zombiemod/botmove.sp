// Where bots walk. TF2's own bots aim, shoot, heal and build, but without an objective they
// have nowhere to go. This file walks them: humans to their post at the place to hold and
// back to it, zombies along the shortest way to the nearest human, and some of them around it.

#define MOVE_THINK 0.12				// Seconds between two decisions of one bot
#define MOVE_FLOOD 0.3				// Seconds between two floods, which take turns
#define MOVE_SPEED 520.0			// Above every class; the game keeps each to its own speed
#define MOVE_LEASH 700.0			// How far humans without a post go from the place
#define MOVE_LEASH_HUNGRY 900.0		// The same while they need health or ammo and see no zombie
#define MOVE_STEP_BACK 300.0		// Humans walk away from a zombie that is closer
#define MOVE_WATCH 700.0			// And never walk at one that is closer than this
#define MOVE_WATCH_HELPER 450.0		// The same for Medics and Engineers, who have work to do
#define MOVE_STILL 10.0				// Seconds on one spot without a reason that the log counts
#define MOVE_HELP 6.0				// Seconds on one spot without a reason before a zombie is moved
#define MOVE_BUILDER_HELP 4.0		// Seconds on one spot before an Engineer is walked to the place
#define MOVE_BLOCKS 24
#define MOVE_GIVE_UP 5.0			// Seconds of hitting something before a zombie moves on
#define MOVE_GATHER_NEAR 700.0		// Zombies wait for each other between these walking distances
#define MOVE_GATHER_FAR 3500.0
#define MOVE_SIGHT 2500.0			// Humans further away do not count as seeing something
#define MOVE_GATHER_TIME 4.0		// The first one never waits longer
#define MOVE_RUSH_TIME 15.0			// Seconds in which nobody waits
#define MOVE_AMBUSH_NEAR 900.0		// Zombie bots come back between these walking distances
#define MOVE_AMBUSH_FAR 2400.0
#define MOVE_AMBUSH_ANY 6000.0		// When nothing closer is out of sight
#define MOVE_PUSH 8					// Steps the zombie bots can get stronger or weaker
#define MOVE_PUSH_BACK 4			// So many of them change when and where a zombie bot comes back
#define MOVE_PUSH_TAKES 0.09		// Each step takes this part off what bots and their sentries do to a zombie bot
#define MOVE_LEAD 1.0				// Seconds the alphas of a wave go ahead of the others
#define MOVE_ROAM 5.0				// Seconds between two looks at where the last human runs
#define MOVE_CLOSE 400.0			// A zombie bot this short a walk from a human is never lost
#define MOVE_LOST 15.0				// Seconds without getting closer before a zombie bot is moved
#define MOVE_LOST_LOOKS 4			// After so many looks in vain it is moved even when a human sees it go

enum
{
	Move_Free,		// TF2's own bot decides
	Move_Walk,
	Move_Stand
}

enum struct BotMind
{
	int mode;
	int area;				// Where the bot was last time
	float goal[3];
	float aim[3];			// Where to look, when "look" is set
	bool look;
	bool attack;
	bool jump;
	bool duck;
	bool returning;
	bool hasPost;
	float post[3];
	float nextThink;
	float nextJump;
	float freeUntil;		// After getting stuck it walks somewhere else first
	float wander[3];		// Where it walks while it knows no way
	float wanderUntil;
	int known;				// The last area a human was on, for one that is in the air or on a roof
	bool holds;				// Stands and shoots, because the way leads to a zombie
	float still[3];			// Where it has been since "stillSince"
	float stillSince;
	bool stillNoted;
	bool helped;			// An Engineer that did not get to the place by itself
	float place[3];			// Where it was when it last got ahead
	float placeTime;
	int next;				// The area it walks into, when it follows a field
	float busySince;		// Hitting something since then
	float ignoreUntil;		// It hit something in vain, so it follows the field for a while
	float waitSince;		// Waiting for other zombies since then
	float closest;			// Shortest walk to a human so far, for zombies
	float closestTime;
	int lostLooks;			// How often it was lost and could not be moved
	bool noWay;			// Stands where nobody gets on, for example on a roof above the humans: close, but it never arrives
}

static BotMind g_Mind[MAXPLAYERS + 1];
static bool g_bHome;				// NavField_Home is filled
static int g_iHome;					// From this area
static float g_fHomeFlood;
static bool g_bHunt;				// The fields for the running round are filled
static int g_iTurn;
static int g_iFloods;				// Goes up with every round, so an old timer stops
static int g_iBlock[MOVE_BLOCKS];	// Buildings of the humans
static int g_iBlockKind[MOVE_BLOCKS];		// 0 sentry, 1 dispenser, 2 teleporter
static float g_fBlock[MOVE_BLOCKS][3];
static int g_iBlocks;
static int g_iStuck;
static float g_fSlowest;			// Longest flood of this round in ms
static float g_fRushUntil;
static float g_fRushFrom;			// The zombies that are no alpha start here
static int g_iRushes;
static int g_iBack;				// Zombie bots that came back, and how many of them near the humans
static int g_iBackNear;
static int g_iMoved;
static int g_iMovedSeen;
static int g_iPushLow;				// The weakest and the strongest push in this round
static int g_iPushHigh;
static int g_iPush;				// Above 0 the zombie bots push harder, below 0 less. For one map
static float g_fTakes = 1.0;		// Part of the damage by bots that a zombie bot takes now
static float g_fTakesLeast;
static int g_iLast;					// The last human, when it is a bot
static float g_fNextRoam;
static float g_fClosest;			// Shortest walk between a zombie and a human this round
static float g_fStuck[16][3];		// The first places where bots got stuck, and how often
static int g_iStuckHere[16];
static int g_iHelped;				// Engineers that hung on their way in this setup
static int g_iStill[2];				// Zombie and human bots that stood still for too long without a reason
static int g_iFreed;				// Human bots that were put next to the gap they hung in
static float g_fStillLongest;
static float g_fStillPlace[3];

void BotMove_OnMapStart()
{
	g_iPush = 0;
}

// How hard the zombie bots push now: what earlier rounds on this map taught, and how this one goes. A few humans
// should be left when the clock runs out, so losing many of them early makes the zombies slower at once.
int BotMove_Push()
{
	if (!g_cvBots.BoolValue || !g_cvBotBalance.BoolValue)
	{
		return 0;
	}
	int push = g_iPush;
	int humans = CountLivingHumans();
	int players = humans + CountZombies();
	if (g_State == ZMState_Running && players > 0 && g_iTimeFull > 0)
	{
		float planned = 0.85 - 0.6 * (1.0 - float(g_iTimeLeft) / float(g_iTimeFull));
		push += RoundToNearest((float(humans) / float(players) - planned) * 15.0);
	}
	push = push > MOVE_PUSH ? MOVE_PUSH : (push < -MOVE_PUSH ? -MOVE_PUSH : push);
	g_iPushLow = push < g_iPushLow ? push : g_iPushLow;
	g_iPushHigh = push > g_iPushHigh ? push : g_iPushHigh;
	return push;
}

int BotMove_PushBack()
{
	int push = BotMove_Push();
	return push > MOVE_PUSH_BACK ? MOVE_PUSH_BACK : (push < -MOVE_PUSH_BACK ? -MOVE_PUSH_BACK : push);
}

// What a hit by a human bot, or by its sentry, leaves of its damage on a zombie bot. A few zombies run into
// twenty guns that hardly miss, so without this they only win by luck. Hits by real players always count in full.
float BotMove_Takes()
{
	return g_fTakes;
}

// Both sides should have a chance, on every map and with any number of players.
void BotMove_Learn(int survivors, float lasted)
{
	// The clearer one side won, the bigger the step
	int step;
	if (survivors > 0)
	{
		step = survivors * 2 > g_iHumansAtStart ? 3 : (survivors * 4 > g_iHumansAtStart ? 2 : 1);
	}
	else
	{
		step = lasted * 4.0 < float(g_iTimeFull) ? -3 : (lasted * 2.0 < float(g_iTimeFull) ? -2 : -1);
	}
	g_iPush += step;
	g_iPush = g_iPush > MOVE_PUSH ? MOVE_PUSH : (g_iPush < -MOVE_PUSH ? -MOVE_PUSH : g_iPush);
	if (g_cvBotBalance.BoolValue)
	{
		LogMessage("Bots: the zombie bots push at %d in the next round (%d to %d).", g_iPush, -MOVE_PUSH, MOVE_PUSH);
	}
}

void BotMove_Clear()
{
	g_bHome = false;
	g_bHunt = false;
	g_iFloods++;
	g_iBlocks = 0;
	g_iStuck = 0;
	g_fSlowest = 0.0;
	g_fRushUntil = 0.0;
	g_fRushFrom = 0.0;
	g_iRushes = 0;
	g_fTakes = 1.0;
	g_fTakesLeast = 1.0;
	g_iLast = 0;
	g_fNextRoam = 0.0;
	g_iBack = 0;
	g_iBackNear = 0;
	g_iMoved = 0;
	g_iMovedSeen = 0;
	g_iPushLow = MOVE_PUSH;
	g_iPushHigh = -MOVE_PUSH;
	g_fClosest = NAV_FAR;
	for (int i = 0; i < sizeof(g_iStuckHere); i++)
	{
		g_iStuckHere[i] = 0;
	}
	g_iHelped = 0;
	g_iFreed = 0;
	g_iStill[0] = 0;
	g_iStill[1] = 0;
	g_fStillLongest = 0.0;
	for (int client = 1; client <= MaxClients; client++)
	{
		g_Mind[client].known = NAV_NONE;
		g_Mind[client].wanderUntil = 0.0;
		g_Mind[client].stillSince = 0.0;
		g_Mind[client].helped = false;
		g_Mind[client].mode = Move_Free;
		g_Mind[client].area = NAV_NONE;
		g_Mind[client].hasPost = false;
		g_Mind[client].returning = false;
		g_Mind[client].nextThink = 0.0;
		g_Mind[client].freeUntil = 0.0;
		g_Mind[client].placeTime = 0.0;
		g_Mind[client].next = NAV_NONE;
		g_Mind[client].busySince = 0.0;
		g_Mind[client].ignoreUntil = 0.0;
		g_Mind[client].waitSince = 0.0;
	}
}

// The place to hold is known, or has moved.
void BotMove_SetHome(int area)
{
	g_iHome = area;
	BotMove_FloodHome();
	g_bHome = true;
	for (int client = 1; client <= MaxClients; client++)
	{
		g_Mind[client].hasPost = false;
	}
}

static void BotMove_FloodHome()
{
	int start[1];
	start[0] = g_iHome;
	Nav_Flood(NavField_Home, start, 1, NAV_FAR, true);
	g_fHomeFlood = GetGameTime();
}

bool BotMove_WantsPost(int client)
{
	// In the setup the zombies of the last round are humans again, their role just does not say so yet
	if (!IsPlaying(client) || !IsFakeClient(client) || !HasClass(client) || g_Mind[client].hasPost
		|| (g_State == ZMState_Running && IsZombie(client)))
	{
		return false;
	}
	TFClassType class = view_as<TFClassType>(GetEntProp(client, Prop_Send, "m_iDesiredPlayerClass"));
	return class != TFClass_Engineer && class != TFClass_Medic;
}

void BotMove_SetPost(int client, const float post[3])
{
	g_Mind[client].post = post;
	g_Mind[client].hasPost = true;
}

// The zombies are loose.
void BotMove_Start()
{
	g_iFloods++;
	for (g_iTurn = 0; g_iTurn < 2; g_iTurn++)
	{
		BotMove_Flood(g_iTurn);
	}
	CreateTimer(MOVE_FLOOD, Timer_Flood, g_iFloods, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_Flood(Handle timer, any floods)
{
	if (floods != g_iFloods || g_State != ZMState_Running)
	{
		return Plugin_Stop;
	}
	if (g_cvBots.BoolValue)
	{
		BotMove_Flood(++g_iTurn % 2);
		BotMove_CheckGathering();
		BotMove_CheckProgress();
		BotMove_CheckLast();
		BotMove_CheckStill();
		int push = BotMove_Push();
		g_fTakes = push > 0 ? 1.0 - MOVE_PUSH_TAKES * push : 1.0;
		g_fTakesLeast = g_fTakes < g_fTakesLeast ? g_fTakes : g_fTakesLeast;
	}
	return Plugin_Continue;
}

static void BotMove_Flood(int turn)
{
	float began = GetEngineTime();
	switch (turn)
	{
		case 0:
		{
			int starts[MAXPLAYERS + 1];
			int count = BotMove_HumanAreas(starts, false);
			if (count == 0)
			{
				count = BotMove_HumanAreas(starts, true);
			}
			if (count > 0)		// Or the zombies go on to where the humans were
			{
				g_bHunt = true;
				Nav_Flood(NavField_Hunt, starts, count, NAV_FAR, true);
			}
			BotMove_FindBlocks();
		}
		case 1:
		{
			if (g_bHunt)
			{
				BotMove_FloodAside();
			}
		}
	}
	float took = (GetEngineTime() - began) * 1000.0;
	g_fSlowest = took > g_fSlowest ? took : g_fSlowest;
}

static int BotMove_HumanAreas(int starts[MAXPLAYERS + 1], bool hidden)
{
	int count;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsLivingHuman(client) || (!hidden && BotMove_IsHidden(client)))
		{
			continue;
		}
		float origin[3];
		GetClientAbsOrigin(client, origin);
		g_Mind[client].area = Nav_Nearest(origin, 300.0, g_Mind[client].area);
		g_Mind[client].known = g_Mind[client].area != NAV_NONE ? g_Mind[client].area : g_Mind[client].known;
		if (g_Mind[client].known != NAV_NONE)
		{
			starts[count++] = g_Mind[client].known;
		}
	}
	return count;
}

static bool BotMove_IsHidden(int client)
{
	return TF2_IsPlayerInCondition(client, TFCond_Cloaked) || TF2_IsPlayerInCondition(client, TFCond_Disguised);
}

// A second way to the humans, around the one most zombies take.
static void BotMove_FloodAside()
{
	static int busy[1024];
	int count;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsPlaying(client) || !IsZombie(client) || !IsPlayerAlive(client) || BotMove_GoesAside(client))
		{
			continue;
		}
		int area = g_Mind[client].area;
		while (area != NAV_NONE && count < sizeof(busy) && Nav_Cost(NavField_Hunt, area) > 400.0)
		{
			area = Nav_From(NavField_Hunt, area);
			if (area != NAV_NONE && !Nav_IsBusy(area))
			{
				Nav_SetBusy(area, true);
				busy[count++] = area;
			}
			else
			{
				break;
			}
		}
	}
	int starts[MAXPLAYERS + 1];
	int humans = BotMove_HumanAreas(starts, false);
	if (humans == 0)
	{
		humans = BotMove_HumanAreas(starts, true);
	}
	if (humans > 0)
	{
		Nav_Flood(NavField_Aside, starts, humans, NAV_FAR, true);
	}
	for (int i = 0; i < count; i++)
	{
		Nav_SetBusy(busy[i], false);
	}
}

// One zombie bot in three.
static bool BotMove_GoesAside(int client)
{
	return IsFakeClient(client) && (GetClientUserId(client) + g_iFloods) % 3 == 0;
}

static void BotMove_FindBlocks()
{
	static const char classes[][] = { "obj_sentrygun", "obj_dispenser", "obj_teleporter" };
	g_iBlocks = 0;
	for (int i = 0; i < sizeof(classes); i++)
	{
		int building = -1;
		while (g_iBlocks < MOVE_BLOCKS && (building = FindEntityByClassname(building, classes[i])) != -1)
		{
			if (GetEntProp(building, Prop_Send, "m_iTeamNum") != TEAM_HUMAN || GetEntProp(building, Prop_Send, "m_bCarried"))
			{
				continue;
			}
			g_iBlock[g_iBlocks] = EntIndexToEntRef(building);
			g_iBlockKind[g_iBlocks] = i;
			GetEntPropVector(building, Prop_Send, "m_vecOrigin", g_fBlock[g_iBlocks]);
			g_iBlocks++;
		}
	}
}

// Every frame for every player: anything that is not a walking bot leaves at once.
Action BotMove_Run(int client, int &buttons, float vel[3], float angles[3])
{
	if ((g_State != ZMState_Running && g_State != ZMState_Setup) || !g_cvBots.BoolValue || !IsFakeClient(client) || !IsPlayerAlive(client))
	{
		return Plugin_Continue;
	}
	float now = GetGameTime();
	if (now >= g_Mind[client].nextThink)
	{
		g_Mind[client].nextThink = now + MOVE_THINK;
		BotMove_Think(client, now);
	}
	if (g_Mind[client].mode == Move_Free)
	{
		return Plugin_Continue;
	}
	buttons &= ~(IN_FORWARD | IN_BACK | IN_MOVELEFT | IN_MOVERIGHT);
	vel[0] = 0.0;
	vel[1] = 0.0;
	if (g_Mind[client].mode == Move_Stand)
	{
		return Plugin_Changed;
	}
	float origin[3], way[3], turn[3];
	if (g_Mind[client].look)
	{
		GetClientEyePosition(client, origin);
		SubtractVectors(g_Mind[client].aim, origin, way);
		GetVectorAngles(way, turn);
		angles[0] = turn[0] > 180.0 ? turn[0] - 360.0 : turn[0];
		angles[1] = turn[1] > 180.0 ? turn[1] - 360.0 : turn[1];
	}
	GetClientAbsOrigin(client, origin);
	SubtractVectors(g_Mind[client].goal, origin, way);
	way[2] = 0.0;
	if (GetVectorLength(way) > 8.0)
	{
		GetVectorAngles(way, turn);
		float side = DegToRad(turn[1] - angles[1]);
		vel[0] = Cosine(side) * MOVE_SPEED;
		vel[1] = -Sine(side) * MOVE_SPEED;
		buttons |= vel[0] > 0.0 ? IN_FORWARD : IN_BACK;
	}
	bool ground = (GetEntityFlags(client) & FL_ONGROUND) != 0;
	if (g_Mind[client].jump && ground && now >= g_Mind[client].nextJump)
	{
		buttons |= IN_JUMP;
		g_Mind[client].nextJump = now + 0.7;
	}
	if (g_Mind[client].duck || (g_Mind[client].jump && !ground))
	{
		buttons |= IN_DUCK;
	}
	if (g_Mind[client].attack)
	{
		buttons |= IN_ATTACK;
	}
	return Plugin_Changed;
}

static void BotMove_Think(int client, float now)
{
	g_Mind[client].mode = Move_Free;
	g_Mind[client].look = false;
	g_Mind[client].attack = false;
	g_Mind[client].jump = false;
	g_Mind[client].duck = false;
	g_Mind[client].next = NAV_NONE;
	g_Mind[client].holds = false;
	float origin[3];
	GetClientAbsOrigin(client, origin);
	bool zombie = IsZombie(client);
	if (now < g_Mind[client].freeUntil)
	{
		g_Mind[client].waitSince = 0.0;
		if (g_State == ZMState_Running)
		{
			BotMove_Wander(client, origin, now);
			if (!zombie)
			{
				BotMove_Guard(client, origin);
			}
		}
		return;
	}
	g_Mind[client].area = Nav_Nearest(origin, 300.0, g_Mind[client].area);
	if (zombie)
	{
		BotMove_Zombie(client, origin, now);
		if (g_Mind[client].mode == Move_Free && g_State == ZMState_Running)
		{
			BotMove_Wander(client, origin, now);		// The game's own bot has no objective here, so it would just stand
		}
	}
	else if (IsHuman(client))
	{
		BotMove_Human(client, origin);
		if (g_State == ZMState_Running)
		{
			BotMove_Guard(client, origin);
		}
	}
	if (g_Mind[client].mode == Move_Walk && !g_Mind[client].attack)
	{
		BotMove_CheckStuck(client, origin, now);
	}
	else
	{
		g_Mind[client].place = origin;
		g_Mind[client].placeTime = now;
	}
	if (!g_Mind[client].attack)
	{
		g_Mind[client].busySince = 0.0;
	}
	else if (g_Mind[client].busySince == 0.0)
	{
		g_Mind[client].busySince = now;
	}
	else if (now - g_Mind[client].busySince > MOVE_GIVE_UP)
	{
		g_Mind[client].busySince = 0.0;
		g_Mind[client].ignoreUntil = now + 4.0;
	}
}

static void BotMove_CheckStuck(int client, const float origin[3], float now)
{
	float since = now - g_Mind[client].placeTime;
	if (GetVectorDistance(origin, g_Mind[client].place) > 48.0 || since > 10.0)
	{
		g_Mind[client].place = origin;
		g_Mind[client].placeTime = now;
	}
	else if (since > 2.5)
	{
		int here = BotMove_NoteStuck(origin);
		if (here > 2 && IsZombie(client))
		{
			g_Mind[client].closestTime = now - MOVE_LOST;	// Nobody gets on from here, so do not wait
			g_Mind[client].noWay = true;
		}
		if (g_Mind[client].hasPost && IsHuman(client) && GetVectorDistance(origin, g_Mind[client].post) < 250.0)
		{
			g_Mind[client].post = origin;		// Something stands in the way, and here is as good
			g_Mind[client].placeTime = now;
			return;
		}
		if (g_Mind[client].next != NAV_NONE)
		{
			Nav_Avoid(g_Mind[client].area, g_Mind[client].next);
			if (g_bHome && FloatAbs(now - g_fHomeFlood) > 2.0)
			{
				BotMove_FloodHome();		// Another way for the humans too
			}
		}
		g_Mind[client].ignoreUntil = now + 5.0;
		g_Mind[client].mode = Move_Free;
		g_Mind[client].wanderUntil = 0.0;
		g_Mind[client].freeUntil = now + 1.5;
		g_Mind[client].placeTime = now + 1.5;
	}
	else if (since > 0.8)
	{
		g_Mind[client].jump = true;
	}
}

// A few steps to somewhere: away from where it got stuck, or while it knows no way at all.
static void BotMove_Wander(int client, const float origin[3], float now)
{
	if (now >= g_Mind[client].wanderUntil || BotMove_Distance2D(origin, g_Mind[client].wander) < 30.0)
	{
		g_Mind[client].wander = origin;
		g_Mind[client].wanderUntil = now + 0.5;
		for (int tries = 0; tries < 6; tries++)
		{
			float angles[3], ahead[3], goal[3];
			angles[1] = GetRandomFloat(-180.0, 180.0);
			GetAngleVectors(angles, ahead, NULL_VECTOR, NULL_VECTOR);
			ScaleVector(ahead, GetRandomFloat(120.0, 300.0));
			AddVectors(origin, ahead, goal);
			if (BotMove_IsStraight(origin, goal))
			{
				g_Mind[client].wander = goal;
				g_Mind[client].wanderUntil = now + 2.0;
				break;
			}
		}
	}
	g_Mind[client].mode = Move_Walk;
	g_Mind[client].goal = g_Mind[client].wander;
	g_Mind[client].jump = BotMove_Distance2D(origin, g_Mind[client].wander) < 1.0;
}

// Does anyone just stand around? Waiting for the others, hitting something and holding a place are reasons.
static void BotMove_CheckStill()
{
	float now = GetGameTime();
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsPlaying(client) || !IsFakeClient(client) || !IsPlayerAlive(client))
		{
			g_Mind[client].stillSince = 0.0;
			continue;
		}
		float origin[3];
		GetClientAbsOrigin(client, origin);
		bool zombie = IsZombie(client);
		bool reason = zombie ? (g_Mind[client].attack || g_Mind[client].waitSince > 0.0) : BotMove_MayStand(client, origin);
		if (reason || g_Mind[client].stillSince == 0.0 || GetVectorDistance(origin, g_Mind[client].still) > 60.0)
		{
			g_Mind[client].still = origin;
			g_Mind[client].stillSince = now;
			g_Mind[client].stillNoted = false;
			continue;
		}
		float since = now - g_Mind[client].stillSince;
		if (zombie && since > MOVE_HELP && g_Mind[client].lostLooks < MOVE_LOST_LOOKS - 1)
		{
			g_Mind[client].noWay = true;		// The next look moves it, or the one after that when a human sees it
			g_Mind[client].closestTime = now - MOVE_LOST;
			g_Mind[client].lostLooks = MOVE_LOST_LOOKS - 1;
		}
		else if (!zombie && since > MOVE_HELP && g_State == ZMState_Running && BotMove_FindNextTo(client, origin))
		{
			TeleportEntity(client, origin, NULL_VECTOR, view_as<float>({ 0.0, 0.0, 0.0 }));
			g_iFreed++;
			g_Mind[client].placeTime = now;
			g_Mind[client].freeUntil = 0.0;
			continue;
		}
		if (since > MOVE_STILL && !g_Mind[client].stillNoted)
		{
			g_Mind[client].stillNoted = true;
			g_iStill[zombie ? 0 : 1]++;
			LogMessage("Bots: %N stands still at %.0f %.0f %.0f without a reason (class %d, way %d, area %d, post %d).", client,
				origin[0], origin[1], origin[2], TF2_GetPlayerClass(client), g_Mind[client].mode, g_Mind[client].area, g_Mind[client].hasPost);
		}
		if (since > g_fStillLongest)
		{
			g_fStillLongest = since;
			g_fStillPlace = origin;
		}
	}
}

// A free place for a human bot that hangs in a gap it cannot jump out of: the closest one next to it. On a ledge or a
// railing there is no area below it, so the last one it was on counts. Without any it goes back to its post.
static bool BotMove_FindNextTo(int client, float origin[3])
{
	int area = g_Mind[client].area != NAV_NONE ? g_Mind[client].area : g_Mind[client].known;
	float closest = 600.0, best[3];
	if (area != NAV_NONE)
	{
		BotMove_TryPlace(client, origin, area, closest, best);
		for (int link = Nav_FirstLink(area); link < Nav_FirstLink(area + 1); link++)
		{
			int next = Nav_LinkTo(link);
			BotMove_TryPlace(client, origin, next, closest, best);
			for (int further = Nav_FirstLink(next); further < Nav_FirstLink(next + 1); further++)
			{
				BotMove_TryPlace(client, origin, Nav_LinkTo(further), closest, best);
			}
		}
	}
	if (closest >= 600.0)
	{
		if (!g_Mind[client].hasPost)
		{
			return false;
		}
		best = g_Mind[client].post;
		best[2] += 12.0;
		if (!Respawn_IsFree(client, best))
		{
			return false;
		}
	}
	origin = best;
	return true;
}

// Keeps the middle of this area when it is free and closer than the best one so far.
static void BotMove_TryPlace(int client, const float origin[3], int area, float &closest, float best[3])
{
	float place[3];
	Nav_Center(area, place);
	place[2] = Nav_Height(area, place[0], place[1]) + 12.0;
	float distance = GetVectorDistance(origin, place);
	if (distance > 64.0 && distance < closest && Respawn_IsFree(client, place))
	{
		closest = distance;
		best = place;
	}
}

static bool BotMove_MayStand(int client, const float origin[3])
{
	if (g_Mind[client].holds || (g_Mind[client].hasPost && GetVectorDistance(origin, g_Mind[client].post) < 250.0))
	{
		return true;
	}
	if (g_Player[client].marked && g_Mind[client].mode == Move_Stand)
	{
		return true;		// Healing at a dispenser
	}
	TFClassType class = TF2_GetPlayerClass(client);
	return (class == TFClass_Engineer || class == TFClass_Medic) && g_bHome && g_Mind[client].area != NAV_NONE
		&& Nav_Cost(NavField_Home, g_Mind[client].area) < MOVE_LEASH;
}

// How often bots got stuck here in this round.
static int BotMove_NoteStuck(const float origin[3])
{
	g_iStuck++;
	for (int i = 0; i < sizeof(g_iStuckHere); i++)
	{
		if (g_iStuckHere[i] == 0)
		{
			g_fStuck[i] = origin;
		}
		if (GetVectorDistance(g_fStuck[i], origin) < 150.0)
		{
			return ++g_iStuckHere[i];
		}
	}
	return 0;
}

// ---- Zombies

static void BotMove_Zombie(int client, const float origin[3], float now)
{
	bool waited = g_Mind[client].waitSince > 0.0;
	float waitSince = g_Mind[client].waitSince;
	g_Mind[client].waitSince = 0.0;
	if (g_State != ZMState_Running || !g_bHunt)
	{
		return;
	}
	float there[3];
	if (Special_Kind(client) != ZMSpecial_None
		&& Special_BotThinks(client, origin, BotMove_NearestEnemy(client, origin, 750.0, there), there))
	{
		g_Mind[client].mode = Move_Stand;
		return;
	}
	bool ignore = now < g_Mind[client].ignoreUntil;
	if (!ignore && BotMove_AttackBuilding(client, origin))
	{
		return;
	}
	int human = BotMove_NearestEnemy(client, origin, 700.0, there);
	if (!ignore && human > 0 && FloatAbs(there[2] - origin[2]) < 100.0 && BotMove_IsNearOnFoot(client, origin, there)
		&& BotMove_IsStraight(origin, there))
	{
		BotMove_RunAt(client, origin, there, 60.0);
		return;
	}
	int area = g_Mind[client].area;
	if (area == NAV_NONE)
	{
		return;
	}
	int field = NavField_Hunt;
	if (BotMove_GoesAside(client) && Nav_Cost(NavField_Hunt, area) > 600.0 && Nav_Cost(NavField_Aside, area) < NAV_FAR)
	{
		field = NavField_Aside;
	}
	if (Nav_Cost(field, area) >= NAV_FAR)
	{
		return;
	}
	if (Nav_From(field, area) == NAV_NONE)
	{
		// On the area of a human: at it, also when something stands between the two
		if (human > 0 && FloatAbs(there[2] - origin[2]) < 100.0)
		{
			BotMove_RunAt(client, origin, there, 60.0);
		}
		else if (BotMove_ClosestHuman(origin, there) && BotMove_Distance2D(origin, there) > 80.0)
		{
			g_Mind[client].mode = Move_Walk;
			g_Mind[client].goal = there;
		}
		return;
	}
	bool hold = now >= g_fRushUntil || (now < g_fRushFrom && g_Player[client].role != ZMRole_Alpha);
	if (human == 0 && hold && BotMove_IsGatherPlace(client, origin, area, Nav_From(field, area)))
	{
		g_Mind[client].waitSince = waited ? waitSince : now;
		g_Mind[client].mode = Move_Stand;
		return;
	}
	BotMove_Follow(client, origin, field);
	g_Mind[client].look = true;
	g_Mind[client].aim = g_Mind[client].goal;
	g_Mind[client].aim[2] += 60.0;
}

// In sight or not.
static bool BotMove_ClosestHuman(const float origin[3], float there[3])
{
	float closest = NAV_FAR;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsLivingHuman(client))
		{
			continue;
		}
		float place[3];
		GetClientAbsOrigin(client, place);
		float distance = GetVectorDistance(origin, place);
		if (distance < closest)
		{
			closest = distance;
			there = place;
		}
	}
	return closest < NAV_FAR;
}

// False across a gap or a fence: the human is in sight there, but the walk is far longer than the way it looks.
static bool BotMove_IsNearOnFoot(int client, const float origin[3], const float there[3])
{
	int area = g_Mind[client].area;
	float cost = area == NAV_NONE ? NAV_FAR : Nav_Cost(NavField_Hunt, area);
	return cost >= NAV_FAR || cost < GetVectorDistance(origin, there) * 2.0 + 300.0;
}

// The last place on the way that no human sees.
static bool BotMove_IsGatherPlace(int client, const float origin[3], int area, int next)
{
	float cost = Nav_Cost(NavField_Hunt, area);
	if (cost < MOVE_GATHER_NEAR || cost > MOVE_GATHER_FAR)
	{
		return false;
	}
	float ahead[3], further[3], place[3];
	Nav_Center(next, ahead);
	int after = Nav_From(NavField_Hunt, next);
	Nav_Center(after == NAV_NONE ? next : after, further);
	bool seen = cost < MOVE_GATHER_NEAR + 300.0;
	for (int other = 1; other <= MaxClients; other++)
	{
		if (other == client || !IsLivingHuman(other))
		{
			continue;
		}
		GetClientAbsOrigin(other, place);
		if (GetVectorDistance(origin, place) > MOVE_SIGHT)
		{
			continue;
		}
		if (BotMove_InSight(origin, place))
		{
			return false;
		}
		seen = seen || BotMove_InSight(ahead, place) || BotMove_InSight(further, place);
	}
	return seen;
}

// Most of the zombies are here, or the first one waited long enough: go.
static void BotMove_CheckGathering()
{
	float now = GetGameTime();
	if (now < g_fRushUntil)
	{
		return;
	}
	int waiting, zombies, alphas;
	float first = now;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsPlaying(client) || !IsFakeClient(client) || !IsZombie(client) || !IsPlayerAlive(client))
		{
			continue;
		}
		zombies++;
		if (g_Mind[client].waitSince > 0.0)
		{
			waiting++;
			alphas += g_Player[client].role == ZMRole_Alpha ? 1 : 0;
			first = g_Mind[client].waitSince < first ? g_Mind[client].waitSince : first;
		}
	}
	if (waiting > 0 && (waiting * 10 >= zombies * 6 || now - first > MOVE_GATHER_TIME))
	{
		g_fRushUntil = now + MOVE_RUSH_TIME;
		g_fRushFrom = alphas > 0 ? now + MOVE_LEAD : now;
		g_iRushes++;
	}
}

static bool BotMove_IsSeen(const float origin[3])
{
	for (int client = 1; client <= MaxClients; client++)
	{
		float place[3];
		if (IsLivingHuman(client))
		{
			GetClientAbsOrigin(client, place);
			if (GetVectorDistance(origin, place) < MOVE_SIGHT && BotMove_InSight(origin, place))
			{
				return true;
			}
		}
	}
	return false;
}

// A place a short walk from the humans that none of them sees.
bool BotMove_FindAmbush(int client, float origin[3])
{
	if (!g_bHunt || g_State != ZMState_Running || !g_cvBots.BoolValue)
	{
		return false;
	}
	int push = BotMove_PushBack() > 0 ? BotMove_PushBack() : 0;
	float nearest = MOVE_AMBUSH_NEAR - 80.0 * push;
	float furthest = MOVE_AMBUSH_FAR - 250.0 * push;
	return BotMove_FindUnseen(client, origin, nearest, furthest) || BotMove_FindUnseen(client, origin, furthest, MOVE_AMBUSH_ANY)
		|| BotMove_FindUnseen(client, origin, MOVE_AMBUSH_ANY, NAV_FAR - 1.0);
}

static bool BotMove_FindUnseen(int client, float origin[3], float nearest, float furthest)
{
	for (int tries = 0, looked = 0; tries < 1500 && looked < 40; tries++)
	{
		int area = GetRandomInt(0, Nav_Count() - 1);
		float cost = Nav_Cost(NavField_Hunt, area);
		float x, y;
		Nav_Size(area, x, y);
		if (cost < nearest || cost > furthest || x < 60.0 || y < 60.0 || Nav_IsCrouch(area))
		{
			continue;
		}
		looked++;
		float place[3];
		Nav_Center(area, place);
		place[2] = Nav_Height(area, place[0], place[1]) + 12.0;
		if (Respawn_IsFree(client, place) && !BotMove_IsSeen(place))
		{
			origin = place;
			return true;
		}
	}
	return false;
}

void BotMove_NoteBack(bool near)
{
	g_iBack++;
	g_iBackNear += near ? 1 : 0;
}

// A zombie bot that gets no closer, whatever the reason, starts again near the humans, where none of them sees it. It leaves in sight only after some looks in vain.
static void BotMove_CheckProgress()
{
	float now = GetGameTime();
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsPlaying(client) || !IsFakeClient(client) || !IsZombie(client) || !IsPlayerAlive(client))
		{
			g_Mind[client].closest = NAV_FAR;
			g_Mind[client].closestTime = now;
			g_Mind[client].lostLooks = 0;
			g_Mind[client].noWay = false;
			continue;
		}
		int area = g_Mind[client].area;
		float cost = area == NAV_NONE ? NAV_FAR : Nav_Cost(NavField_Hunt, area);
		g_fClosest = cost < g_fClosest ? cost : g_fClosest;
		if (cost < g_Mind[client].closest - 150.0)
		{
			g_Mind[client].closest = cost;
			g_Mind[client].noWay = false;
			g_Mind[client].closestTime = now;
			g_Mind[client].lostLooks = 0;
		}
		if (cost < MOVE_CLOSE && !g_Mind[client].noWay)
		{
			g_Mind[client].closestTime = now;
			g_Mind[client].lostLooks = 0;
		}
		else if (g_Mind[client].attack || g_Mind[client].waitSince > 0.0)
		{
			g_Mind[client].closestTime += MOVE_FLOOD;		// The clock stands still, or waiting again and again hides a dead end
		}
		if (now - g_Mind[client].closestTime < MOVE_LOST)
		{
			continue;
		}
		float origin[3];
		GetClientAbsOrigin(client, origin);
		g_Mind[client].closestTime = now - MOVE_LOST + 3.0;		// The next look, when this one changes nothing
		bool seen = BotMove_IsSeen(origin);
		if ((!seen || g_Mind[client].lostLooks >= MOVE_LOST_LOOKS) && BotMove_FindAmbush(client, origin))
		{
			TeleportEntity(client, origin, NULL_VECTOR, view_as<float>({ 0.0, 0.0, 0.0 }));
			g_Mind[client].closest = NAV_FAR;
			g_Mind[client].closestTime = now;
			g_Mind[client].lostLooks = 0;
			g_Mind[client].noWay = false;
			g_iMoved++;
			g_iMovedSeen += seen ? 1 : 0;
			continue;
		}
		g_Mind[client].lostLooks++;
	}
}

static void BotMove_RunAt(int client, const float origin[3], const float there[3], float height)
{
	float distance = GetVectorDistance(origin, there);
	g_Mind[client].mode = Move_Walk;
	g_Mind[client].goal = there;
	g_Mind[client].aim = there;
	g_Mind[client].aim[2] += height;
	g_Mind[client].look = true;
	g_Mind[client].attack = distance < 125.0;
	g_Mind[client].jump = distance < 160.0 && there[2] - origin[2] > 40.0;
}

// A sentry gun close by comes first, other buildings only when they are in the way.
static bool BotMove_AttackBuilding(int client, const float origin[3])
{
	for (int i = 0; i < g_iBlocks; i++)
	{
		float distance = GetVectorDistance(origin, g_fBlock[i]);
		if (distance > (g_iBlockKind[i] == 0 ? 250.0 : 90.0) || EntRefToEntIndex(g_iBlock[i]) <= MaxClients)
		{
			continue;
		}
		if (FloatAbs(g_fBlock[i][2] - origin[2]) < 60.0 && BotMove_IsStraight(origin, g_fBlock[i]))
		{
			// A teleporter is so flat that a swing only reaches it from a crouch
			bool flat = g_iBlockKind[i] == 2;
			BotMove_RunAt(client, origin, g_fBlock[i], flat ? 10.0 : 40.0);
			g_Mind[client].duck = flat;
			return true;
		}
	}
	return false;
}

// ---- Humans

// They hold their post and shoot. The game's own bot aims and fires, but it also runs at what it shoots at, so while
// zombies are loose it only walks by itself when none of them is near.
static void BotMove_Human(int client, const float origin[3])
{
	TFClassType class = TF2_GetPlayerClass(client);
	bool running = g_State == ZMState_Running;
	if (client == g_iLast)
	{
		BotMove_Last(client, origin);
		return;
	}
	if (!running && class == TFClass_Engineer)
	{
		BotMove_HelpBuilder(client, origin);
		return;
	}
	float there[3];
	if (running && Ability_PuddleAt(origin, 30.0, there) != -1 && BotMove_Leave(client, origin, there))
	{
		return;
	}
	int zombie = running ? BotMove_NearestEnemy(client, origin, MOVE_WATCH, there) : 0;
	if (zombie > 0 && GetVectorDistance(origin, there) < MOVE_STEP_BACK && !BotMove_AtSentry(client, origin)
		&& BotMove_StepBack(client, origin))
	{
		return;
	}
	if (running && g_Player[client].marked && BotMove_ToDispenser(client, origin))
	{
		return;
	}
	float home = g_bHome && g_Mind[client].area != NAV_NONE ? Nav_Cost(NavField_Home, g_Mind[client].area) : NAV_FAR;
	if (home >= NAV_FAR)
	{
		if (running)
		{
			BotMove_ToFriend(client, origin);
		}
		return;
	}
	bool helper = class == TFClass_Engineer || class == TFClass_Medic;
	bool hungry = running && zombie == 0 && BotMove_NeedsSupplies(client);
	if (running && !helper && !g_Mind[client].hasPost && home < MOVE_LEASH * 0.5 && BotMove_IsApart(client, origin, home < 120.0))
	{
		BotMove_SetPost(client, origin);		// There were too few of them, and here is as good
	}
	if (g_Mind[client].hasPost && !hungry)
	{
		BotMove_ToPost(client, origin);
		return;
	}
	if (home > (hungry ? MOVE_LEASH_HUNGRY : (helper || !running ? MOVE_LEASH : MOVE_LEASH * 0.5)))
	{
		g_Mind[client].returning = true;
	}
	else if (home < MOVE_LEASH * 0.5)
	{
		g_Mind[client].returning = false;
	}
	if (g_Mind[client].returning || (running && !helper && !hungry))
	{
		BotMove_Follow(client, origin, NavField_Home);
	}
}

// In the setup the game walks the Engineers to their building spots. One that hangs on the way is walked by this plugin,
// which goes around what stops it, until it is close to the place.
static void BotMove_HelpBuilder(int client, const float origin[3])
{
	int area = g_Mind[client].area;
	if (!g_bHome || area == NAV_NONE)
	{
		return;
	}
	float now = GetGameTime();
	float home = Nav_Cost(NavField_Home, area);
	if (home < MOVE_LEASH * 0.5 || home >= NAV_FAR || (!g_Mind[client].helped && BotMove_HasSentry(client)))
	{
		g_Mind[client].helped = false;
		g_Mind[client].stillSince = now;
		return;
	}
	if (!g_Mind[client].helped)
	{
		if (g_Mind[client].stillSince == 0.0 || GetVectorDistance(origin, g_Mind[client].still) > 60.0)
		{
			g_Mind[client].still = origin;
			g_Mind[client].stillSince = now;
		}
		if (now - g_Mind[client].stillSince < MOVE_BUILDER_HELP)
		{
			return;
		}
		g_Mind[client].helped = true;
		g_iHelped++;
	}
	BotMove_Follow(client, origin, NavField_Home);
}

static bool BotMove_HasSentry(int client)
{
	int building = -1;
	while ((building = FindEntityByClassname(building, "obj_sentrygun")) != -1)
	{
		if (GetEntPropEnt(building, Prop_Send, "m_hBuilder") == client)
		{
			return true;
		}
	}
	return false;
}

int BotMove_Helped()
{
	return g_iHelped;
}

// The last word about every step of a human bot: never at a zombie that is near. Back from it, or stand and shoot.
static void BotMove_Guard(int client, const float origin[3])
{
	int mode = g_Mind[client].mode;
	if (mode == Move_Stand)
	{
		return;
	}
	TFClassType class = TF2_GetPlayerClass(client);
	bool helper = class == TFClass_Engineer || class == TFClass_Medic;
	float there[3];
	if (BotMove_NearestEnemy(client, origin, helper ? MOVE_WATCH_HELPER : MOVE_WATCH, there) == 0
		|| (mode == Move_Free && BotMove_AtSentry(client, origin)))
	{
		return;
	}
	if (mode == Move_Walk)
	{
		float way[3], zombie[3];
		SubtractVectors(g_Mind[client].goal, origin, way);
		SubtractVectors(there, origin, zombie);
		way[2] = 0.0;
		zombie[2] = 0.0;
		NormalizeVector(way, way);
		NormalizeVector(zombie, zombie);
		if (GetVectorDotProduct(way, zombie) < 0.3)
		{
			return;
		}
	}
	g_Mind[client].jump = false;
	g_Mind[client].duck = false;
	g_Mind[client].next = NAV_NONE;
	if (GetVectorDistance(origin, there) < MOVE_STEP_BACK && BotMove_StepBack(client, origin))
	{
		return;
	}
	g_Mind[client].mode = Move_Stand;
	g_Mind[client].holds = true;
}

// An Engineer next to a sentry gun of the humans repairs it, whatever comes.
static bool BotMove_AtSentry(int client, const float origin[3])
{
	if (TF2_GetPlayerClass(client) != TFClass_Engineer)
	{
		return false;
	}
	for (int i = 0; i < g_iBlocks; i++)
	{
		if (g_iBlockKind[i] == 0 && GetVectorDistance(origin, g_fBlock[i]) < 200.0)
		{
			return true;
		}
	}
	return false;
}

// Nobody else has a post right here.
static bool BotMove_IsApart(int client, const float origin[3], bool anywhere)
{
	for (int other = 1; other <= MaxClients && !anywhere; other++)
	{
		if (other != client && g_Mind[other].hasPost && IsLivingHuman(other) && GetVectorDistance(origin, g_Mind[other].post) < 70.0)
		{
			return false;
		}
	}
	return true;
}

// Without a place to hold, for example on a map without a mesh, they stay together.
static void BotMove_ToFriend(int client, const float origin[3])
{
	float closest = 1500.0, there[3];
	for (int other = 1; other <= MaxClients; other++)
	{
		if (other == client || !IsLivingHuman(other))
		{
			continue;
		}
		float place[3];
		GetClientAbsOrigin(other, place);
		float distance = GetVectorDistance(origin, place);
		if (distance < closest)
		{
			closest = distance;
			there = place;
		}
	}
	if (closest > 200.0 && closest < 1500.0 && BotMove_IsStraight(origin, there))
	{
		g_Mind[client].mode = Move_Walk;
		g_Mind[client].goal = there;
	}
}

// A marked human gets rid of the mark by healing.
static bool BotMove_ToDispenser(int client, const float origin[3])
{
	int best = -1;
	float bestDistance = 900.0;
	for (int i = 0; i < g_iBlocks; i++)
	{
		float distance = GetVectorDistance(origin, g_fBlock[i]);
		if (g_iBlockKind[i] == 1 && distance < bestDistance && EntRefToEntIndex(g_iBlock[i]) > MaxClients)
		{
			bestDistance = distance;
			best = i;
		}
	}
	if (best == -1 || GetGameTime() < g_Mind[client].ignoreUntil || !BotMove_IsStraight(origin, g_fBlock[best]))
	{
		return false;
	}
	g_Mind[client].mode = bestDistance < 75.0 ? Move_Stand : Move_Walk;
	g_Mind[client].goal = g_fBlock[best];
	return true;
}

// Nobody is left to hold a place with: the last human keeps running, and the game's own bot shoots on the way.
static void BotMove_CheckLast()
{
	float now = GetGameTime();
	int last, living;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsLivingHuman(client))
		{
			last = client;
			living++;
		}
	}
	if (living != 1 || !IsFakeClient(last) || g_iHumansAtStart < 3)
	{
		g_iLast = 0;
		return;
	}
	int area = g_Mind[last].area;
	if (area == NAV_NONE || (g_iLast == last && now < g_fNextRoam && Nav_Cost(NavField_Home, area) > 200.0))
	{
		return;
	}
	float origin[3];
	GetClientAbsOrigin(last, origin);
	int best = NAV_NONE;
	float bestScore = -NAV_FAR;
	for (int tries = 0, rated = 0; tries < 600 && rated < 30; tries++)
	{
		int to = GetRandomInt(0, Nav_Count() - 1);
		float walk = Nav_Cost(NavField_Hunt, to);
		if (walk < 700.0 || walk > 3500.0 || Nav_IsCrouch(to))
		{
			continue;
		}
		rated++;
		float place[3], middle[3];
		Nav_Center(to, place);
		AddVectors(origin, place, middle);
		ScaleVector(middle, 0.5);
		float score = BotMove_ZombieDistance(place) + BotMove_ZombieDistance(middle);
		if (score > bestScore)
		{
			bestScore = score;
			best = to;
		}
	}
	g_fNextRoam = now + MOVE_ROAM;
	if (best == NAV_NONE)
	{
		return;
	}
	if (g_iLast != last)
	{
		LogMessage("Bots: the last human is a bot and keeps running.");
	}
	g_iLast = last;
	BotMove_SetHome(best);
}

// How far the closest living zombie is from here, up to 2500 units.
static float BotMove_ZombieDistance(const float origin[3])
{
	float closest = 2500.0;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlaying(client) && IsZombie(client) && IsPlayerAlive(client))
		{
			float place[3];
			GetClientAbsOrigin(client, place);
			float distance = GetVectorDistance(origin, place);
			closest = distance < closest ? distance : closest;
		}
	}
	return closest;
}

static void BotMove_Last(int client, const float origin[3])
{
	float there[3];
	if (BotMove_NearestEnemy(client, origin, MOVE_STEP_BACK, there) > 0 && BotMove_StepBack(client, origin))
	{
		return;
	}
	if (g_Mind[client].area != NAV_NONE && Nav_Cost(NavField_Home, g_Mind[client].area) < NAV_FAR)
	{
		BotMove_Follow(client, origin, NavField_Home);
	}
}

static void BotMove_ToPost(int client, const float origin[3])
{
	float distance = GetVectorDistance(origin, g_Mind[client].post);
	if (distance < 45.0)
	{
		g_Mind[client].mode = Move_Stand;
		return;
	}
	int area = g_Mind[client].area;
	if (Nav_From(NavField_Home, area) == NAV_NONE || (distance < 700.0 && GetGameTime() >= g_Mind[client].ignoreUntil
		&& BotMove_IsStraight(origin, g_Mind[client].post)))
	{
		g_Mind[client].mode = Move_Walk;
		g_Mind[client].goal = g_Mind[client].post;
		return;
	}
	BotMove_Follow(client, origin, NavField_Home);
}

static bool BotMove_NeedsSupplies(int client)
{
	if (GetClientHealth(client) * 5 < MaxHealth(client) * 2)
	{
		return true;
	}
	int weapon = GetPlayerWeaponSlot(client, 0);
	if (weapon == -1 || !HasEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType"))
	{
		return false;
	}
	int type = GetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType");
	return type > 0 && GetEntProp(client, Prop_Send, "m_iAmmo", _, type) == 0;
}

// One step away from all zombies that are near, rather toward the post than into a corner. The bot keeps looking at
// them, so it shoots on the way.
static bool BotMove_StepBack(int client, const float origin[3])
{
	static float zombies[MAXPLAYERS + 1][3];
	int count;
	for (int other = 1; other <= MaxClients; other++)
	{
		if (IsPlaying(other) && IsZombie(other) && IsPlayerAlive(other))
		{
			GetClientAbsOrigin(other, zombies[count]);
			count += GetVectorDistance(origin, zombies[count]) < MOVE_WATCH ? 1 : 0;
		}
	}
	float here = BotMove_Closest(origin, zombies, count);
	float toPost = g_Mind[client].hasPost ? GetVectorDistance(origin, g_Mind[client].post) : 0.0;
	float best;
	float offset = GetRandomFloat(0.0, 45.0);
	for (int i = 0; i < 8; i++)
	{
		float angles[3], ahead[3], goal[3], further[3];
		angles[1] = offset + 45.0 * i;
		GetAngleVectors(angles, ahead, NULL_VECTOR, NULL_VECTOR);
		ScaleVector(ahead, 130.0);
		AddVectors(origin, ahead, goal);
		float gain = BotMove_Closest(goal, zombies, count) - here;
		if (gain < 20.0)
		{
			continue;
		}
		float score = gain + 100.0;
		if (g_Mind[client].hasPost)
		{
			score += (toPost - GetVectorDistance(goal, g_Mind[client].post)) * 0.4;
		}
		if (score <= best || !BotMove_IsStraight(origin, goal))
		{
			continue;
		}
		AddVectors(goal, ahead, further);
		score -= BotMove_IsStraight(goal, further) ? 0.0 : 80.0;
		if (score > best)
		{
			best = score;
			g_Mind[client].goal = goal;
		}
	}
	if (best <= 0.0)
	{
		return false;
	}
	g_Mind[client].mode = Move_Walk;
	return true;
}

// Out of a burning puddle by the shortest way that is clear.
static bool BotMove_Leave(int client, const float origin[3], const float middle[3])
{
	float out[3], turn[3];
	SubtractVectors(origin, middle, out);
	GetVectorAngles(out, turn);
	static const float sides[] = { 0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0 };
	for (int i = 0; i < sizeof(sides); i++)
	{
		float angles[3], ahead[3], goal[3];
		angles[1] = turn[1] + sides[i];
		GetAngleVectors(angles, ahead, NULL_VECTOR, NULL_VECTOR);
		ScaleVector(ahead, 170.0);
		AddVectors(origin, ahead, goal);
		if (BotMove_IsStraight(origin, goal))
		{
			g_Mind[client].mode = Move_Walk;
			g_Mind[client].goal = goal;
			return true;
		}
	}
	return false;
}

static float BotMove_Closest(const float origin[3], const float places[MAXPLAYERS + 1][3], int count)
{
	float closest = NAV_FAR;
	for (int i = 0; i < count; i++)
	{
		float distance = GetVectorDistance(origin, places[i]);
		closest = distance < closest ? distance : closest;
	}
	return closest;
}

// ---- Both

// One step along a field: into the next area, or first back onto the mesh.
static void BotMove_Follow(int client, const float origin[3], int field)
{
	int area = g_Mind[client].area;
	int next = Nav_From(field, area);
	if (next == NAV_NONE)
	{
		return;
	}
	float goal[3];
	Nav_Toward(area, origin, goal);
	if (Nav_Contains(area, origin) || GetVectorDistance(origin, goal) < 40.0)
	{
		Nav_Through(area, next, origin, goal);
		g_Mind[client].jump = Nav_Height(next, goal[0], goal[1]) - origin[2] > 18.0 && BotMove_Distance2D(origin, goal) < 80.0;
		int after = Nav_From(field, next);
		if (after != NAV_NONE && BotMove_Distance2D(origin, goal) < 25.0)
		{
			Nav_Through(next, after, origin, goal);
		}
	}
	g_Mind[client].next = next;
	g_Mind[client].duck = Nav_IsCrouch(area) || Nav_IsCrouch(next);
	g_Mind[client].mode = Move_Walk;
	g_Mind[client].goal = goal;
}

static float BotMove_Distance2D(const float a[3], const float b[3])
{
	return SquareRoot((a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]));
}

// The closest player of the other side in sight.
static int BotMove_NearestEnemy(int client, const float origin[3], float reach, float there[3])
{
	bool zombie = IsZombie(client);
	int nearest;
	for (int other = 1; other <= MaxClients; other++)
	{
		if (other == client || !IsClientInGame(other) || !IsPlayerAlive(other) || !(zombie ? IsHuman(other) : IsZombie(other)))
		{
			continue;
		}
		float place[3];
		GetClientAbsOrigin(other, place);
		float distance = GetVectorDistance(origin, place);
		distance *= zombie && TF2_IsPlayerInCondition(other, TFCond_Milked) ? 0.5 : 1.0;		// Covered in slime
		if (distance >= reach || (zombie && distance > 150.0 && BotMove_IsHidden(other)) || !BotMove_InSight(origin, place))
		{
			continue;
		}
		reach = distance;
		nearest = other;
		there = place;
	}
	return nearest;
}

static bool BotMove_InSight(const float from[3], const float to[3])
{
	float a[3], b[3];
	a = from;
	b = to;
	a[2] += 60.0;
	b[2] += 60.0;
	TR_TraceRayFilter(a, b, MASK_SOLID, RayType_EndPoint, BotMove_TraceMap);
	return !TR_DidHit();
}

// Can a player run there in a straight line, without a wall or a hole on the way?
static bool BotMove_IsStraight(const float from[3], const float to[3])
{
	static const float mins[3] = { -20.0, -20.0, 0.0 };
	static const float maxs[3] = { 20.0, 20.0, 50.0 };
	float a[3], b[3], point[3], below[3];
	a = from;
	b = to;
	a[2] += 20.0;
	b[2] += 20.0;
	TR_TraceHullFilter(a, b, mins, maxs, MASK_PLAYERSOLID, BotMove_TraceMap);
	if (TR_DidHit())
	{
		return false;
	}
	int steps = RoundToCeil(GetVectorDistance(a, b) / 90.0);
	steps = steps > 6 ? 6 : steps;
	for (int i = 1; i <= steps; i++)
	{
		for (int axis = 0; axis < 3; axis++)
		{
			point[axis] = a[axis] + (b[axis] - a[axis]) * float(i) / float(steps);
		}
		below = point;
		below[2] -= 120.0;
		TR_TraceRayFilter(point, below, MASK_PLAYERSOLID, RayType_EndPoint, BotMove_TraceMap);
		if (!TR_DidHit())
		{
			return false;
		}
	}
	return true;
}

// The map and its props. Players and buildings move or go away.
public bool BotMove_TraceMap(int entity, int mask)
{
	if (entity > 0 && entity <= MaxClients)
	{
		return false;
	}
	for (int i = 0; i < g_iBlocks; i++)
	{
		if (entity > 0 && EntRefToEntIndex(g_iBlock[i]) == entity)
		{
			return false;
		}
	}
	return true;
}

void BotMove_Report()
{
	LogMessage("Bots: got stuck %d times, the zombies attacked in %d waves, the slowest look at the map took %.1f ms.", g_iStuck,
		g_iRushes, g_fSlowest);
	LogMessage("Bots: zombie bots came back %d times, %d of them out of sight near the humans. %d more got no closer and were moved there, %d of them in sight.",
		g_iBack, g_iBackNear, g_iMoved, g_iMovedSeen);
	if (g_iPushLow <= g_iPushHigh)
	{
		LogMessage("Bots: the zombie bots pushed between %d and %d in this round, and took at least %.0f%% of the damage by bots.", g_iPushLow, g_iPushHigh,
			g_fTakesLeast * 100.0);
	}
	LogMessage("Bots: %d zombie bots and %d human bots stood still for more than %.0f s without a reason, the longest %.0f s at %.0f %.0f %.0f. %d human bots were helped out of a gap.",
		g_iStill[0], g_iStill[1], MOVE_STILL, g_fStillLongest, g_fStillPlace[0], g_fStillPlace[1], g_fStillPlace[2], g_iFreed);
	LogMessage("Bots: the closest a zombie bot came to a human was a walk of %.0f units.", g_fClosest);
	int worst;
	for (int i = 1; i < sizeof(g_iStuckHere); i++)
	{
		worst = g_iStuckHere[i] > g_iStuckHere[worst] ? i : worst;
	}
	if (g_iStuckHere[worst] > 3)
	{
		LogMessage("Bots: %d of these were around %.0f %.0f %.0f.", g_iStuckHere[worst], g_fStuck[worst][0], g_fStuck[worst][1],
			g_fStuck[worst][2]);
	}
}
