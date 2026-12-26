#!/bin/zsh
# The proof run: the two changed sources as S/base has them, the kit's tests kept, one build, the filter; then the
# kit's sources back, each compared with the kit.
T=/private/tmp/claude-501/s/149215044765/scratchpad/tools; S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-pre18
A=$S/authors/scratch; L=$S/logs; K=$S/kits/REP-final; PKG=/private/tmp/claude-501/s/642156962994/scratchpad/lu/pkg
F='MappedCertificate|ReviewPRE18|PresolveCertificateTests|ReviewDEF00Group|ReviewPRE14GroupMergedScale'
SRC=(Sources/ZTronLPSimplex/Simplex.swift Sources/ZTronLPInteriorPoint/InteriorPoint.swift)
for f in $SRC; do cmp $PKG/$f $K/$f || { echo "the tree is not the kit: stop"; exit 1; }; done
until zsh $T/build_lock.sh take pre18; do sleep 1; done
date -u; uptime
for f in $SRC; do cp $S/base/$f $PKG/$f; cmp $PKG/$f $S/base/$f && echo "base in place: $f"; done
cp $A/proof/ProofStub.swift $PKG/Sources/ZTronLPSimplex/ProofStub.swift
cd $PKG; swift build --build-tests > $L/build-proof.log 2>&1; b=$?; echo "proof build: exit $b"; grep -E "error:" $L/build-proof.log | head -8 | cut -c1-260
[ $b = 0 ] && { swift test --skip-build --filter $F > $L/proof-base.log 2>&1; echo "tests: exit $?"; zsh $T/names.sh $L/proof-base.log > $L/proof-base-names.txt; }
rm $PKG/Sources/ZTronLPSimplex/ProofStub.swift
for f in $SRC; do cp $K/$f $PKG/$f; done
date -u; uptime
zsh $T/build_lock.sh release pre18
grep -v "^DELETED" $K/files.txt | while read f; do cmp $PKG/$f $K/$f && echo "same as the kit: $f"; done
[ -e $PKG/Sources/ZTronLPSimplex/ProofStub.swift ] && echo "STUB STILL THERE" || echo "the stub is gone"
