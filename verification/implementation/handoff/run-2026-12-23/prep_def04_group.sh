#!/bin/zsh
# prep_def04_group.sh: the tree and the folder of the DEF-04 group reviewer: the lane B/lu/pkg
# becomes the checkout's state (Sources, Tests, Scripts, Package.swift, README.md), is built in
# debug, its runner in release; G gets the reference copies and the papers.
N=/private/tmp/claude-501/s/149215044765/scratchpad; B=/private/tmp/claude-501/s/642156962994/scratchpad
R=/Users/admin/Documents/ZTronLPOptimizer; L=$B/lu/pkg; S=$N/def04; G=$S/review/group
H=$R/verification/implementation/handoff/run-2026-12-23
mkdir -p $G/ref $G/step-reviews $G/authors $G/tests
for d in Sources Tests; do rsync -a --delete --exclude .DS_Store $R/$d/ $L/$d/; done
rsync -a --delete --exclude .build --exclude __pycache__ --exclude .DS_Store $R/Scripts/ $L/Scripts/
cp $R/Package.swift $R/README.md $L/
for d in Sources Tests; do rsync -a --delete $L/$d/ $G/ref/$d/; done
rsync -a --delete --exclude .build --exclude __pycache__ $L/Scripts/ $G/ref/Scripts/
cp $S/review/step1/spec.md $G/spec.md
for k in 1 2 3 4 5 6 7 8 9; do mkdir -p $G/step-reviews/step$k; cp $H/def04/step$k/* $G/step-reviews/step$k/ 2>/dev/null; done
cp $S/authors/report.md $G/authors/report-def04.md
cp $N/rep-def04/authors/report.md $G/authors/report-rep-def04.md
cp $N/rep-def04b/authors/report.md $G/authors/report-rep-def04b.md
cp $N/briefs/def04.md $N/briefs/rep-def04.md $N/briefs/rep-def04b.md $G/authors/ 2>/dev/null
cd $L || exit 2
s=$(date +%s); swift build --build-tests > $G/prep-build-debug.log 2>&1; echo "debug build exit $? after $(( $(date +%s) - s )) s"
s=$(date +%s); swift build -c release --package-path Scripts/miplib > $G/prep-build-runner.log 2>&1; echo "runner build exit $? after $(( $(date +%s) - s )) s"
ls -la Scripts/miplib/.build/release/Runner | awk '{print $6, $7, $8, $9}'
(cd Scripts/miplib && zsh selftest-check.sh 2>&1 | tail -1)
swift test --skip-build --filter "FinalCheckTests|PortfolioFinalCheckTests" 2>&1 | grep "Test run with" | cut -c1-120
echo "prep done $(date -u +%H:%M) UTC"
