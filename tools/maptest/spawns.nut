// Does the mesh reach the spawn points of both teams, and is there a way from one to the other?
local areas = {}
NavMesh.GetAllAreas(areas)
local all = [0, 0, 0, 0], on = [0, 0, 0, 0], first = [null, null, null, null]
local spawn = null
while (spawn = Entities.FindByClassname(spawn, "info_player_teamspawn"))
{
	local team = spawn.GetTeam()
	if (team < 0 || team > 3) team = 0
	all[team]++
	local area = NavMesh.GetNearestNavArea(spawn.GetOrigin(), 256.0, false, true)
	if (!area) continue
	on[team]++
	if (!first[team]) first[team] = area
}
local way = "none"
if (first[2] && first[3])
{
	local there = NavMesh.NavAreaBuildPath(first[2], first[3], first[3].GetCenter(), 0.0, 2, true)
	local back = NavMesh.NavAreaBuildPath(first[3], first[2], first[2].GetCenter(), 0.0, 3, true)
	way = there && back ? "both" : there || back ? "one" : "none"
}
printl("ZMT mesh areas=" + areas.len() + " red=" + on[2] + "/" + all[2] + " blue=" + on[3] + "/" + all[3] + " way=" + way)
