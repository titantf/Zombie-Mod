// Who is alive on each side, and who has moved since the last look.
if (!("zmtLast" in getroottable())) ::zmtLast <- {}
local alive = [0, 0, 0, 0], all = [0, 0, 0, 0], moved = [0, 0, 0, 0], off = 0
for (local i = 1; i <= MaxClients().tointeger(); i++)
{
	local player = PlayerInstanceFromIndex(i)
	if (!player) continue
	local team = player.GetTeam()
	if (team < 2 || team > 3) continue
	all[team]++
	if (!player.IsAlive()) continue
	alive[team]++
	local at = player.GetOrigin()
	if (i in zmtLast && (zmtLast[i] - at).Length() > 100.0) moved[team]++
	zmtLast[i] <- at
	if (!NavMesh.GetNearestNavArea(at, 200.0, false, true)) off++
}
printl("ZMT players red=" + alive[2] + "/" + all[2] + " blue=" + alive[3] + "/" + all[3] + " moved=" + (moved[2] + moved[3]) + " off_mesh=" + off)
