// Short particle effects at a place. TF2 has all of them, and each player's own game draws them: the server sends one
// message and has no entity for it.

enum
{
	Effect_Burst,
	Effect_Splash,
	Effect_Fire,
	Effect_Scream,
	Effect_Leap,
	Effect_Count
}

static const char g_sEffects[Effect_Count][] =
{
	"asplode_hoodoo_green", "breadjar_impact", "heavy_ring_of_fire", "hammer_bell_ring_shockwave", "rocketjump_smoke"
};

static int g_iEffects[Effect_Count];

void Effects_Prepare()
{
	int table = FindStringTable("ParticleEffectNames");
	int ready;
	for (int i = 0; i < Effect_Count; i++)
	{
		g_iEffects[i] = table == INVALID_STRING_TABLE ? INVALID_STRING_INDEX : FindStringIndex(table, g_sEffects[i]);
		if (g_iEffects[i] == INVALID_STRING_INDEX)
		{
			LogMessage("The effect \"%s\" is not in this version of TF2, so it is left out.", g_sEffects[i]);
			continue;
		}
		ready++;
	}
	LogMessage("Effects: %d of %d ready.", ready, Effect_Count);
}

void Effect_At(int effect, const float origin[3], float height = 0.0)
{
	if (g_iEffects[effect] == INVALID_STRING_INDEX)
	{
		return;
	}
	TE_Start("TFParticleEffect");
	TE_WriteFloat("m_vecOrigin[0]", origin[0]);
	TE_WriteFloat("m_vecOrigin[1]", origin[1]);
	TE_WriteFloat("m_vecOrigin[2]", origin[2] + height);
	TE_WriteNum("m_iParticleSystemIndex", g_iEffects[effect]);
	TE_SendToAll();
}
