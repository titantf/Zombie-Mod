// The game starts a mesh at the first spawn point. When the way out of that spawn room is a
// teleport, start at the other end of it instead: a mesh of the spawn room alone is no use.
local spawn = Entities.FindByClassname(null, "info_player_teamspawn")
local best = 128.0, dest = null, door = null
while (spawn && (door = Entities.FindByClassname(door, "trigger_teleport")))
{
	local far = (door.GetOrigin() - spawn.GetOrigin()).Length()
	local to = Entities.FindByName(null, NetProps.GetPropString(door, "m_target"))
	if (far < best && to) { best = far; dest = to.GetOrigin() }
}
if (dest) spawn.SetAbsOrigin(dest)
if (spawn) printl("ZMT start " + spawn.GetOrigin())
