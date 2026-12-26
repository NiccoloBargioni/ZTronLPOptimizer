#!/bin/zsh
# build_lock.sh take <name> | release <name> | check
# TWO builds or test runs at a time on this machine, and no more (the owner, 2026-12-23: fewer builds
# at once). Every agent and the session itself run each `swift` command between take and release.
# take: waits (at most 9 minutes per call; call again while it prints WAIT) until one of the two places
#       is free AND no agent with a more urgent repair is waiting (the order is ORDER below).
#       Hold a place for one build and its runs, at most 20 minutes, then release and think without it.
#       A place held for more than 45 minutes is broken by the next caller.
N=/private/tmp/claude-501/s/149215044765/scratchpad
ROOT=${BUILD_LOCK_ROOT:-$N/tre03/review}
SLOTS=($ROOT/lock $ROOT/lock2)
Q=$ROOT/waiting
POLL=${BUILD_LOCK_POLL:-15}
WAITMAX=${BUILD_LOCK_WAIT:-540}
# First is served first. A name that is not listed comes after all of these.
ORDER=(session search5 aut g-tre02 g-mpr03 g-tre03 g-def01 def05 search4 spx2 pre2 tre3 def01 def04c g-tre01)
rank() { local i=1 n; for n in $ORDER; do [ "$n" = "$1" ] && { echo $i; return; }; i=$((i+1)); done; echo 99; }
# The second a place was taken, or nothing while its holder is still writing it or it is gone.
since_of() { local v; v=$(cat $1/since 2>/dev/null); [[ "$v" == <-> ]] && echo $v; }
holders() { local k; for k in $SLOTS; do [ -d $k ] && echo -n "$(cat $k/owner 2>/dev/null) "; done; }
case "$1" in
take)
  name=$2
  [ -n "$name" ] || { echo "usage: build_lock.sh take <name>"; exit 2; }
  for k in $SLOTS; do [ "$(cat $k/owner 2>/dev/null)" = "$name" ] && { echo "$name already holds a place: release it first"; exit 2; }; done
  mkdir -p $Q
  me=$(rank $name)
  end=$(( $(date +%s) + WAITMAX ))
  trap 'rm -f $Q/$name' EXIT INT TERM
  got=""
  while true; do
    touch $Q/$name
    better=""
    for f in $Q/*(N); do
      o=${f:t}
      [ "$o" = "$name" ] && continue
      [ $(( $(date +%s) - $(stat -f %m $f 2>/dev/null || echo 0) )) -gt 60 ] && continue
      [ $(rank $o) -lt $me ] && better=$o
    done
    if [ -z "$better" ]; then
      for k in $SLOTS; do
        if mkdir $k 2>/dev/null; then got=$k; break; fi
        t0=$(since_of $k)
        if [ -n "$t0" ] && [ $(( $(date +%s) - t0 )) -gt 2700 ]; then
          echo "BROKE the place of $(cat $k/owner 2>/dev/null) (held for more than 45 minutes)"; rm -rf $k
          mkdir $k 2>/dev/null && { got=$k; break; }
        fi
      done
      [ -n "$got" ] && break
    fi
    if [ $(date +%s) -ge $end ]; then
      echo "WAIT: ${better:+$better is served first; }both places are held ($(holders)); call take again"; exit 3
    fi
    sleep $POLL
  done
  rm -f $Q/$name
  echo "$name" > $got/owner; date +%s > $got/since.new; mv $got/since.new $got/since
  echo "LOCK taken by $name at $(date -u +%H:%M:%S) UTC"
  ;;
release)
  for k in $SLOTS; do
    if [ "$(cat $k/owner 2>/dev/null)" = "$2" ]; then
      t0=$(since_of $k); held=$(( $(date +%s) - ${t0:-$(date +%s)} )); rm -rf $k; echo "LOCK released by $2 after $held s"; exit 0
    fi
  done
  echo "no place is held by $2 (holders: $(holders))"; exit 2
  ;;
check)
  for k in $SLOTS; do
    t0=$(since_of $k)
    [ -d $k ] && echo "${k:t}: held by $(cat $k/owner 2>/dev/null) for $(( $(date +%s) - ${t0:-$(date +%s)} )) s" || echo "${k:t}: free"
  done
  w=$(ls $Q 2>/dev/null | tr '\n' ' '); [ -n "$w" ] && echo "waiting: $w"
  exit 0
  ;;
*) echo "usage: build_lock.sh take <name> | release <name> | check"; exit 2;;
esac
