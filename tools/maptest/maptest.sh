#!/bin/bash
# Makes the bot navigation mesh of each map, then plays Zombie Mod on it with bots.
# .github/workflows/maps.yml runs it as root on a throwaway GitHub-hosted runner, never on a live server.
#
#   maptest.sh <out dir> <map>...
#
# MESHES=<dir> has meshes of an earlier run (<map>.nav): those maps are only played.
# A map passes when SourceMod ran Zombie Mod for two whole rounds without an error. The script fails when one does not.
# <out dir>/maps/<map>.nav is the mesh, <out dir>/<map>/ has the logs, <out dir>/results.jsonl one line per map.
# A map that fails does not stop the others. The maps come from titan.tf's FastDL.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && $(id -u) == 0 && ! -e /srv/tf2 ]] || { echo "only as root on a fresh GitHub-hosted runner"; exit 2; }
OUT=$1; shift
HERE=$(cd "$(dirname "$0")" && pwd) ROOT=$(cd "$(dirname "$0")/../.." && pwd)
T=/srv/tf2 SRV=/srv/tf2/server TF=/srv/tf2/server/tf
SM=$TF/addons/sourcemod
FIFO=/run/zm-console LOG=/var/log/srcds.log
MESHES=${MESHES:-} MESH_TIME=480 PLAY_TIME=480
mkdir -p "$OUT/maps"
as_tf2() { runuser -u tf2 -- env HOME=$T "$@"; }
get() { # url sha256 file
	curl -fsSL --retry 3 -o "$3" "$1" && echo "$2  $3" | sha256sum -c --quiet -
}

echo "::group::TF2, SourceMod, TF2Attributes and the plugin"
export DEBIAN_FRONTEND=noninteractive
rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL  # room for the game
dpkg --add-architecture i386
apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=3 update -qq
apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=3 install -y -qq lib32gcc-s1 lib32stdc++6 libcurl4-gnutls-dev:i386 libtinfo5:i386 libncurses5:i386 libsdl2-2.0-0:i386 >/dev/null
useradd -m -d $T -s /bin/bash tf2
as_tf2 mkdir -p $T/steamcmd $T/.steam/sdk32
curl -fsSL --retry 3 https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz | as_tf2 tar -xz -C $T/steamcmd
for _ in 1 2 3; do
	as_tf2 $T/steamcmd/steamcmd.sh +force_install_dir $SRV +login anonymous +app_update 232250 +quit >/tmp/steamcmd.log 2>&1 && [[ -f $TF/steam.inf ]] && break
	sleep 15
