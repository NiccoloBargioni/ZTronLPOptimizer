#!/bin/zsh
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18; A=$S/authors/scratch; L=$S/logs
until zsh $T/build_lock.sh take pre18; do sleep 1; done
for m in "thinx1024 809" "thinx1024 950" "thinx32768 138" "thinx1048576 114" "thinx1048576 138" "thinx1048576 163" "thinx1048576 271" "thinx1048576 274" "thinx1048576 322"; do
  echo "== $m"; $A/showbase ${=m} interior | cut -c1-330; $A/showkit ${=m} interior | grep -v "more than 30%" | cut -c1-400; done
for w in base kit; do for e in interior dual primal; do $A/show$w parallel 5130 $e | cut -c1-300; done; done
for e in interior dual primal; do $A/showkit parallel 4445 $e | cut -c1-420; done
zsh $T/build_lock.sh release pre18
