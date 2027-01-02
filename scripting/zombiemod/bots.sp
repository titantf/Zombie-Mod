// Bots that know the mode. TF2's own bots aim, build and repair, botmove.sp walks them, and
// this file tells them what to play and where. In the setup they spread out over the classes, a place to hold is
// chosen, and the Engineers get their building spots there. Without a navigation mesh only
// the classes are chosen.

#define BOTS_HOLD_REACH 600.0		// Walking distance that still belongs to the place
#define BOTS_SAMPLES 80				// Places compared when choosing one to hold
#define BOTS_MAX_POSTS 64
#define BOTS_FOLLOW_AFTER 10			// Seconds between two looks at where the real players went
#define BOTS_MAX_SPOTS 6			// Sentry spots, when there is no sentry limit
#define BOTS_FALL_BACK 2			// How often in a round the human bots give up a place
#define BOTS_FALL_BACK_AFTER 20		// Seconds they hold one at least

// Who gets a post first. The front looks at the way the zombies come.
static const TFClassType g_PostOrder[] =
{
	TFClass_Heavy, TFClass_Pyro, TFClass_Sniper, TFClass_Soldier, TFClass_DemoMan, TFClass_Scout, TFClass_Spy
};

static const TFClassType g_Classes[] =
{
	TFClass_Engineer, TFClass_Medic, TFClass_Heavy, TFClass_Soldier, TFClass_DemoMan, TFClass_Pyro, TFClass_Sniper, TFClass_Scout
};
static const float g_fShare[] = { 3.0, 2.0, 3.0, 2.0, 2.0, 2.0, 1.0, 1.0 };

static bool g_bMesh;
static int g_iSetup;				// Goes up with every setup, so an old timer does nothing
static bool g_bHold;
static float g_fHold[3];
static float g_fLastHold[3];
static ArrayList g_hHints;			// Entity references of what this file put into the map
static float g_fReleased;
static float g_fHalfGone;
static int g_iFollow;				// Seconds since the last look at the real players
static float g_fTogether;			// Sum over the seconds: share of the human bots at the place
static int g_iTogether;
static float g_fSpots[BOTS_MAX_SPOTS + 1][3];	// Where the sentries of this place go
static int g_iSpots;
static int g_iHolders;				// Human bots when they came to this place
static int g_iHeld;					// Seconds since then
static int g_iFallBacks;

void Bots_OnMapStart()
{
	g_bHold = false;
	g_fLastHold = NULL_VECTOR;
	BotMove_OnMapStart();
	delete g_hHints;
	g_hHints = new ArrayList();
	char reason[64];
	float began = GetEngineTime();
	g_bMesh = Nav_Load(reason, sizeof(reason));
	if (g_bMesh)
	{
		LogMessage("Bots: read a navigation mesh of %d areas in %.0f ms.", Nav_Count(), (GetEngineTime() - began) * 1000.0);
	}
	else
	{
		LogMessage("Bots: no navigation mesh (%s), so they only spread out over the classes.", reason);
	}
}

void Bots_Clear()
{
	g_bHold = false;
	g_iSpots = 0;
	g_iFallBacks = 0;
	BotMove_Clear();
	if (g_hHints == null)
	{
		return;
	}
	for (int i = 0; i < g_hHints.Length; i++)
	{
		int entity = EntRefToEntIndex(g_hHints.Get(i));
		if (entity > MaxClients)
		{
			RemoveEntity(entity);
		}
	}
	g_hHints.Clear();
}

