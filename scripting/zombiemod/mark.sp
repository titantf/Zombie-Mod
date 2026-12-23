// The mark: a human hit by a zombie bleeds and takes more damage, and the next hit
// infects. Healing takes the mark off.

void Mark_Set(int client, int attacker)
{
	g_Player[client].marked = true;
	g_Player[client].markedLowest = GetClientHealth(client);
	TF2_MakeBleed(client, attacker, 9999.0);
	TF2_AddCondition(client, TFCond_Jarated, TFCondDuration_Infinite, attacker);
	TF2_AddCondition(client, TFCond_MarkedForDeath, TFCondDuration_Infinite, attacker);
	Sound_One(client, "marked");
	Center(client, "%t", "Marked");
	Chat(client, "%t", "Marked Help");
}

void Mark_Clear(int client)
{
	if (!g_Player[client].marked)
	{
		return;
	}
	g_Player[client].marked = false;
	TF2_RemoveCondition(client, TFCond_Bleeding);
	TF2_RemoveCondition(client, TFCond_Jarated);
	TF2_RemoveCondition(client, TFCond_MarkedForDeath);
}

// Once a second. A big class can be above the limit right after the hit, so the human
// must also have been healed since then.
void Mark_Check()
{
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!g_Player[client].marked || !IsLivingHuman(client))
		{
			continue;
		}
		int health = GetClientHealth(client);
		if (health < g_Player[client].markedLowest)
		{
			g_Player[client].markedLowest = health;
		}
		if (health >= RoundToCeil(MaxHealth(client) * g_cvMarkHeal.FloatValue) && health >= g_Player[client].markedLowest + 10)
		{
			Mark_Clear(client);
			Center(client, "%t", "Mark Healed");
			LogMessage("A marked human was healed in time.");
		}
	}
}
