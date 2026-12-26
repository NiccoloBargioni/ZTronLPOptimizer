#!/bin/zsh
# def01_lock.sh take <k> | release <k> | check : one reviewer of DEF-01 at a time builds or runs
# in the shared tree. take: waits (at most 9 minutes per call; call again while it prints WAIT)
# until the lock is free; a lock older than 25 minutes is broken after the sources are put back.
# release: puts back any source file that differs from the reference (and says so), frees the lock.
N=/private/tmp/claude-501/s/149215044765/scratchpad
L=/private/tmp/claude-501/s/642156962994/scratchpad/lu06/review/tree
V=$N/def01/review; K=$V/lock
restore() {
  ( cd $V/ref && find Sources -type f -name '*.swift' ) | while read f; do
    cmp -s "$V/ref/$f" "$L/$f" || { cp "$V/ref/$f" "$L/$f"; echo "RESTORED $f"; }
  done
  ( cd $L && find Sources -type f -name '*.swift' ) | while read f; do
    [ -e "$V/ref/$f" ] || { mv "$L/$f" "$V/broken/$(basename $f).$(date +%s)"; echo "REMOVED $f (not in the reference)"; }
  done
}
case "$1" in
take)
  end=$(( $(date +%s) + 540 ))
  while ! mkdir $K 2>/dev/null; do
    if [ -f $K/since ] && [ $(( $(date +%s) - $(cat $K/since) )) -gt 1500 ]; then
      echo "BROKE the lock of step $(cat $K/owner 2>/dev/null) (older than 25 minutes)"; restore; rm -rf $K; continue
    fi
    [ $(date +%s) -ge $end ] && { echo "WAIT: step $(cat $K/owner 2>/dev/null) holds the lock; call take again"; exit 3; }
    sleep 15
  done
  date +%s > $K/since; echo "$2" > $K/owner; echo "LOCK taken by step $2 at $(date -u +%H:%M:%S) UTC"
  ;;
release)
  [ "$(cat $K/owner 2>/dev/null)" = "$2" ] || { echo "the lock is not held by step $2 (owner: $(cat $K/owner 2>/dev/null))"; exit 2; }
  restore; held=$(( $(date +%s) - $(cat $K/since) )); rm -rf $K; echo "LOCK released by step $2 after $held s"
  ;;
check)
  [ -d $K ] && echo "held by step $(cat $K/owner) for $(( $(date +%s) - $(cat $K/since) )) s" || echo free
  ;;
esac
