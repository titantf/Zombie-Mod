// The map's navigation mesh (maps/<map>.nav), the same file TF2's own bots walk on. SourceMod
// has no functions for it, so this file reads it: walkable areas, and which ones connect.
// Reading it happens once for each map. Floods are the expensive part: a few milliseconds each.

#define NAV_MAX_AREAS 12000
#define NAV_MAX_LINKS 90000
#define NAV_MAX_ID 65536
#define NAV_NONE -1
#define NAV_FAR 9999999.0
#define NAV_STEP 18.0			// Players walk up a step this high
#define NAV_JUMP 66.0			// And get up this high with a jump and a crouch
#define NAV_WALL 8000.0			// Extra distance over a link that is higher: only when there is no other way

enum
{
	NavField_Humans,		// Walking distance from where humans spawn
	NavField_Zombies,		// Walking distance from where zombies spawn
	NavField_Near,			// Walking distance from the middle of the place to hold
	NavField_Home,			// Walking distance to the middle of the place, and the way there
	NavField_Hunt,			// Walking distance to the nearest human, and the way there
	NavField_Aside,			// The same, around the ways most zombies take
	NAV_FIELDS
}

static int g_iAreas;
static int g_iLinks;
static float g_fCornerA[NAV_MAX_AREAS][3];		// Lowest x and y
static float g_fCornerB[NAV_MAX_AREAS][3];		// Highest x and y
static float g_fCornerC[NAV_MAX_AREAS];			// Height of the corner at the highest x and lowest y
static float g_fCornerD[NAV_MAX_AREAS];			// Height of the corner at the lowest x and highest y
static bool g_bCrouch[NAV_MAX_AREAS];
static bool g_bBusy[NAV_MAX_AREAS];				// NavField_Aside goes around these
static float g_fAvoid[NAV_MAX_LINKS];			// Extra distance for each link, where bots got stuck
static bool g_bWall[NAV_MAX_LINKS];				// The mesh connects these, but the step up is too high for a player
static int g_iWalls;
static int g_iFirstLink[NAV_MAX_AREAS + 1];
static int g_iLinkTo[NAV_MAX_LINKS];
static int g_iFirstBack[NAV_MAX_AREAS + 1];		// The same links the other way round: who leads here?
static int g_iBackFrom[NAV_MAX_LINKS];
static int g_iBackLink[NAV_MAX_LINKS];
static int g_iAreaOfId[NAV_MAX_ID];

static float g_fCost[NAV_FIELDS][NAV_MAX_AREAS];
static int g_iFrom[NAV_FIELDS][NAV_MAX_AREAS];	// The area before this one on the shortest way

static int g_iHeap;
static int g_iHeapArea[NAV_MAX_LINKS];
static float g_fHeapCost[NAV_MAX_LINKS];

int Nav_Count()
{
	return g_iAreas;
}

// Links that no player gets up.
int Nav_Walls()
{
	return g_iWalls;
}

void Nav_Forget()
{
	g_iAreas = 0;
	g_iLinks = 0;
}

// False when the map has no mesh, or one this file cannot read. The reason is for the log.
bool Nav_Load(char[] reason, int length)
{
	Nav_Forget();
	char path[PLATFORM_MAX_PATH];
	GetCurrentMap(path, sizeof(path));
	Format(path, sizeof(path), "maps/%s.nav", path);
	File file = OpenFile(path, "rb", true, "GAME");
	if (file == null)
	{
		strcopy(reason, length, "this map has none");
		return false;
	}
	bool good = Nav_Read(file, reason, length);
	delete file;
	if (!good)
	{
		Nav_Forget();
		return false;
	}
	Nav_ResolveLinks();
	return true;
}

