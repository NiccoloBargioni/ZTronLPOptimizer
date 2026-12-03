- The README figures "under load" (risk 7 and row 9 of the §5 summary) and the Metal ranges
  "over eleven runs" have no command in the repository; PI-12 leaves them as they are.
- The thresholds at which PI-12 stops and asks the owner (twice the nodes, pivots per node not
  higher, load average below 2) are this plan's choice, not properties of the engines.
- The Thread Sanitizer job still runs with the default number of workers (PI-11 corrects the
  comment only).
