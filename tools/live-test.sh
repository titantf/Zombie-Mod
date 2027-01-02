#!/bin/bash
# Plays Zombie Mod with bots on a real, empty TF2 server and keeps the log.
# .github/workflows/live-test.yml runs it as root on a throwaway GitHub-hosted runner.
#
#   live-test.sh <map> <bots> <rounds> <zm_bots> <out dir> [times faster than real time]
#
# It passes when the rounds were played, the server is still there and SourceMod logged no error. With zm_bots 1 on a
# map with a navigation mesh, sentries must stand at the end of every setup too, and from three rounds on every kind of
# special zombie must have come and used its ability.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && $(id -u) == 0 && ! -e /srv/tf2 ]] || { echo "only as root on a fresh GitHub-hosted runner"; exit 2; }
MAP=$1 BOTS=$2 ROUNDS=$3 SMART=$4 OUT=$5 SPEED=${6:-1}
[[ $MAP =~ ^[A-Za-z0-9_-]+$ && $BOTS$ROUNDS$SMART =~ ^[0-9]+$ && $SPEED =~ ^[1-4]$ ]] || { echo "bad input"; exit 2; }
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# live-test.yml reads these two as well
SM_URL=https://sm.alliedmods.net/smdrop/1.12/sourcemod-1.12.0-git7265-linux.tar.gz
SM_SHA=10e91e2baf0417eb8ee1d2a378f2fc7e4375741fb823773f89f80ce85b277e49
T=/srv/tf2 SRV=/srv/tf2/server TF=/srv/tf2/server/tf
SM=$TF/addons/sourcemod
FIFO=/run/zm-console LOG=/var/log/srcds.log
say() { echo; echo "=== $*"; }
smlog() { cat $SM/logs/L*.log 2>/dev/null | tr -d '\r' || true; }
errors() { cat $SM/logs/errors_*.log 2>/dev/null | tr -d '\r' || true; }
keep() { mkdir -p "$OUT"; cp $LOG "$OUT/console.log" 2>/dev/null || true; smlog >"$OUT/sourcemod.log"; errors >"$OUT/errors.log"; chmod -R a+rX "$OUT"; }
die() { echo "FAILED: $*"; smlog | tail -n 40; errors | tail -n 20; tail -n 40 $LOG 2>/dev/null || true; keep; exit 1; }
as_tf2() { runuser -u tf2 -- env HOME=$T "$@"; }
get() { # url, sha256, file
	curl -fsSL --retry 3 -o "$3" "$1"
	echo "$2  $3" | sha256sum -c --quiet || { echo "$1 is not the pinned file"; exit 1; }
}

say "packages and TF2 (app 232250)"
export DEBIAN_FRONTEND=noninteractive
rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL	# room for the game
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
[[ -f $TF/steam.inf ]] || { tail -n 30 /tmp/steamcmd.log; die "no TF2"; }
as_tf2 ln -sf $T/steamcmd/linux32/steamclient.so $T/.steam/sdk32/steamclient.so
grep PatchVersion $TF/steam.inf

say "SourceMod, TF2Attributes and this plugin"
get https://mms.alliedmods.net/mmsdrop/2.0/mmsource-2.0.0-git1286-linux.tar.gz 3813528baf8de57a9ff9417785c788c54ba0d56e10d2a9712a447bee2b53a05a /tmp/mm.tar.gz
get $SM_URL $SM_SHA /tmp/sm.tar.gz
tar -xzf /tmp/mm.tar.gz -C $TF
tar -xzf /tmp/sm.tar.gz -C $TF
get https://github.com/FlaminSarge/tf2attributes/releases/download/v1.7.5.1/tf2attributes.smx 4f0ceeaf8318c493a7430c3f8c707f5b98d6dfe931c3734262d1b2ffb88d1b4d $SM/plugins/tf2attributes.smx
# The gamedata in the repository is newer than the release
curl -fsSL --retry 3 -o $SM/gamedata/tf2.attributes.txt https://raw.githubusercontent.com/FlaminSarge/tf2attributes/fc91e05c429de5a743fb2a703cbb6e8921e8b547/gamedata/tf2.attributes.txt
chmod +x $SM/scripting/spcomp64
$SM/scripting/spcomp64 "$ROOT/scripting/zombiemod.sp" -i"$ROOT/scripting/include" -i"$SM/scripting/include" -o$SM/plugins/zombiemod.smx -E || die "the plugin does not compile"
$SM/scripting/spcomp64 "$ROOT/tools/looktest.sp" -i"$SM/scripting/include" -o$SM/plugins/looktest.smx -E || die "the look test does not compile"
$SM/scripting/spcomp64 "$ROOT/tools/stilltest.sp" -i"$SM/scripting/include" -o$SM/plugins/stilltest.smx -E || die "the still test does not compile"
cp "$ROOT/configs/zombiemod.cfg" $SM/configs/
cp "$ROOT/gamedata/zombiemod.txt" $SM/gamedata/
cp "$ROOT/translations/zombiemod.phrases.txt" $SM/translations/
rm -f $SM/plugins/{nextmap,randomcycle,rockthevote,nominations,mapchooser}.smx

