// Chat and center texts, in the language of each player.

#define CHAT_TAG "\x01\x07599E4B[Zombie Mod]\x01 "

void Chat(int client, const char[] format, any ...)
{
	if (IsFakeClient(client))
	{
		return;
	}
	char text[254];
	SetGlobalTransTarget(client);
	VFormat(text, sizeof(text), format, 3);
	PrintToChat(client, "%s%s", CHAT_TAG, text);
}

void ChatAll(const char[] format, any ...)
{
	char text[254];
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && !IsFakeClient(client))
		{
			SetGlobalTransTarget(client);
			VFormat(text, sizeof(text), format, 2);
			PrintToChat(client, "%s%s", CHAT_TAG, text);
		}
	}
}

void Center(int client, const char[] format, any ...)
{
	if (IsFakeClient(client))
	{
		return;
	}
	char text[254];
	SetGlobalTransTarget(client);
	VFormat(text, sizeof(text), format, 3);
	PrintCenterText(client, "%s", text);
}

void CenterAll(const char[] format, any ...)
{
	char text[254];
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && !IsFakeClient(client))
		{
			SetGlobalTransTarget(client);
			VFormat(text, sizeof(text), format, 2);
			PrintCenterText(client, "%s", text);
		}
	}
}