// Before the players of a new setup spawn.
void Bots_OnSetup()
{
	Bots_Clear();
	g_iSetup++;
	if (!g_cvBots.BoolValue || !Bots_Any())
	{
		return;
	}
	Bots_SpreadClasses();
	if (g_bMesh)
	{
		Nav_ForgetAvoided();		// Other doors may be open in this round
	}
	if (!g_bMesh || !Bots_MeasureMap())
	{
		return;
	}
	if (!Bots_AnyRealPlayer())
	{
		Bots_Hold(false, NULL_VECTOR);
		return;
	}
	// Real players first get the time to walk to where they want to be.
	float wait = g_cvSetupTime.FloatValue * 0.25;
	CreateTimer(wait < 15.0 ? wait : 15.0, Timer_FollowPlayers, g_iSetup, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_FollowPlayers(Handle timer, any setup)
{
	if (setup != g_iSetup || g_State != ZMState_Setup || !g_cvBots.BoolValue)
	{
		return Plugin_Stop;
	}
	float place[3];
	bool near = Bots_FindPlayers(place);
	if (!Bots_Hold(near, place))
	{
		return Plugin_Stop;
	}
	// An Engineer only looks for a building spot after a spawn.
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsLivingHuman(client) && IsFakeClient(client) && TF2_GetPlayerClass(client) == TFClass_Engineer)
		{
			Buildings_Remove(client);
			Respawn_Now(client);
		}
	}
	return Plugin_Stop;
}

bool Bots_Any()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlaying(client) && IsFakeClient(client))
		{
			return true;
		}
	}
	return false;
}

static bool Bots_AnyRealPlayer()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlaying(client) && !IsFakeClient(client) && HasClass(client))
		{
			return true;
		}
	}
	return false;
}

// Real players keep what they play. The bots fill in what is missing, an Engineer and a
// Medic first, and then whatever is the furthest below its share.
static void Bots_SpreadClasses()
{
	int count[sizeof(g_Classes)];
	int bots[MAXPLAYERS + 1];
	int botCount, realCount;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsPlaying(client) || !HasClass(client))
		{
			continue;
		}
		if (IsFakeClient(client))
		{
			bots[botCount++] = client;
			continue;
		}
		realCount++;
		int class = GetEntProp(client, Prop_Send, "m_iDesiredPlayerClass");
		for (int i = 0; i < sizeof(g_Classes); i++)
		{
			if (view_as<int>(g_Classes[i]) == class)
			{
				count[i]++;
			}
		}
	}
	SortIntegers(bots, botCount, Sort_Random);
	int engineers = Bots_EngineerLimit();
	for (int i = 0; i < botCount; i++)
	{
		int pick = Bots_NextClass(count, engineers);
		count[pick]++;
		TF2_SetPlayerClass(bots[i], g_Classes[pick]);
	}
	char line[192], name[16];
	for (int i = 0; i < sizeof(g_Classes); i++)
	{
		ClassName(g_Classes[i], name, sizeof(name));
		Format(line, sizeof(line), "%s%s%s %d", line, i > 0 ? ", " : "", name, count[i]);
	}
	LogMessage("Bots: %d bots spread out around %d real players: %s.", botCount, realCount, line);
}

static int Bots_NextClass(const int count[sizeof(g_Classes)], int engineers)
{
	if (engineers > 0 && count[0] == 0)
	{
		return 0;
	}
	if (count[1] == 0)
	{
		return 1;
	}
	int best = 2;
	float bestFill = NAV_FAR;
	for (int i = 0; i < sizeof(g_Classes); i++)
	{
		float fill = float(count[i] + 1) / g_fShare[i];
		if (fill < bestFill && (i > 0 || count[0] < engineers))
		{
			best = i;
			bestFill = fill;
		}
	}
	return best;
}

// An Engineer more than the sentry limit would build for nothing.
static int Bots_EngineerLimit()
{
	int limit = g_cvBotEngineers.IntValue;
	int sentries = g_cvMaxSentries.IntValue;
	return sentries > 0 && sentries < limit ? sentries : limit;
}

