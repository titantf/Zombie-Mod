// The line at the top of the screen, and the tips in the chat.

#define TIP_COUNT 14

static Handle g_hHud;
static int g_iNextTip;
static int g_iTipWait;

void Hud_Init()
{
	g_hHud = CreateHudSynchronizer();
}

// Once a second.
void Hud_Show()
{
	int humans = CountLivingHumans();
	int zombies = CountZombies();
	for (int client = 1; client <= MaxClients; client++)
	{
		if (!IsClientInGame(client) || IsFakeClient(client))
		{
			continue;
		}
		if (IsZombie(client))
		{
			SetHudTextParams(-1.0, 0.08, 1.2, 130, 220, 110, 255, 0, 0.0, 0.0, 0.0);
		}
		else if (g_Player[client].marked)
		{
			SetHudTextParams(-1.0, 0.08, 1.2, 255, 90, 70, 255, 0, 0.0, 0.0, 0.0);
		}
		else
		{
			SetHudTextParams(-1.0, 0.08, 1.2, 150, 200, 255, 255, 0, 0.0, 0.0, 0.0);
		}
		SetGlobalTransTarget(client);
		switch (g_State)
		{
			case ZMState_Waiting:
			{
				ShowSyncHudText(client, g_hHud, "%t", "Hud Waiting", g_cvMinPlayers.IntValue);
			}
			case ZMState_Setup:
			{
				ShowSyncHudText(client, g_hHud, "%t", "Hud Setup", g_iTimeLeft / 60, g_iTimeLeft % 60);
			}
			case ZMState_Running:
			{
				ShowSyncHudText(client, g_hHud, "%t\n%t", "Hud Round", g_iTimeLeft / 60, g_iTimeLeft % 60, humans, zombies,
					Hud_Role(client));
			}
		}
	}
}

static char[] Hud_Role(int client)
{
	char phrase[24] = "Hud Watching";
	switch (g_Player[client].role)
	{
		case ZMRole_Human:
		{
			phrase = "Hud Human";
			if (g_Player[client].marked)
			{
				phrase = "Hud Marked";
			}
		}
		case ZMRole_LastHuman:
		{
			phrase = "Hud Last Human";
		}
		case ZMRole_Zombie:
		{
			phrase = "Hud Zombie";
		}
		case ZMRole_Alpha:
		{
			phrase = "Hud Alpha";
		}
	}
	return phrase;
}

// Once a second.
void Hud_Tips()
{
	if (g_cvTips.IntValue <= 0 || ++g_iTipWait < g_cvTips.IntValue)
	{
		return;
	}
	g_iTipWait = 0;
	char phrase[16];
	FormatEx(phrase, sizeof(phrase), "Tip %d", g_iNextTip + 1);
	ChatAll("%t", phrase);
	g_iNextTip = (g_iNextTip + 1) % TIP_COUNT;
}
