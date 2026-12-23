// How a dead zombie falls apart. Each player's game makes the body and the parts itself from the one tf_ragdoll that
// TF2 has for every dead player, and fades them itself. So this costs the server no entity and no work later on.

#define HITGROUP_HEAD 1

// Called right after the hit that killed, before the body is sent to anyone.
void Death_Body(int client, int damagetype, int damagecustom)
{
	if (Look_Flesh(client) == -1)
	{
		return;		// A human, or a zombie without the look
	}
	int body = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
	if (body <= MaxClients)
	{
		return;
	}
	if (damagetype & DMG_BLAST || GetEntProp(body, Prop_Send, "m_bGib"))
	{
		if (g_cvZombieGibs.BoolValue)
		{
			// TF2 never breaks a player with the zombie skin apart. The next spawn sets the skin again.
			SetEntProp(client, Prop_Send, "m_iPlayerSkinOverride", 0);
			SetEntProp(body, Prop_Send, "m_bGib", 1);
		}
		return;
	}
	if (g_cvZombieHeads.BoolValue && Death_IsHeadshot(client, damagetype, damagecustom))
	{
		SetEntProp(body, Prop_Send, "m_iDamageCustom", TF_CUSTOM_HEADSHOT_DECAPITATION);
	}
}

static bool Death_IsHeadshot(int client, int damagetype, int damagecustom)
{
	if (damagecustom == TF_CUSTOM_HEADSHOT || damagecustom == TF_CUSTOM_PENETRATE_HEADSHOT)
	{
		return true;
	}
	return damagetype & DMG_BULLET && GetEntProp(client, Prop_Data, "m_LastHitGroup") == HITGROUP_HEAD;
}