// How far it is to walk from where each side comes from. Maps with several stages move their
// spawns, so this runs for every round.
static bool Bots_MeasureMap()
{
	bool humans = Bots_MeasureFrom(NavField_Humans, TEAM_HUMAN);
	bool zombies = Bots_MeasureFrom(NavField_Zombies, TEAM_ZOMBIE);
	if (!humans && !zombies)
	{
		LogMessage("Bots: no spawn is on the navigation mesh, so there is no place to hold.");
		return false;
	}
	if (!humans)
	{
		Bots_MeasureFrom(NavField_Humans, TEAM_ZOMBIE);
	}
	if (!zombies)
	{
		Bots_MeasureFrom(NavField_Zombies, TEAM_HUMAN);
	}
	return true;
}

static bool Bots_MeasureFrom(int field, int team)
{
	int starts[64];
	int count;
	int spawn = -1;
	while (count < sizeof(starts) && (spawn = FindEntityByClassname(spawn, "info_player_teamspawn")) != -1)
	{
		if (GetEntProp(spawn, Prop_Data, "m_iTeamNum") != team || GetEntProp(spawn, Prop_Data, "m_bDisabled"))
		{
			continue;
		}
		float origin[3];
		GetEntPropVector(spawn, Prop_Data, "m_vecAbsOrigin", origin);
		int area = Nav_Nearest(origin);
		if (area != NAV_NONE)
		{
			starts[count++] = area;
		}
	}
	if (count > 0)
	{
		Nav_Flood(field, starts, count);
	}
	return count > 0;
}

// Where most of the real players are, once they left their spawn.
static bool Bots_FindPlayers(float place[3])
{
	int most;
	for (int client = 1; client <= MaxClients; client++)
	{
		float origin[3];
		if (!IsLivingHuman(client) || IsFakeClient(client))
		{
			continue;
		}
		GetClientAbsOrigin(client, origin);
		int area = Nav_Nearest(origin);
		if (area == NAV_NONE || Nav_Cost(NavField_Humans, area) < 500.0 || Nav_Cost(NavField_Humans, area) >= NAV_FAR)
		{
			continue;
		}
		int together;
		for (int other = 1; other <= MaxClients; other++)
		{
			float there[3];
			if (IsLivingHuman(other) && !IsFakeClient(other))
			{
				GetClientAbsOrigin(other, there);
				together += GetVectorDistance(origin, there) < 800.0 ? 1 : 0;
			}
		}
		if (together > most)
		{
			most = together;
			place = origin;
		}
	}
	return most > 0;
}

// The best of some random places.
static int Bots_Choose(bool near, const float place[3], int &ways)
{
	int hold = NAV_NONE;
	float best = NAV_FAR;
	for (int tries = 0, rated = 0; tries < BOTS_SAMPLES * 10 && rated < BOTS_SAMPLES; tries++)
	{
		int area = GetRandomInt(0, Nav_Count() - 1);
		int entrances;
		float score;
		if (!Bots_RateArea(area, near, place, entrances, score))
		{
			continue;
		}
		rated++;
		if (score < best)
		{
			best = score;
			hold = area;
			ways = entrances;
		}
	}
	return hold;
}

// Chooses the place to hold and puts the building spots into it.
static bool Bots_Hold(bool near, const float place[3])
{
	float began = GetEngineTime();
	int ways;
	int hold = Bots_Choose(near, place, ways);
	if (hold == NAV_NONE && near)
	{
		hold = Nav_Nearest(place);
	}
	if (hold == NAV_NONE)
	{
		LogMessage("Bots: found no place to hold on this map.");
		return false;
	}
	Nav_Center(hold, g_fHold);
	g_fLastHold = g_fHold;
	g_bHold = true;
	int spots = Bots_PlaceHints(hold);
	BotMove_SetHome(hold);
	int posts = Bots_GivePosts(hold);
	LogMessage("Bots: %s at %.0f %.0f %.0f, %d ways in, %.0f units from the human spawn and %.0f from the zombies. %d sentry spots, %d posts. Found in %.0f ms.",
		near ? "hold with the real players" : "hold", g_fHold[0], g_fHold[1], g_fHold[2], ways, Nav_Cost(NavField_Humans, hold),
		Nav_Cost(NavField_Zombies, hold), spots, posts, (GetEngineTime() - began) * 1000.0);
	return true;
}