static bool Nav_Read(File file, char[] reason, int length)
{
	int magic, version, subVersion, count, value;
	if (!file.ReadInt32(magic) || magic != view_as<int>(0xFEEDFACE) || !file.ReadInt32(version))
	{
		strcopy(reason, length, "the file is not a mesh");
		return false;
	}
	if (version < 9 || version > 16)
	{
		FormatEx(reason, length, "its version %d is unknown", version);
		return false;
	}
	if (version >= 10)
	{
		file.ReadInt32(subVersion);
	}
	Nav_Skip(file, version >= 14 ? 5 : 4);		// Size of the map file, analyzed or not
	file.ReadUint16(count);							// Names of places
	for (int i = 0; i < count; i++)
	{
		file.ReadUint16(value);
		Nav_Skip(file, value);
	}
	if (version > 11)
	{
		Nav_Skip(file, 1);
	}
	if (!file.ReadInt32(count))
	{
		strcopy(reason, length, "the file ends too early");
		return false;
	}
	if (count < 1 || count > NAV_MAX_AREAS)
	{
		FormatEx(reason, length, "it has %d areas", count);
		return false;
	}
	for (int i = 0; i < NAV_MAX_ID; i++)
	{
		g_iAreaOfId[i] = NAV_NONE;
	}
	for (int area = 0; area < count; area++)
	{
		if (!Nav_ReadArea(file, area, version, subVersion))
		{
			FormatEx(reason, length, "area %d of %d is broken", area + 1, count);
			return false;
		}
	}
	g_iFirstLink[count] = g_iLinks;
	g_iAreas = count;
	return true;
}

// Reads on instead of seeking: in the game's own packed files (.vpk) a seek does not end up
// where it should.
static void Nav_Skip(File file, int bytes)
{
	int nothing[256];
	while (bytes >= 4)
	{
		int cells = bytes / 4 < sizeof(nothing) ? bytes / 4 : sizeof(nothing);
		if (file.Read(nothing, cells, 4) != cells)
		{
			return;
		}
		bytes -= cells * 4;
	}
	if (bytes > 0)
	{
		file.Read(nothing, bytes, 1);
	}
}

static bool Nav_ReadArea(File file, int area, int version, int subVersion)
{
	int id, count, spots;
	if (!file.ReadInt32(id) || id < 0 || id >= NAV_MAX_ID)
	{
		return false;
	}
	g_iAreaOfId[id] = area;
	int attributes;
	if (version >= 13)
	{
		file.ReadInt32(attributes);
	}
	else
	{
		file.ReadUint16(attributes);
	}
	g_bCrouch[area] = (attributes & 1) != 0;
	float corners[8];
	if (file.Read(corners, sizeof(corners), 4) != sizeof(corners))
	{
		return false;
	}
	for (int i = 0; i < 3; i++)
	{
		g_fCornerA[area][i] = corners[i];
		g_fCornerB[area][i] = corners[i + 3];
	}
	g_fCornerC[area] = corners[6];
	g_fCornerD[area] = corners[7];
	g_iFirstLink[area] = g_iLinks;
	for (int direction = 0; direction < 4; direction++)
	{
		if (!file.ReadInt32(count) || count < 0 || g_iLinks + count > NAV_MAX_LINKS)
		{
			return false;
		}
		for (int i = 0; i < count; i++)
		{
			file.ReadInt32(g_iLinkTo[g_iLinks++]);
		}
	}
	file.ReadUint8(count);							// Hiding spots
	Nav_Skip(file, count * 17);
	if (version < 15)
	{
		file.ReadUint8(count);						// Approach areas
		Nav_Skip(file, count * 14);
	}
	if (!file.ReadInt32(count) || count < 0)		// Encounter paths
	{
		return false;
	}
	for (int i = 0; i < count; i++)
	{
		Nav_Skip(file, 10);
		if (!file.ReadUint8(spots))
		{
			return false;
		}
		Nav_Skip(file, spots * 5);
	}
	Nav_Skip(file, 2);							// Place
	for (int i = 0; i < 2; i++)						// Ladders up and down: TF2 has none
	{
		if (!file.ReadInt32(count) || count < 0)
		{
			return false;
		}
		Nav_Skip(file, count * 4);
	}
	Nav_Skip(file, version >= 11 ? 24 : 8);	// Earliest arrival of both teams, light
	if (version >= 16)
	{
		if (!file.ReadInt32(count) || count < 0)	// Areas in sight
		{
			return false;
		}
		Nav_Skip(file, count * 5 + 4);
	}
	if (subVersion >= 2)
	{
		Nav_Skip(file, 4);						// TF2's own attributes
	}
	return true;
}