done
[[ -f $TF/steam.inf ]] || { tail -n 30 /tmp/steamcmd.log; echo "no TF2"; exit 1; }
as_tf2 ln -sf $T/steamcmd/linux32/steamclient.so $T/.steam/sdk32/steamclient.so
grep PatchVersion $TF/steam.inf
get https://mms.alliedmods.net/mmsdrop/2.0/mmsource-2.0.0-git1286-linux.tar.gz 3813528baf8de57a9ff9417785c788c54ba0d56e10d2a9712a447bee2b53a05a /tmp/mm.tar.gz
get https://sm.alliedmods.net/smdrop/1.12/sourcemod-1.12.0-git7265-linux.tar.gz 10e91e2baf0417eb8ee1d2a378f2fc7e4375741fb823773f89f80ce85b277e49 /tmp/sm.tar.gz
tar -xzf /tmp/mm.tar.gz -C $TF; tar -xzf /tmp/sm.tar.gz -C $TF
A=https://github.com/FlaminSarge/tf2attributes/releases/download/v1.7.5.1
get $A/tf2attributes.smx 4f0ceeaf8318c493a7430c3f8c707f5b98d6dfe931c3734262d1b2ffb88d1b4d $SM/plugins/tf2attributes.smx
# The gamedata in the repository is newer than the release
curl -fsSL --retry 3 -o $SM/gamedata/tf2.attributes.txt https://raw.githubusercontent.com/FlaminSarge/tf2attributes/fc91e05c429de5a743fb2a703cbb6e8921e8b547/gamedata/tf2.attributes.txt
rm -f $SM/plugins/{nextmap,randomcycle,rockthevote,nominations,mapchooser,funvotes,basevotes}.smx
chmod +x $SM/scripting/spcomp64
$SM/scripting/spcomp64 "$ROOT/scripting/zombiemod.sp" -i"$ROOT/scripting/include" -i"$SM/scripting/include" -o"$SM/plugins/zombiemod.smx" -E
cp -r "$ROOT"/{configs,gamedata,translations} $SM/
mkdir -p $TF/cfg/sourcemod $TF/scripts/vscripts
cp "$HERE"/*.nut $TF/scripts/vscripts/
# Short rounds, so two of them fit.
cat >$TF/cfg/sourcemod/zombiemod.cfg <<'END'
zm_setup_time 25
zm_time_base 80
zm_time_per_human 0
zm_time_per_win 0
zm_tips 0
END
mv $TF/addons/metamod.vdf /tmp/; mv $TF/addons/metamod_x64.vdf /tmp/ 2>/dev/null || true
chown -R tf2:tf2 $TF/addons $TF/cfg $TF/scripts
mkfifo $FIFO; exec 9<>$FIFO
echo "::endgroup::"

send() { echo "$1" >&9; }
smlog() { cat $SM/logs/L*.log 2>/dev/null | tr -d '\r' || true; }
alive() { pgrep -x srcds_linux >/dev/null; }
until_log() { # seconds, regex
	local end=$((SECONDS + $1))
	while ((SECONDS < end)); do grep -aiqE "$2" $LOG && return 0; alive || ((SECONDS + $1 - end < 10)) || return 1; sleep 2; done
	return 1
}
start() { # map; server.cfg lines on stdin
	{ printf 'hostname "map test"\nsv_lan 1\nmp_timelimit 0\nsv_hibernate_when_empty 0\ntf_allow_server_hibernation 0\nlog on\nsv_logecho 1\nsv_logfile 0\n'; cat; } >$TF/cfg/server.cfg
	chown tf2:tf2 $TF/cfg/server.cfg
	: >$LOG
	cd $SRV
	# script gives the server a terminal, so its output reaches the log at once
	setsid script -qfc "setpriv --reuid=tf2 --regid=tf2 --init-groups env HOME=$T LD_LIBRARY_PATH=.:bin ./srcds_linux -game tf -console -norestart -insecure -nohltv -port 27015 +ip 0.0.0.0 +sv_lan 1 +maxplayers 32 +map $1" /dev/null <$FIFO >>$LOG 2>&1 &
	until_log 180 "started map \"$1\"|Log file started" || return 1
	sleep 8
	alive
}
stop() {
	send quit
	for _ in $(seq 20); do alive || break; sleep 1; done
	pkill -KILL -x srcds_linux || true
	sleep 1
	while read -r -t 0.1 -u 9 _; do :; done  # commands nobody read
}

mesh() { # map, 1 to skip the sight lines: hours of work on a big map, and only snipers and sentries use them
	local end
	echo 'tf_bot_quota 0' | start "$1" || return 1
	send "sv_cheats 1"; send "script_execute navstart"; sleep 2; send "nav_quicksave $2"; send "nav_generate"
	end=$((SECONDS + MESH_TIME))
	while [[ ! -s $TF/maps/$1.nav ]] && ((SECONDS < end)); do alive || return 1; sleep 3; done
	sleep 5
	[[ -s $TF/maps/$1.nav ]]
}

play() { # map
	local end LOOKED=0
	printf 'tf_bot_quota 16\ntf_bot_quota_mode normal\ntf_bot_join_after_player 0\ntf_bot_difficulty 1\nmp_waitingforplayers_time 5\nmp_autoteambalance 0\nmp_teams_unbalance_limit 0\n' | start "$1" || return 1
	end=$((SECONDS + 60))
	until smlog | grep -q 'Zombie Mod .* is on'; do
		((SECONDS < end)) && alive || { send "meta list"; send "sm plugins list"; sleep 3; WHY="Zombie Mod did not start"; return 1; }
		sleep 2
	done
	send "sv_cheats 1"
	# The game adds no bots while nobody at all is on, so the first one goes in by hand.
	send 'tf_bot_add 1 heavyweapons blue noquota "Stand-in"'
	end=$((SECONDS + PLAY_TIME))
	while ((SECONDS < end)); do
		alive || return 1
		(($(smlog | grep -c 'Round over: .* won' || true) >= 2)) && break
		# Once the gates are open: is there a way between the spawns?
		((LOOKED)) || ! smlog | grep -q 'Infected:' || { send "script_execute spawns"; LOOKED=1; }
		send "script_execute players"
		sleep 10
	done
	sleep 3; send "sm plugins info zombiemod"; send status; sleep 2
	alive
}

for MAP in "$@"; do
	[[ $MAP =~ ^[A-Za-z0-9_-]+$ ]] || { echo "bad map name"; exit 2; }
	echo "::group::$MAP"
	D=$OUT/$MAP; mkdir -p "$D"; WHY=ok BEGAN=$SECONDS
	if [[ ! -f $TF/maps/$MAP.bsp ]]; then
		# FastDL serves game clients only, so with the game's own client name
		curl -fsSL --retry 3 -A "Half-Life 2" "https://zeus.titan.tf/tf/maps/$MAP.bsp.bz2" | bunzip2 >"$TF/maps/$MAP.bsp" || WHY="not on FastDL"
		chown tf2:tf2 "$TF/maps/$MAP.bsp"
	fi
	python3 "$HERE/mapinfo.py" "$TF/maps/$MAP.bsp" "$D/entities.txt" >"$D/info.json" || WHY="unreadable map"
	if [[ $WHY == ok ]]; then
		rm -f "$TF/maps/$MAP.nav"
		if [[ -n $MESHES && -s $MESHES/$MAP.nav ]]; then
			install -o tf2 -g tf2 -m 644 "$MESHES/$MAP.nav" "$TF/maps/"
		else
			mesh "$MAP" 0 || { stop; rm -f "$TF/maps/$MAP.nav"; mesh "$MAP" 1; } || WHY="no mesh"
			stop; cp $LOG "$D/mesh.log"
		fi
	fi
	MESH_TOOK=$((SECONDS - BEGAN))
	if [[ $WHY == ok ]]; then
		cp "$TF/maps/$MAP.nav" "$OUT/maps/"
		# The archive has them for root only, and the server is not root
		install -o tf2 -g tf2 -m 644 /tmp/metamod*.vdf $TF/addons/
		rm -f $SM/logs/*.log
		play "$MAP" || { [[ $WHY != ok ]] || WHY="stopped while playing"; }
		stop; cp $LOG "$D/play.log"; smlog >"$D/sourcemod.log"
		cat $SM/logs/errors_*.log >"$D/errors.log" 2>/dev/null || true
		rm -f $TF/addons/metamod*.vdf
	fi
	python3 "$HERE/result.py" "$MAP" "$WHY" "$MESH_TOOK" "$D" "$OUT/maps/$MAP.nav" | tee -a "$OUT/results.jsonl"
	rm -f "$TF/maps/$MAP.bsp" "$TF/maps/$MAP.nav"
	echo "::endgroup::"
done
chmod -R a+rX "$OUT"
python3 "$HERE/result.py" --table "$OUT/results.jsonl" | tee -a "$GITHUB_STEP_SUMMARY"