// Lower is better: few ways in, room for everyone, close to the humans, far from the zombies.
static bool Bots_RateArea(int area, bool near, const float place[3], int &entrances, float &score)
{
	float x, y, center[3];
	Nav_Size(area, x, y);
	Nav_Center(area, center);
	if (x < 90.0 || y < 90.0 || (near && GetVectorDistance(center, place) > 700.0))
	{
		return false;
	}
	float humans = Nav_Cost(NavField_Humans, area);
	float zombies = Nav_Cost(NavField_Zombies, area);
	if (humans >= NAV_FAR || zombies >= NAV_FAR || (!near && (humans < 400.0 || humans > 5000.0 || zombies < 1000.0)))
	{
		return false;
	}
	int start[1];
	start[0] = area;
	Nav_Flood(NavField_Near, start, 1, BOTS_HOLD_REACH);
	float room;
	entrances = Bots_CountEntrances(room);
	if (entrances == 0)
	{
		return false;
	}
	score = entrances * 1000.0 + humans * 0.3 - (zombies < 5000.0 ? zombies : 5000.0) * 0.3 + GetRandomFloat(0.0, 600.0);
	if (room < 300000.0)
	{
		score += 1500.0;
	}
	if (Bots_LowDoor(area))
	{
		score += 3000.0;	// Everyone gets stuck in it, and the zombies hardly come through
	}
	if (GetVectorDistance(center, g_fLastHold) < 800.0)
	{
		score += 800.0;		// Another place than in the last round
	}
	return true;
}

// Does the zombies' way in go through something so low that they have to crouch?
static bool Bots_LowDoor(int area)
{
	float here = Nav_Cost(NavField_Zombies, area);
	for (int step = area; step != NAV_NONE && here - Nav_Cost(NavField_Zombies, step) < BOTS_HOLD_REACH; step = Nav_From(NavField_Zombies, step))
	{
		if (Nav_IsCrouch(step))
		{
			return true;
		}
	}
	return false;
}

// Areas just outside the place, counted once for everything within a doorway of each other.
static int Bots_CountEntrances(float &room)
{
	float doors[24][3];
	int count;
	room = 0.0;
	for (int area = 0; area < Nav_Count(); area++)
	{
		if (Nav_Cost(NavField_Near, area) >= NAV_FAR)
		{
			continue;
		}
		float x, y;
		Nav_Size(area, x, y);
		room += x * y;
		for (int link = Nav_FirstLink(area); link < Nav_FirstLink(area + 1); link++)
		{
			int to = Nav_LinkTo(link);
			if (Nav_Cost(NavField_Near, to) < NAV_FAR || Nav_Cost(NavField_Zombies, to) >= NAV_FAR || count >= sizeof(doors))
			{
				continue;
			}
			float center[3];
			Nav_Center(to, center);
			bool known;
			for (int i = 0; i < count && !known; i++)
			{
				known = GetVectorDistance(doors[i], center) < 300.0;
			}
			if (!known)
			{
				doors[count++] = center;
			}
		}
	}
	return count;
}