// The file names its areas by number. From here on a link is a place in the lists above.
static void Nav_ResolveLinks()
{
	int kept;
	for (int area = 0; area < g_iAreas; area++)
	{
		int first = g_iFirstLink[area];
		g_iFirstLink[area] = kept;
		for (int link = first; link < g_iFirstLink[area + 1]; link++)
		{
			int id = g_iLinkTo[link];
			int to = id >= 0 && id < NAV_MAX_ID ? g_iAreaOfId[id] : NAV_NONE;
			if (to != NAV_NONE && to != area)
			{
				g_iLinkTo[kept++] = to;
			}
		}
	}
	g_iFirstLink[g_iAreas] = kept;
	g_iLinks = kept;

	for (int area = 0; area <= g_iAreas; area++)
	{
		g_iFirstBack[area] = 0;
	}
	for (int link = 0; link < g_iLinks; link++)
	{
		g_iFirstBack[g_iLinkTo[link]]++;
	}
	int sum;
	for (int area = 0; area <= g_iAreas; area++)
	{
		sum += g_iFirstBack[area];
		g_iFirstBack[area] = sum;		// Where the next area begins; filled from the back
	}
	for (int area = 0; area < g_iAreas; area++)
	{
		for (int link = g_iFirstLink[area]; link < g_iFirstLink[area + 1]; link++)
		{
			int back = --g_iFirstBack[g_iLinkTo[link]];
			g_iBackFrom[back] = area;
			g_iBackLink[back] = link;
		}
	}
	Nav_FindWalls();
	Nav_ForgetAvoided();
}

// Meshes made by the game also link the floor to the high side of a ramp or a ledge. Bots that follow such a link
// run against a wall, so the ways go around it.
static void Nav_FindWalls()
{
	g_iWalls = 0;
	for (int area = 0; area < g_iAreas; area++)
	{
		for (int link = g_iFirstLink[area]; link < g_iFirstLink[area + 1]; link++)
		{
			float low[2], high[2];
			g_bWall[link] = !Nav_Shared(area, g_iLinkTo[link], low, high);
			g_iWalls += g_bWall[link] ? 1 : 0;
		}
	}
}

// What two areas share of each axis, and of that only the part where a player gets up: without a jump when there is
// such a part. False when it is too high everywhere.
static bool Nav_Shared(int area, int next, float low[2], float high[2])
{
	for (int i = 0; i < 2; i++)
	{
		low[i] = g_fCornerA[next][i] > g_fCornerA[area][i] ? g_fCornerA[next][i] : g_fCornerA[area][i];
		high[i] = g_fCornerB[next][i] < g_fCornerB[area][i] ? g_fCornerB[next][i] : g_fCornerB[area][i];
	}
	bool alongX = high[0] - low[0] > 1.0;
	bool alongY = high[1] - low[1] > 1.0;
	if (alongX && alongY)
	{
		return true;		// One lies over the other, so there is no edge to measure
	}
	int axis = alongY ? 1 : 0;
	return Nav_Climb(area, next, axis, low[axis], high[axis], NAV_STEP) || Nav_Climb(area, next, axis, low[axis], high[axis], NAV_JUMP);
}

// Cuts the edge down to the part where the step up is not above the limit.
static bool Nav_Climb(int area, int next, int axis, float &low, float &high, float limit)
{
	float first = Nav_Rise(area, next, axis, low);
	float last = Nav_Rise(area, next, axis, high);
	if (first <= limit && last <= limit)
	{
		return true;
	}
	if (first > limit && last > limit)
	{
		return false;
	}
	float at = low + (high - low) * (limit - first) / (last - first);
	float part = first <= limit ? at - low : high - at;
	if (part < 40.0)
	{
		return false;		// Too narrow for a player
	}
	if (first <= limit)
	{
		high = at;
	}
	else
	{
		low = at;
	}
	return true;
}

// How much higher the next area is where the two meet.
static float Nav_Rise(int area, int next, int axis, float along)
{
	int other = 1 - axis;
	float here[2], there[2];
	here[axis] = along;
	there[axis] = along;
	here[other] = Nav_Clamp((g_fCornerA[next][other] + g_fCornerB[next][other]) * 0.5, g_fCornerA[area][other], g_fCornerB[area][other]);
	there[other] = Nav_Clamp(here[other], g_fCornerA[next][other], g_fCornerB[next][other]);
	return Nav_Height(next, there[0], there[1]) - Nav_Height(area, here[0], here[1]);
}

void Nav_Center(int area, float center[3])
{
	for (int i = 0; i < 3; i++)
	{
		center[i] = (g_fCornerA[area][i] + g_fCornerB[area][i]) * 0.5;
	}
}

void Nav_Size(int area, float &x, float &y)
{
	x = g_fCornerB[area][0] - g_fCornerA[area][0];
	y = g_fCornerB[area][1] - g_fCornerA[area][1];
}

