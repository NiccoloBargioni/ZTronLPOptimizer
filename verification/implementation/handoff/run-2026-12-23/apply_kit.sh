#!/bin/zsh
# apply_kit.sh <S> <kit> [<earlier-kit> ...]: a repair kit's files into the checkout. A file
# goes in when the checkout's copy is the one the kit was built on (S/base, or the newest of
# the earlier kits of S given as arguments that has the file); otherwise it is listed as
# CONFLICT and not written (merge by hand: git merge-file -p <checkout> <base> <kit>).
S=$1; kit=$2; shift 2
R=/Users/admin/Documents/ZTronLPOptimizer; cd $R || exit 2
K=$S/kits/$kit
[ -d $K ] || { echo "no kit $K"; exit 3 }
grep -v '^DELETED' $K/files.txt | while read f; do
  prev=$S/base/$f; for p in "$@"; do [ -e $S/kits/$p/$f ] && prev=$S/kits/$p/$f; done
  if cmp -s "$K/$f" "$f"; then echo "same $f"
  elif [ ! -e "$f" ] && [ ! -e "$prev" ]; then mkdir -p "$(dirname $f)"; cp "$K/$f" "$f"; echo "new  $f"
  elif [ -e "$prev" ] && cmp -s "$f" "$prev"; then cp "$K/$f" "$f"; echo "put  $f"
  else echo "CONFLICT $f (base: $prev)"; fi
done
grep '^DELETED' $K/files.txt | sed 's/^/kit says /'