// Building spots that look at the way the zombies come. TF2's Engineers walk to a
// bot_hint_sentrygun of their team, build a sentry on it and a dispenser behind it.
static int Bots_PlaceHints(int hold)
{
	int start[1];
	start[0] = hold;
	Nav_Flood(NavField_Near, start, 1, BOTS_HOLD_REACH);
	int wanted = g_cvMaxSentries.IntValue;
	if (wanted <= 0 || wanted > BOTS_MAX_SPOTS)
	{
		wanted = BOTS_MAX_SPOTS;
	}
	int count;
	while (count < wanted)
	{
		float origin[3], angles[3];
		int spot = Bots_NextSpot(hold, g_fSpots, count, origin);
		if (spot == NAV_NONE)
		{
			break;
		}
		Bots_FaceZombies(spot, origin, angles);
		Bots_AddHint("bot_hint_sentrygun", origin, angles);
		g_fSpots[count++] = origin;
	}
	g_iSpots = count;
	if (count == 0)
	{
		return 0;
	}
	float arrival[3], back[3];
	int area = Bots_NextSpot(hold, g_fSpots, count, arrival);
	if (area != NAV_NONE)
	{
		Bots_FaceZombies(area, arrival, back);
		Bots_AddHint("bot_hint_teleporter_exit", arrival, back);
	}
	// Engineers wait for an objective before they do anything. This one has no size, so
	// nothing can touch it.
	Bots_AddHint("func_capturezone", g_fHold, NULL_VECTOR);
	return count;
}

// The next spot: in the place, on level ground, clear, and apart from the ones before it.
static int Bots_NextSpot(int hold, const float spots[BOTS_MAX_SPOTS + 1][3], int count, float origin[3])
{
	int best = NAV_NONE;
	float bestScore = -NAV_FAR;
	for (int area = 0; area < Nav_Count(); area++)
	{
		float cost = Nav_Cost(NavField_Near, area);
		float x, y, ground[3];
		Nav_Size(area, x, y);
		if (cost > BOTS_HOLD_REACH * 0.75 || x < 75.0 || y < 75.0)
		{
			continue;
		}
		Nav_Center(area, ground);
		float apart = 250.0;
		for (int i = 0; i < count; i++)
		{
			float distance = GetVectorDistance(ground, spots[i]);
			apart = distance < apart ? distance : apart;
		}
		float score = apart * 2.0 - cost;
		if (apart < 130.0 || score <= bestScore || !Bots_IsClear(hold, ground))
		{
			continue;
		}
		best = area;
		bestScore = score;
		origin = ground;
	}
	return best;
}

// Every human bot that fights gets its own place to stand: in sight of the middle, and when
// there are too few of those, anywhere in the place. Heavies, Soldiers and Demomen stand where the zombies
// come in, Pyros next to the sentries and Snipers at the back.
static int Bots_GivePosts(int hold)
{
	float posts[BOTS_MAX_POSTS][3];
	int wanted;
	for (int client = 1; client <= MaxClients; client++)
	{
		wanted += BotMove_WantsPost(client) ? 1 : 0;
	}
	int count = Bots_FindPosts(hold, posts, 0, BOTS_HOLD_REACH * 0.75, true);
	if (count < wanted)
	{
		count = Bots_FindPosts(hold, posts, count, BOTS_HOLD_REACH, false);
	}
	float walk[BOTS_MAX_POSTS];
	for (int i = 0; i < count; i++)
	{
		int area = Nav_Nearest(posts[i]);
		walk[i] = area == NAV_NONE ? 0.0 : Nav_Cost(NavField_Zombies, area);
	}
	int given;
	for (int i = 0; i < sizeof(g_PostOrder); i++)
	{
		for (int client = 1; client <= MaxClients && given < count; client++)
		{
			if (!BotMove_WantsPost(client) || GetEntProp(client, Prop_Send, "m_iDesiredPlayerClass") != view_as<int>(g_PostOrder[i]))
			{
				continue;
			}
			int pick = given;
			float best = NAV_FAR;
			for (int j = given; j < count; j++)
			{
				float score = Bots_RatePost(g_PostOrder[i], posts[j], walk[j]);
				if (score < best)
				{
					best = score;
					pick = j;
				}
			}
			BotMove_SetPost(client, posts[pick]);
			posts[pick] = posts[given];
			walk[pick] = walk[given++];
		}
	}
	return given;
}

