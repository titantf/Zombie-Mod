// Sounds by moment ("setup", "infected", ...), chosen in the config. The default ones
// all come with TF2, so players download nothing.

void Sound_Prepare()
{
	int ready, missing;
	StringMapSnapshot moments = g_hSounds.Snapshot();
	for (int i = 0; i < moments.Length; i++)
	{
		char moment[64];
		moments.GetKey(i, moment, sizeof(moment));
		ArrayList list;
		g_hSounds.GetValue(moment, list);
		for (int j = list.Length - 1; j >= 0; j--)
		{
			char path[PLATFORM_MAX_PATH], file[PLATFORM_MAX_PATH];
			list.GetString(j, path, sizeof(path));
			FormatEx(file, sizeof(file), "sound/%s", path);
			if (path[0] == '\0' || !FileExists(file, true))
			{
				LogMessage("Sound \"%s\" for \"%s\" is not on this server, so it is left out.", path, moment);
				list.Erase(j);
				missing++;
				continue;
			}
			PrecacheSound(path, true);
			if (FileExists(file, false))
			{
				AddFileToDownloadsTable(file);	// The server's own file, not one of the game's
			}
			ready++;
		}
	}
	delete moments;
	LogMessage("Sounds: %d ready, %d missing.", ready, missing);
}

static bool Sound_Pick(const char[] moment, char[] path, int length)
{
	ArrayList list;
	if (g_hSounds == null || !g_hSounds.GetValue(moment, list) || list.Length == 0)
	{
		return false;
	}
	list.GetString(GetRandomInt(0, list.Length - 1), path, length);
	return true;
}

void Sound_All(const char[] moment)
{
	char path[PLATFORM_MAX_PATH];
	if (Sound_Pick(moment, path, sizeof(path)))
	{
		EmitSoundToAll(path);
	}
}

void Sound_One(int client, const char[] moment)
{
	char path[PLATFORM_MAX_PATH];
	if (!IsFakeClient(client) && Sound_Pick(moment, path, sizeof(path)))
	{
		EmitSoundToClient(client, path);
	}
}

void Sound_Place(const char[] moment, const float origin[3])
{
	char path[PLATFORM_MAX_PATH];
	if (Sound_Pick(moment, path, sizeof(path)))
	{
		EmitAmbientSound(path, origin);
	}
}

void Sound_At(int client, const char[] moment)
{
	char path[PLATFORM_MAX_PATH];
	if (Sound_Pick(moment, path, sizeof(path)))
	{
		EmitSoundToAll(path, client, SNDCHAN_STATIC);
	}
}