bool Nav_IsCrouch(int area)
{
	return g_bCrouch[area];
}

void Nav_SetBusy(int area, bool busy)
{
	g_bBusy[area] = busy;
}

bool Nav_IsBusy(int area)
{
	return g_bBusy[area];
}

// A bot did not get from this area into the next: the ways go around it, when there is one. Coming from
// another side it may be fine, so only this link gets longer.
void Nav_Avoid(int area, int next)
{
	for (int link = g_iFirstLink[area]; link < g_iFirstLink[area + 1]; link++)
	{
		if (g_iLinkTo[link] == next && !g_bWall[link])
		{
			g_fAvoid[link] += 1500.0;
			g_fAvoid[link] = g_fAvoid[link] > 4500.0 ? 4500.0 : g_fAvoid[link];
		}
	}
}

void Nav_ForgetAvoided()
{
	for (int link = 0; link < g_iLinks; link++)
	{
		g_fAvoid[link] = g_bWall[link] ? NAV_WALL : 0.0;
	}
}

bool Nav_Contains(int area, const float origin[3])
{
	return origin[0] >= g_fCornerA[area][0] && origin[0] <= g_fCornerB[area][0] && origin[1] >= g_fCornerA[area][1]
		&& origin[1] <= g_fCornerB[area][1] && FloatAbs(origin[2] - Nav_Height(area, origin[0], origin[1])) < 90.0;
}

// How high the ground is, on an area that may be a slope.
float Nav_Height(int area, float x, float y)
{
	float wide, deep;
	Nav_Size(area, wide, deep);
	float u = wide > 0.0 ? Nav_Clamp((x - g_fCornerA[area][0]) / wide, 0.0, 1.0) : 0.0;
	float v = deep > 0.0 ? Nav_Clamp((y - g_fCornerA[area][1]) / deep, 0.0, 1.0) : 0.0;
	float north = g_fCornerA[area][2] + u * (g_fCornerC[area] - g_fCornerA[area][2]);
	float south = g_fCornerD[area] + u * (g_fCornerB[area][2] - g_fCornerD[area]);
	return north + v * (south - north);
}

// The point of an area that is closest to a place, a bit away from the edges.
void Nav_Toward(int area, const float from[3], float point[3])
{
	for (int i = 0; i < 2; i++)
	{
		float margin = (g_fCornerB[area][i] - g_fCornerA[area][i]) * 0.5;
		margin = margin < 20.0 ? margin : 20.0;
		point[i] = Nav_Clamp(from[i], g_fCornerA[area][i] + margin, g_fCornerB[area][i] - margin);
	}
	point[2] = Nav_Height(area, point[0], point[1]);
}

// Where to walk to get from one area into the next: just behind the edge they share.
void Nav_Through(int area, int next, const float from[3], float point[3])
{
	float sharedLow[2], sharedHigh[2];
	Nav_Shared(area, next, sharedLow, sharedHigh);
	for (int i = 0; i < 2; i++)
	{
		float low = g_fCornerA[next][i];
		float high = g_fCornerB[next][i];
		float middle = (g_fCornerA[area][i] + g_fCornerB[area][i]) * 0.5;
		float margin;
		if (sharedHigh[i] - sharedLow[i] > 1.0)
		{
			margin = (sharedHigh[i] - sharedLow[i]) * 0.5;
			margin = margin < 24.0 ? margin : 24.0;
			point[i] = Nav_Clamp(from[i], sharedLow[i] + margin, sharedHigh[i] - margin);
			continue;
		}
		margin = (high - low) * 0.5;
		margin = margin < 24.0 ? margin : 24.0;
		point[i] = Nav_Clamp(middle, low + margin, high - margin);
	}
	point[2] = Nav_Height(next, point[0], point[1]);
}

static float Nav_Clamp(float value, float low, float high)
{
	return value < low ? low : (value > high ? high : value);
}

int Nav_FirstLink(int area)
{
	return g_iFirstLink[area];
}

int Nav_LinkTo(int link)
{
	return g_iLinkTo[link];
}

float Nav_Cost(int field, int area)
{
	return g_fCost[field][area];
}

int Nav_From(int field, int area)
{
	return g_iFrom[field][area];
}