// Lower is better for this class.
static float Bots_RatePost(TFClassType class, const float post[3], float walk)
{
	walk = walk > 50000.0 ? 50000.0 : walk;
	switch (class)
	{
		case TFClass_Heavy, TFClass_Soldier, TFClass_DemoMan:
		{
			return walk + GetRandomFloat(0.0, 150.0);
		}
		case TFClass_Sniper:
		{
			return GetRandomFloat(0.0, 150.0) - walk;
		}
		case TFClass_Pyro:
		{
			float closest = 2000.0;
			for (int i = 0; i < g_iSpots; i++)
			{
				float distance = GetVectorDistance(post, g_fSpots[i]);
				closest = distance < closest ? distance : closest;
			}
			return closest + GetRandomFloat(0.0, 100.0);
		}
	}
	return GetRandomFloat(0.0, 1000.0);
}

// A big area has room for several posts.
static int Bots_FindPosts(int hold, float posts[BOTS_MAX_POSTS][3], int count, float reach, bool sight)
{
	int start = GetRandomInt(0, Nav_Count() - 1);
	for (int i = 0; i < Nav_Count() && count < BOTS_MAX_POSTS; i++)
	{
		int area = (start + i) % Nav_Count();
		float x, y;
		Nav_Size(area, x, y);
		if (Nav_Cost(NavField_Near, area) > reach || x < 50.0 || y < 50.0 || Nav_IsCrouch(area))
		{
			continue;
		}
		int wide = x < 200.0 ? 1 : (x < 500.0 ? RoundToFloor(x / 100.0) : 5);
		int deep = y < 200.0 ? 1 : (y < 500.0 ? RoundToFloor(y / 100.0) : 5);
		float corner[3];
		Nav_Center(area, corner);
		corner[0] -= x * 0.5;
		corner[1] -= y * 0.5;
		for (int part = 0; part < wide * deep && count < BOTS_MAX_POSTS; part++)
		{
			float ground[3];
			ground[0] = corner[0] + x * (float(part % wide) + 0.5) / float(wide);
			ground[1] = corner[1] + y * (float(part / wide) + 0.5) / float(deep);
			ground[2] = Nav_Height(area, ground[0], ground[1]);
			bool apart = true;
			for (int j = 0; j < count && apart; j++)
			{
				apart = GetVectorDistance(ground, posts[j]) > 75.0;
			}
			if (apart && Bots_IsClear(hold, ground, sight))
			{
				posts[count++] = ground;
			}
		}
	}
	return count;
}

// Level, dry and free of walls, and on request in sight of the middle.
static bool Bots_IsClear(int hold, float origin[3], bool sight = true)
{
	static const float mins[3] = { -34.0, -34.0, 0.0 };
	static const float maxs[3] = { 34.0, 34.0, 70.0 };
	float from[3], to[3], normal[3];
	from = origin;
	to = origin;
	from[2] += 50.0;
	to[2] -= 100.0;
	TR_TraceRayFilter(from, to, MASK_PLAYERSOLID, RayType_EndPoint, Bots_TraceWorld);
	if (!TR_DidHit())
	{
		return false;
	}
	TR_GetPlaneNormal(null, normal);
	TR_GetEndPosition(origin);
	if (normal[2] < 0.9 || TR_GetPointContents(origin) & (CONTENTS_WATER | CONTENTS_SLIME))
	{
		return false;
	}
	from = origin;
	from[2] += 10.0;
	TR_TraceHullFilter(from, from, mins, maxs, MASK_PLAYERSOLID, Bots_TraceWorld);
	if (TR_DidHit())
	{
		return false;
	}
	if (!sight)
	{
		return true;
	}
	// In sight of the middle, so the sentries and the players cover each other
	Nav_Center(hold, to);
	from[2] += 50.0;
	to[2] += 60.0;
	TR_TraceRayFilter(from, to, MASK_SOLID, RayType_EndPoint, Bots_TraceWorld);
	return !TR_DidHit();
}

public bool Bots_TraceWorld(int entity, int mask)
{
	return entity == 0 || entity > MaxClients;
}

