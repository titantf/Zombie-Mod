// Buildings: the sentry limit, and what happens to them when an Engineer turns.

static const char g_sBuildings[][] = { "obj_sentrygun", "obj_dispenser", "obj_teleporter" };

static int Buildings_Owner(int building)
{
	return GetEntPropEnt(building, Prop_Send, "m_hBuilder");
}

bool Buildings_HasSentry(int client)
{
	int sentry = -1;
	while ((sentry = FindEntityByClassname(sentry, "obj_sentrygun")) != -1)
	{
		if (Buildings_Owner(sentry) == client)
		{
			return true;
		}
	}
	return false;
}

void Buildings_Remove(int client)
{
	for (int i = 0; i < sizeof(g_sBuildings); i++)
	{
		int building = -1;
		while ((building = FindEntityByClassname(building, g_sBuildings[i])) != -1)
		{
			if (Buildings_Owner(building) == client)
			{
				SetVariantInt(99999);
				AcceptEntityInput(building, "RemoveHealth");
			}
		}
	}
}

// player_builtobject: a sentry above the limit goes away again.
void Buildings_OnBuilt(int client, int building)
{
	int limit = g_cvMaxSentries.IntValue;
	if (limit <= 0 || !IsPlaying(client) || !IsValidEntity(building))
	{
		return;
	}
	char class[32];
	GetEntityClassname(building, class, sizeof(class));
	if (!StrEqual(class, "obj_sentrygun"))
	{
		return;
	}
	int count, sentry = -1;
	while ((sentry = FindEntityByClassname(sentry, "obj_sentrygun")) != -1)
	{
		count++;
	}
	if (count > limit)
	{
		RequestFrame(Frame_RemoveSentry, EntIndexToEntRef(building));
		Chat(client, "%t", "Sentry Limit", limit);
	}
}

public void Frame_RemoveSentry(any reference)
{
	int sentry = EntRefToEntIndex(reference);
	if (sentry > MaxClients)
	{
		SetVariantInt(99999);
		AcceptEntityInput(sentry, "RemoveHealth");
	}
}
