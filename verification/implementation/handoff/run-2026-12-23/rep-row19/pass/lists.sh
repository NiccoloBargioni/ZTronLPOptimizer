#!/bin/zsh
# lists.sh <tag> <what…>: the lists of before or after a piece, each in its own hold (PKG, its own debug build)
S=/private/tmp/claude-501/s/149215044765/scratchpad/rep-row19
H=$S/authors/hold.sh; N=/private/tmp/claude-501/s/149215044765/scratchpad/tools/names.sh; tag=$1; shift
run() { zsh $H $1-$tag swift test --skip-build --filter "$2"; zsh $N $S/logs/$1-$tag.log > $S/logs/$1-$tag-names.txt; date -u "+$1-$tag %H:%M:%S $(wc -l < $S/logs/$1-$tag-names.txt)"; grep -E "Test run with" $S/logs/$1-$tag.log | cut -c1-150; }
for w in "$@"; do
  case $w in
    simplex) run simplex 'ZTronLPSimplexTests\.';;
    ipm) run ipm 'ZTronLPInteriorPointTests\.';;
    search) run search 'WithinTheCheckFamilies|HandedOnEnds|ReviewPRE14Group|PresolveGrowth|ReviewDEF04Group|NodeBound|SearchEnds';;
    unbounded) run unbounded 'UnboundedRelaxationTests|UnverifiedRootClaim|UnverifiedNodeClaim|UnboundedClaimRootTwin|SearchRepair|ReviewUNB01';;
    engines) run engines 'PortfolioRepair|ReviewDEF04Group|ViolationRecord|ReadmeExample|ReviewMPR03Group|IllConditioned|UnboundedRelaxationCorpus|ReviewMPR02|ReviewDEF00|ReducedSearch|ReviewTRE03Step2|ReviewPRE16GroupRandomDuplicates|BranchAndBoundBasics';;
    netlib) run netlib 'NetlibCorpusTests';;
    mine) run mine 'UnboundedPoint|UnboundedAnswerPoint|UnboundedByAToleranceRay|UnboundedNotProved|WithinTheCheckFamilies|LeftOutColumns|UnprovenClaim';;
  esac
done
date -u "+done %H:%M:%S"