// Goes back along the zombies' shortest way to here and looks at where it was 500 units before.
static void Bots_FaceZombies(int area, const float origin[3], float angles[3])
{
	float point[3], way[3];
	int step = area;
	float here = Nav_Cost(NavField_Zombies, area);
	while (Nav_From(NavField_Zombies, step) != NAV_NONE && here - Nav_Cost(NavField_Zombies, step) < 500.0)
	{
		step = Nav_From(NavField_Zombies, step);
	}
	Nav_Center(step, point);
	SubtractVectors(point, origin, way);
	GetVectorAngles(way, angles);
	angles[0] = 0.0;
	angles[2] = 0.0;
}

static void Bots_AddHint(const char[] class, const float origin[3], const float angles[3])
{
	int entity = CreateEntityByName(class);
	if (entity == -1)
	{
		return;
	}
	char team[4];
	IntToString(TEAM_HUMAN, team, sizeof(team));
	DispatchKeyValue(entity, "TeamNum", team);
	DispatchKeyValueVector(entity, "origin", origin);
	DispatchKeyValueVector(entity, "angles", angles);
	DispatchSpawn(entity);
	// The game reads TeamNum only while it loads a map, and bots look for a capture zone of their own team
	SetEntProp(entity, Prop_Send, "m_iTeamNum", TEAM_HUMAN);
	if (StrEqual(class, "func_capturezone"))
	{
		SetEntProp(entity, Prop_Send, "m_nSolidType", 0);
	}
	g_hHints.Push(EntIndexToEntRef(entity));
}

// The zombies are loose: what stands, and who is there?
void Bots_OnRelease()
{
	g_fReleased = GetGameTime();
	g_fHalfGone = 0.0;
	g_fTogether = 0.0;
	g_iTogether = 0;
	g_iFollow = 0;
	g_iHolders = 0;
	g_iHeld = 0;
	if (g_bMesh)
	{
		BotMove_Start();
	}
	if (!g_cvBots.BoolValue || !Bots_Any())
	{
		return;
	}
	int sentries, levels, dispensers, teleporters, humans, there;
	int building = -1;
	while ((building = FindEntityByClassname(building, "obj_sentrygun")) != -1)
	{
		sentries++;
		levels += GetEntProp(building, Prop_Send, "m_iUpgradeLevel");
	}
	while ((building = FindEntityByClassname(building, "obj_dispenser")) != -1)
	{
		dispensers++;
	}
	while ((building = FindEntityByClassname(building, "obj_teleporter")) != -1)
	{
		teleporters++;
	}
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsLivingHuman(client))
		{
			float origin[3];
			GetClientAbsOrigin(client, origin);
			humans++;
			there += g_bHold && GetVectorDistance(origin, g_fHold) < 900.0 ? 1 : 0;
		}
	}
	LogMessage("Bots: built in the setup: %d sentries (%d levels), %d dispensers, %d teleporters. %d of %d humans are at the place to hold.",
		sentries, levels, dispensers, teleporters, there, humans);
}

// Once a second while the round runs.
void Bots_OnTick()
{
	if (g_fHalfGone == 0.0 && CountLivingHumans() * 2 <= g_iHumansAtStart)
	{
		g_fHalfGone = GetGameTime();
	}
	if (!g_bHold || !g_cvBots.BoolValue)
	{
		return;
	}
	int humans, there;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsLivingHuman(client) && IsFakeClient(client))
		{
			float origin[3];
			GetClientAbsOrigin(client, origin);
			humans++;
			there += GetVectorDistance(origin, g_fHold) < 900.0 ? 1 : 0;
		}
	}
	if (humans == 0)
	{
		return;
	}
	g_fTogether += float(there) / float(humans);
	g_iTogether++;
	g_iHolders = humans > g_iHolders ? humans : g_iHolders;
	if (++g_iHeld > BOTS_FALL_BACK_AFTER && humans >= 3 && humans * 5 <= g_iHolders * 3 && g_iFallBacks < BOTS_FALL_BACK)
	{
		Bots_FallBack(humans);
	}
	if (++g_iFollow >= BOTS_FOLLOW_AFTER)
	{
		g_iFollow = 0;
		Bots_FollowPlayers();
	}
}