// The area a place is on, or the closest one within the reach. Looking first where the
// player was last time saves most of the work.
int Nav_Nearest(const float origin[3], float reach = 300.0, int last = NAV_NONE)
{
	if (last >= 0 && last < g_iAreas)
	{
		if (Nav_Contains(last, origin))
		{
			return last;
		}
		for (int link = g_iFirstLink[last]; link < g_iFirstLink[last + 1]; link++)
		{
			if (Nav_Contains(g_iLinkTo[link], origin))
			{
				return g_iLinkTo[link];
			}
		}
	}
	int best = NAV_NONE;
	float bestDistance = reach;
	for (int area = 0; area < g_iAreas; area++)
	{
		if (origin[0] < g_fCornerA[area][0] - bestDistance || origin[0] > g_fCornerB[area][0] + bestDistance
			|| origin[1] < g_fCornerA[area][1] - bestDistance || origin[1] > g_fCornerB[area][1] + bestDistance)
		{
			continue;
		}
		float place[3];
		place[0] = Nav_Clamp(origin[0], g_fCornerA[area][0], g_fCornerB[area][0]);
		place[1] = Nav_Clamp(origin[1], g_fCornerA[area][1], g_fCornerB[area][1]);
		place[2] = Nav_Height(area, place[0], place[1]);
		float distance = GetVectorDistance(origin, place);
		if (distance < bestDistance)
		{
			bestDistance = distance;
			best = area;
		}
	}
	return best;
}

// Fills a field: how far every area is to walk from the closest of the starts. With "back"
// it is how far it is to walk TO the starts, and Nav_From is the next area on that way.
void Nav_Flood(int field, const int[] starts, int count, float limit = NAV_FAR, bool back = false)
{
	for (int area = 0; area < g_iAreas; area++)
	{
		g_fCost[field][area] = NAV_FAR;
		g_iFrom[field][area] = NAV_NONE;
	}
	g_iHeap = 0;
	for (int i = 0; i < count; i++)
	{
		g_fCost[field][starts[i]] = 0.0;
		Heap_Push(starts[i], 0.0);
	}
	while (g_iHeap > 0)
	{
		float cost;
		int area = Heap_Pop(cost);
		if (cost > g_fCost[field][area])
		{
			continue;		// A shorter way came up since
		}
		float center[3];
		Nav_Center(area, center);
		int end = back ? g_iFirstBack[area + 1] : g_iFirstLink[area + 1];
		for (int link = back ? g_iFirstBack[area] : g_iFirstLink[area]; link < end; link++)
		{
			int to = back ? g_iBackFrom[link] : g_iLinkTo[link];
			float next[3];
			Nav_Center(to, next);
			float step = GetVectorDistance(center, next);
			if (field == NavField_Aside && g_bBusy[to])
			{
				step *= 4.0;
			}
			float total = cost + step + g_fAvoid[back ? g_iBackLink[link] : link];
			if (total < g_fCost[field][to] && total <= limit && g_iHeap < NAV_MAX_LINKS)
			{
				g_fCost[field][to] = total;
				g_iFrom[field][to] = area;
				Heap_Push(to, total);
			}
		}
	}
}

// A binary heap: the cheapest area is always the first one.
static void Heap_Push(int area, float cost)
{
	int slot = g_iHeap++;
	while (slot > 0)
	{
		int parent = (slot - 1) / 2;
		if (g_fHeapCost[parent] <= cost)
		{
			break;
		}
		g_fHeapCost[slot] = g_fHeapCost[parent];
		g_iHeapArea[slot] = g_iHeapArea[parent];
		slot = parent;
	}
	g_fHeapCost[slot] = cost;
	g_iHeapArea[slot] = area;
}

static int Heap_Pop(float &cost)
{
	int area = g_iHeapArea[0];
	cost = g_fHeapCost[0];
	g_iHeap--;
	int last = g_iHeapArea[g_iHeap];
	float lastCost = g_fHeapCost[g_iHeap];
	int slot;
	while (slot * 2 + 1 < g_iHeap)
	{
		int child = slot * 2 + 1;
		if (child + 1 < g_iHeap && g_fHeapCost[child + 1] < g_fHeapCost[child])
		{
			child++;
		}
		if (g_fHeapCost[child] >= lastCost)
		{
			break;
		}
		g_fHeapCost[slot] = g_fHeapCost[child];
		g_iHeapArea[slot] = g_iHeapArea[child];
		slot = child;
	}
	g_fHeapCost[slot] = lastCost;
	g_iHeapArea[slot] = last;
	return area;
}
