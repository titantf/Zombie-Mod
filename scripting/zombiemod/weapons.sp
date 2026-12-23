// Which weapons each side may use. The config lists the swaps and what zombies keep.

void Weapons_Apply(int client)
{
	bool zombie = IsZombie(client);
	bool lastSpy = g_Player[client].role == ZMRole_LastHuman && TF2_GetPlayerClass(client) == TFClass_Spy;
	for (int slot = 0; slot < SLOT_COUNT; slot++)
	{
		int weapon = GetPlayerWeaponSlot(client, slot);
		if (weapon == -1)
		{
			continue;
		}
		if ((zombie && slot != SLOT_MELEE && !Weapons_ZombieKeeps(weapon)) || (lastSpy && (slot == 3 || slot == 4)))
		{
			TF2_RemoveWeaponSlot(client, slot);
			continue;
		}
		char key[32], item[64];
		FormatEx(key, sizeof(key), "%s %d", zombie ? "zombie" : "human", GetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex"));
		if (g_hWeapons.GetString(key, item, sizeof(item)))
		{
			TF2_RemoveWeaponSlot(client, slot);
			Weapons_GiveStock(client, item);
		}
	}
	if (zombie)
	{
		Weapons_UseMelee(client);
	}
	else if (GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") == -1)
	{
		Weapons_UseMelee(client);
	}
}

static bool Weapons_ZombieKeeps(int weapon)
{
	char class[64];
	bool keeps;
	GetEntityClassname(weapon, class, sizeof(class));
	return g_hZombieKeeps.GetValue(class, keeps);
}

// item: "class name" and "item index", as in "tf_weapon_bat 0". An empty one only takes away.
static void Weapons_GiveStock(int client, const char[] item)
{
	char parts[2][64];
	if (ExplodeString(item, " ", parts, sizeof(parts), sizeof(parts[])) != 2)
	{
		return;
	}
	int weapon = CreateEntityByName(parts[0]);
	if (weapon == -1)
	{
		LogError("\"%s\" in configs/zombiemod.cfg is not a weapon.", item);
		return;
	}
	SetEntProp(weapon, Prop_Send, "m_iItemDefinitionIndex", StringToInt(parts[1]));
	SetEntProp(weapon, Prop_Send, "m_bInitialized", 1);
	SetEntProp(weapon, Prop_Send, "m_iEntityQuality", 0);
	SetEntProp(weapon, Prop_Send, "m_iEntityLevel", 1);
	DispatchSpawn(weapon);
	SetEntProp(weapon, Prop_Send, "m_bValidatedAttachedEntity", 1);
	EquipPlayerWeapon(client, weapon);
	int ammo = GetEntProp(weapon, Prop_Send, "m_iPrimaryAmmoType");
	if (ammo > 0)
	{
		GivePlayerAmmo(client, 200, ammo, true);
	}
}

static void Weapons_UseMelee(int client)
{
	int melee = GetPlayerWeaponSlot(client, SLOT_MELEE);
	if (melee != -1 && GetEntPropEnt(client, Prop_Send, "m_hActiveWeapon") != melee)
	{
		char class[64];
		GetEntityClassname(melee, class, sizeof(class));
		FakeClientCommand(client, "use %s", class);
	}
}

// Another plugin or a map can hand a zombie a gun: it cannot draw it, and it goes away.
static bool Weapons_Forbidden(int client, int weapon)
{
	return g_State == ZMState_Running && IsZombie(client) && weapon > MaxClients && IsValidEntity(weapon)
		&& GetPlayerWeaponSlot(client, SLOT_MELEE) != weapon && !Weapons_ZombieKeeps(weapon);
}

public Action Weapons_CanSwitchTo(int client, int weapon)
{
	return Weapons_Forbidden(client, weapon) ? Plugin_Handled : Plugin_Continue;
}

public void Weapons_OnEquip(int client, int weapon)
{
	if (!g_Player[client].applying && Weapons_Forbidden(client, weapon))
	{
		RequestFrame(Frame_Weapons, GetClientUserId(client));
	}
}

public void Frame_Weapons(any userid)
{
	int client = GetClientOfUserId(userid);
	if (client > 0 && IsPlaying(client) && IsPlayerAlive(client) && IsZombie(client))
	{
		Weapons_Apply(client);
	}
}