if [[ $MAP == zm_* || $MAP == zom_* ]]; then
	# Our FastDL serves game clients only, so with the game's own client name
	curl -fsSL --retry 3 -A "Half-Life 2" "https://zeus.titan.tf/tf/maps/$MAP.bsp.bz2" | bunzip2 >"$TF/maps/$MAP.bsp" || die "$MAP is not on FastDL"
	curl -fsSL --retry 3 -A "Half-Life 2" "https://zeus.titan.tf/tf/maps/$MAP.nav.bz2" | bunzip2 >"$TF/maps/$MAP.nav" || { rm -f "$TF/maps/$MAP.nav"; echo "$MAP has no navigation mesh on FastDL"; }
fi
mkdir -p $SM/logs $TF/cfg/sourcemod
chown -R tf2:tf2 $TF/addons $TF/cfg $TF/maps
printf '%s\n' 'hostname "zombie mod test"' 'sv_lan 1' 'mp_timelimit 0' 'mp_winlimit 0' 'mp_maxrounds 0' \
	'tf_allow_server_hibernation 0' 'log on' 'sv_logecho 1' 'sv_logfile 0' "tf_bot_quota $BOTS" 'tf_bot_quota_mode normal' \
	'tf_bot_join_after_player 0' 'mp_autoteambalance 0' 'mp_teams_unbalance_limit 0' >$TF/cfg/server.cfg
# SourceMod runs this file after server.cfg, and writes one with the defaults when there is none
echo "zm_bots $SMART" >$TF/cfg/sourcemod/zombiemod.cfg

mkfifo $FIFO; : >$LOG
exec 9<>$FIFO
send() { echo "$1" >&9; }
alive() { pgrep -x srcds_linux >/dev/null; }
rounds() { smlog | grep -c 'Round over: .* won' || true; }

say "$ROUNDS rounds with $BOTS bots on $MAP, zm_bots $SMART"
cd $SRV
# script gives the server a terminal, so its output reaches the log at once
setsid script -qfc "setpriv --reuid=tf2 --regid=tf2 --init-groups env HOME=$T LD_LIBRARY_PATH=.:bin ./srcds_linux -game tf -console -norestart -insecure -nohltv -port 27015 +ip 0.0.0.0 +sv_lan 1 +maxplayers 32 +map $MAP" /dev/null <$FIFO >>$LOG 2>&1 &
end=$((SECONDS + 240))
until smlog | grep -q 'Zombie Mod .* is on'; do ((SECONDS < end)) || { send "sm plugins list"; sleep 3; die "Zombie Mod did not start"; }; sleep 2; done
# The game adds no bots while nobody at all is on, so the first one goes in by hand
send 'tf_bot_add 1 heavyweapons blue noquota "Stand-in"'
players() { tr -d '\r' <$LOG | awk 'NF >= 7 && $1 ~ /^[0-9.]+$/ && $6 ~ /^[0-9.]+$/ { n = $7 } END { print n + 0 }'; }
end=$((SECONDS + 90))
until (($(players) >= BOTS / 2)); do ((SECONDS < end)) || die "only $(players) of $BOTS bots joined"; send stats; sleep 5; done
# The server is idle most of the time, so the game can run faster
((SPEED == 1)) || { send "sv_cheats 1"; send "host_timescale $SPEED"; }
end=$((SECONDS + ROUNDS * 540 + 120))
while (($(rounds) < ROUNDS)); do
	alive || die "the server crashed"
	((SECONDS < end)) || die "$(rounds) of $ROUNDS rounds in time"
	send stats
	sleep 5
