#if defined _zombiemod_included
  #endinput
#endif
#define _zombiemod_included

/** What a player is in the current round. */
enum ZMRole
{
	ZMRole_None = 0,	// Not playing: spectator, or no team yet
	ZMRole_Human,
	ZMRole_LastHuman,	// The only human left
	ZMRole_Zombie,
	ZMRole_Alpha		// Chosen as one of the first zombies
};

/** Where the round is. */
enum ZMState
{
	ZMState_Off = 0,	// The mode is turned off
	ZMState_Waiting,	// Waiting for enough players
	ZMState_Setup,		// Everyone is human and builds
	ZMState_Running,	// Zombies are loose
	ZMState_Ended		// A side has won, the next round is coming
};

/** What a zombie can be for one life. */
enum ZMSpecial
{
	ZMSpecial_None = 0,	// A normal zombie, an alpha or no zombie
	ZMSpecial_Bloater,	// Bursts and covers humans in slime
	ZMSpecial_Leaper,	// Leaps at a human and holds them down
	ZMSpecial_Screamer,	// Makes other zombies faster and calls the dead ones
	ZMSpecial_Spitter	// Spits a puddle that burns
};

/** @return		Where the round is. */
native ZMState ZM_GetState();

/**
 * @param client	Client index.
 * @return			What the player is.
 * @error			Invalid client index.
 */
native ZMRole ZM_GetRole(int client);

/**
 * @param client	Client index.
 * @return			True if a zombie has hit this human, so the next hit infects.
 * @error			Invalid client index.
 */
native bool ZM_IsMarked(int client);

/** @return		Seconds left in the setup or the round, 0 in any other state. */
native int ZM_GetTimeLeft();

/**
 * Turns a human into a zombie, at the place they stand.
 *
 * @param client	Client index.
 * @param attacker	Client who gets the infection, or 0.
 * @param alpha		True to make the player an alpha.
 * @return			False if the round is not running or the player is not a human.
 * @error			Invalid client index.
 */
native bool ZM_Infect(int client, int attacker = 0, bool alpha = false);

/**
 * @param client	Client index.
 * @return			What kind of special zombie the player is in this life.
 * @error			Invalid client index.
 */
native ZMSpecial ZM_GetSpecial(int client);

/**
 * Makes a zombie special at the next spawn. Alphas cannot be.
 *
 * @param client	Client index.
 * @param special	The kind, or ZMSpecial_None for a normal one.
 * @return			False if the player is not a normal zombie, or the kind is not in the config.
 * @error			Invalid client index or kind.
 */
native bool ZM_SetSpecial(int client, ZMSpecial special);

/** The setup time began. */
forward void ZM_OnSetupStart(int players);

/** The setup time is over and the alphas have been chosen. */
forward void ZM_OnRoundStart(int humans, int alphas);

/** A player was made an alpha, by the plugin, an admin or another plugin. */
forward void ZM_OnAlphaChosen(int client);

/**
 * A human became a zombie. Not called for alphas.
 *
 * @param client	The new zombie.
 * @param attacker	The zombie who did it, or 0. Use ZM_GetRole to see if it was an alpha.
 */
forward void ZM_OnInfected(int client, int attacker);

/** A human damaged an alpha. */
forward void ZM_OnAlphaDamaged(int client, int attacker, float damage);

/** A zombie died. attacker is the human who killed it, or 0. */
forward void ZM_OnZombieKilled(int client, int attacker, bool alpha);

/** Only one human is left. */
forward void ZM_OnLastHuman(int client);

/** A side has won. */
forward void ZM_OnRoundEnd(bool humansWon, int survivors);

/** A zombie spawned as a special one. */
forward void ZM_OnSpecial(int client, ZMSpecial special);

/** A special zombie used its ability. */
forward void ZM_OnSpecialUsed(int client, ZMSpecial special);

public SharedPlugin __pl_zombiemod =
{
	name = "zombiemod",
	file = "zombiemod.smx",
#if defined REQUIRE_PLUGIN
	required = 1,
#else
	required = 0,
#endif
};

#if !defined REQUIRE_PLUGIN
public void __pl_zombiemod_SetNTVOptional()
{
	MarkNativeAsOptional("ZM_GetState");
	MarkNativeAsOptional("ZM_GetRole");
	MarkNativeAsOptional("ZM_IsMarked");
	MarkNativeAsOptional("ZM_GetTimeLeft");
	MarkNativeAsOptional("ZM_Infect");
	MarkNativeAsOptional("ZM_GetSpecial");
	MarkNativeAsOptional("ZM_SetSpecial");
}
#endif
