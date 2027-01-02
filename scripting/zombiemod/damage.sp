// What a hit does: marks, infections, shields, and a few hits that do nothing.

public Action Damage_OnTake(int victim, int &attacker, int &inflictor, float &damage, int &damagetype, int &weapon,
	float damageForce[3], float damagePosition[3], int damagecustom)
{
	if (g_State == ZMState_Off || g_State == ZMState_Ended)
	{
		return Plugin_Continue;
	}
	if (!g_cvTauntKills.BoolValue && Damage_IsTaunt(damagecustom))
	{
		return Plugin_Handled;
	}
	if (attacker == victim)
	{
		if (!g_cvSelfDamage.BoolValue && damagetype & DMG_BLAST)
		{
			damage = 0.0;	// The push stays, so rocket and sticky jumps still work
			return Plugin_Changed;
		}
		return Plugin_Continue;
	}
	if (g_State != ZMState_Running)
	{
		return Plugin_Continue;
	}
	if (IsPlaying(attacker) && IsZombie(attacker) && IsHuman(victim))
	{
		return Damage_ZombieHit(victim, attacker, weapon, damagecustom);
	}
	if (!IsZombie(victim))
	{
		return Plugin_Continue;
	}
	Action result = Plugin_Continue;
	if (IsFakeClient(victim) && IsPlaying(attacker) && IsFakeClient(attacker) && IsHuman(attacker) && BotMove_Takes() < 1.0)
	{
		damage *= BotMove_Takes();
		result = Plugin_Changed;
	}
	if (Damage_IsSentry(inflictor) && !(damagetype & DMG_PREVENT_PHYSICS_FORCE))
	{
		damagetype |= DMG_PREVENT_PHYSICS_FORCE;	// Sentries do not push zombies away
		result = Plugin_Changed;
	}
	return result;
}

static Action Damage_ZombieHit(int victim, int attacker, int weapon, int damagecustom)
{
	if (g_Player[victim].infecting)
	{
		return Plugin_Handled;
	}
	// Bleeding, jars and other things that are not a swing only hurt.
	if (weapon <= MaxClients || GetPlayerWeaponSlot(attacker, SLOT_MELEE) != weapon || damagecustom == TF_CUSTOM_BLEEDING
		|| Damage_IsProtected(victim))
	{
		return Plugin_Continue;
	}
	if (Damage_BreakShield(victim))
	{
		Sound_At(victim, "shield");
		Center(victim, "%t", "Shield Broken");
		return Plugin_Handled;
	}
	if (damagecustom == TF_CUSTOM_BACKSTAB || g_Player[victim].marked || !g_cvMark.BoolValue)
	{
		Infect_NextFrame(victim, attacker);
		return Plugin_Handled;
	}
	RequestFrame(Frame_Mark, Damage_Pack(victim, attacker));
	return Plugin_Continue;
}

static DataPack Damage_Pack(int victim, int attacker)
{
	DataPack pack = new DataPack();
	pack.WriteCell(GetClientUserId(victim));
	pack.WriteCell(GetClientUserId(attacker));
	return pack;
}

// After the hit, so the mark does not make its own hit stronger.
public void Frame_Mark(any data)
{
	DataPack pack = view_as<DataPack>(data);
	pack.Reset();
	int victim = GetClientOfUserId(pack.ReadCell());
	int attacker = GetClientOfUserId(pack.ReadCell());
	delete pack;
	if (g_State == ZMState_Running && victim > 0 && IsLivingHuman(victim) && !g_Player[victim].marked && IsPlaying(attacker))
	{
		Mark_Set(victim, attacker);
	}
}

static bool Damage_IsProtected(int client)
{
	return TF2_IsPlayerInCondition(client, TFCond_Ubercharged) || TF2_IsPlayerInCondition(client, TFCond_UberchargedHidden)
		|| TF2_IsPlayerInCondition(client, TFCond_UberchargedCanteen) || TF2_IsPlayerInCondition(client, TFCond_Bonked);
}

// A Demoman's shield takes one hit for him and is gone.
static bool Damage_BreakShield(int client)
{
	int shield = -1;
	while ((shield = FindEntityByClassname(shield, "tf_wearable_demoshield")) != -1)
	{
		if (GetEntPropEnt(shield, Prop_Send, "m_hOwnerEntity") == client)
		{
			TF2_RemoveWearable(client, shield);
			return true;
		}
	}
	return false;
}

static bool Damage_IsSentry(int inflictor)
{
	if (inflictor <= MaxClients || !IsValidEntity(inflictor))
	{
		return false;
	}
	char class[32];
	GetEntityClassname(inflictor, class, sizeof(class));
	return StrEqual(class, "obj_sentrygun") || StrEqual(class, "tf_projectile_sentryrocket");
}

static bool Damage_IsTaunt(int damagecustom)
{
	switch (damagecustom)
	{
		case TF_CUSTOM_TAUNT_HADOUKEN, TF_CUSTOM_TAUNT_HIGH_NOON, TF_CUSTOM_TAUNT_GRAND_SLAM, TF_CUSTOM_TAUNT_FENCING,
			TF_CUSTOM_TAUNT_ARROW_STAB, TF_CUSTOM_TAUNT_GRENADE, TF_CUSTOM_TAUNT_BARBARIAN_SWING, TF_CUSTOM_TAUNT_UBERSLICE,
			TF_CUSTOM_TAUNT_ENGINEER_SMASH, TF_CUSTOM_TAUNT_ENGINEER_ARM, TF_CUSTOM_TAUNT_ARMAGEDDON:
		{
			return true;
		}
	}
	return false;
}

public void Damage_OnTakePost(int victim, int attacker, int inflictor, float damage, int damagetype, int weapon,
	const float damageForce[3], const float damagePosition[3], int damagecustom)
{
	if (g_State != ZMState_Off && !IsPlayerAlive(victim))
	{
		Death_Body(victim, damagetype, damagecustom);
	}
	if (g_State == ZMState_Running && damage > 0.0 && g_Player[victim].role == ZMRole_Alpha && IsPlaying(attacker) && IsHuman(attacker))
	{
		Api_Call(g_hOnAlphaDamaged, victim, attacker, damage, 3);
	}
}