done
send status; sleep 3
keep

say "what happened"
smlog | grep -E '\[(zombiemod|stilltest)' | grep -vE 'Late join' | cut -c1-260 || true
# The stats command: CPU, in, out, uptime, map changes, FPS, players, connects
FPS=$(tr -d '\r' <$LOG | awk 'NF >= 7 && $1 ~ /^[0-9.]+$/ && $6 ~ /^[0-9.]+$/ && $7 >= 10 { n++; s += $6; if (!m || $6 < m) m = $6; c += $1 } END { if (n) printf "%.1f on average, %.1f at the lowest, CPU %.0f%%, %d samples", s / n, m, c / n, n }')
# The fullest side of zombies: how many, with flesh, entities on the server
LOOK=$(smlog | sed -nE 's/.*Look: ([0-9]+) zombies, ([0-9]+) with flesh, ([0-9]+) entities.*/\1 \2 \3/p' | sort -n | tail -n 1)
read -r ZOMBIES DRESSED ENTITIES <<<"${LOOK:-0 0 0}"
bodies() { smlog | grep -c "Body: $1" || true; }
BODIES="$(bodies 'broke apart') broke apart, $(bodies 'lost its head') lost their head, $(bodies whole) stayed whole"
echo "zombies at most: $ZOMBIES, $DRESSED of them with flesh, $ENTITIES entities; bodies: $BODIES"
STUCK=$(grep -acE '<BOT>.*" stuck ' $LOG || true)
echo "server FPS: ${FPS:-not measured}; stuck lines: $STUCK"
ERRORS=$(errors | grep -c . || true)
errors | cut -c1-200 | sort | uniq -c | sort -rn | head -n 20
{
	echo "**$MAP, $BOTS bots, zm_bots $SMART**: server FPS ${FPS:-not measured}, $STUCK stuck lines, $ERRORS error lines"
	echo "$ZOMBIES zombies at most, $DRESSED with flesh, $ENTITIES entities. Bodies: $BODIES"
	echo '```'; smlog | grep -oE '(Setup: |Round: |Round over: |Bots: |Still: |Charge: |Special: |Effects: ).*'; echo '```'
} >>"$GITHUB_STEP_SUMMARY"
[[ $ERRORS == 0 ]] || die "$ERRORS lines in SourceMod's error log"
smlog | grep -q 'Class pick: human stayed, class waits' || die "no human picked another class"
! smlog | grep -qE 'Class pick: (human lost|.*class forgotten)' || die "a human who picked another class died or lost the pick"
((ZOMBIES > 0 && DRESSED == ZOMBIES)) || die "$DRESSED of $ZOMBIES zombies have their flesh"
if [[ $SMART == 1 ]] && smlog | grep -q 'Bots: read a navigation mesh'; then
	smlog | grep -q 'Bots: built in the setup' || die "no line about what was built"
	! smlog | grep -q 'Bots: built in the setup: 0 sentries' || die "a setup ended without a sentry"
	# Bots that hang somewhere: a few for a moment, never one after the other
	read -r STOOD LONGEST <<<"$(smlog | sed -nE 's/.*Bots: ([0-9]+) zombie bots and ([0-9]+) human bots stood still .* the longest ([0-9]+) s.*/\1 \2 \3/p' |
		awk '{ n += $1 + $2; if ($3 > m) m = $3 } END { print n + 0, m + 0 }')"
	((STOOD <= ROUNDS && LONGEST <= 30)) || die "bots stood still without a reason $STOOD times in $ROUNDS rounds, the longest $LONGEST s"
	if ((ROUNDS >= 3)); then
		smlog | sed -nE 's/.*Special: (\w+) came ([0-9]+) times, used its ability ([0-9]+) times.*/\1 \2 \3/p' |
			awk '{ came[$1] += $2; used[$1] += $3 } END { for (k in came) { print k, came[k], used[k]; n++; bad += !came[k] || !used[k] } exit !n || bad }' ||
			die "a kind of special zombie did not come or did nothing"
	fi
fi
say "PASSED"
send quit