// The real players left the place: the bots go with them.
static void Bots_FollowPlayers()
{
	float place[3];
	if (!Bots_FindPlayers(place) || GetVectorDistance(place, g_fHold) < 1200.0)
	{
		return;
	}
	int area = Nav_Nearest(place);
	if (area == NAV_NONE)
	{
		return;
	}
	int posts = Bots_MoveTo(area);
	LogMessage("Bots: the real players moved, so the place to hold is now %.0f %.0f %.0f with %d posts.", g_fHold[0], g_fHold[1],
		g_fHold[2], posts);
}

// The buildings stay where they are. Returns the number of posts.
static int Bots_MoveTo(int area)
{
	Nav_Center(area, g_fHold);
	g_iSpots = 0;
	g_iHolders = 0;
	g_iHeld = 0;
	int start[1];
	start[0] = area;
	Nav_Flood(NavField_Near, start, 1, BOTS_HOLD_REACH);
	BotMove_SetHome(area);
	return Bots_GivePosts(area);
}

// Two in five of the human bots are gone and zombies stand in the place: the others leave it together.
static void Bots_FallBack(int humans)
{
	int starts[MAXPLAYERS + 1], ends[MAXPLAYERS + 1];
	int from, to, inside;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsPlaying(client) || !IsPlayerAlive(client))
		{
			continue;
		}
		if (IsHuman(client) && !IsFakeClient(client))
		{
			return;			// The bots stay with the real players
		}
		float origin[3];
		GetClientAbsOrigin(client, origin);
		int area = Nav_Nearest(origin);
		if (IsZombie(client))
		{
			inside += GetVectorDistance(origin, g_fHold) < BOTS_HOLD_REACH ? 1 : 0;
		}
		if (area != NAV_NONE)
		{
			if (IsZombie(client))
			{
				ends[to++] = area;
			}
			else
			{
				starts[from++] = area;
			}
		}
	}
	if (inside < 2 || from == 0 || to == 0)
	{
		return;
	}
	// From here on both are measured from where everyone is now. The next setup measures the spawns again.
	Nav_Flood(NavField_Humans, starts, from);
	Nav_Flood(NavField_Zombies, ends, to);
	g_fLastHold = g_fHold;
	g_iFallBacks++;
	int ways;
	int area = Bots_Choose(false, NULL_VECTOR, ways);
	if (area == NAV_NONE)
	{
		g_iHeld = 0;
		return;
	}
	float walk = Nav_Cost(NavField_Humans, area);
	int posts = Bots_MoveTo(area);
	LogMessage("Bots: the place is overrun, so the last %d go to %.0f %.0f %.0f together, a walk of %.0f units. %d ways in, %d posts.", humans,
		g_fHold[0], g_fHold[1], g_fHold[2], walk, ways, posts);
}

void Bots_OnEnd(int survivors)
{
	if (!Bots_Any())
	{
		return;
	}
	float now = GetGameTime();
	LogMessage("Bots: the humans lasted %.0f s, half of them were gone after %.0f s, %d survived.", now - g_fReleased,
		(g_fHalfGone > 0.0 ? g_fHalfGone : now) - g_fReleased, survivors);
	if (g_bHold && g_iTogether > 0)
	{
		LogMessage("Bots: on average %.0f%% of the human bots were at the place to hold.", g_fTogether / float(g_iTogether) * 100.0);
	}
	if (g_bMesh && g_cvBots.BoolValue)
	{
		BotMove_Report();
		BotMove_Learn(survivors, now - g_fReleased);
	}
}
