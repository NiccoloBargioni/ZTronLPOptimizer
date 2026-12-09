#!/bin/bash
# t.sh <name> <content>: lint a scratch tree; print D14 table (write mode into tree) and D14 messages
W=/private/tmp/claude-501/s/088141290024/scratchpad/review-def14/work
L=/private/tmp/claude-501/s/088141290024/scratchpad/review-def14/tree/Scripts/lint.sh
R=$W/a/$1; rm -rf $R; mkdir -p $R/Sources/X; printf '%s\n' "$2" > $R/Sources/X/V.swift
OUT="$(bash $L $R 2>&1)"; RC=$?
echo "== $1 rc=$RC"; printf '%s\n' "$OUT" | grep -A3 'D14' | grep -v '^--'
