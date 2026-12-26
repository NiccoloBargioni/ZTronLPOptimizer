#!/bin/zsh
# lane_corpus.sh <lane-pkg>: the lane gets a .corpora of its own: the big read-only inputs
# are links into the repository's, everything that a script writes (panel records, the
# solution store) is a real folder in the lane. And the lane's Scripts become the checkout's.
R=/Users/admin/Documents/ZTronLPOptimizer; L=$1
[ -L $L/.corpora ] && rm $L/.corpora
mkdir -p $L/.corpora/miplib2017/panel
for e in miplib3 satlib; do [ -e $L/.corpora/$e ] || ln -s $R/.corpora/$e $L/.corpora/$e; done
for e in collection.zip collection-v1.test miplib2017-v37.solu; do [ -e $L/.corpora/miplib2017/$e ] || ln -s $R/.corpora/miplib2017/$e $L/.corpora/miplib2017/$e; done
rsync -a --delete --exclude .build --exclude __pycache__ --exclude .DS_Store $R/Scripts/ $L/Scripts/
echo "lane corpus and scripts: $L"
