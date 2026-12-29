# Task 21 repeatable engine stress test

This is a test-only harness, not the public app or SQL/API code. It loads the current repository's Arena HTML and three original game JS files, simulates DOM events, virtual time and isolated local storage, and generates deterministic guest game journals. It never contacts SQL Server or the network. The independent Python verifier checks game rules, timing, identities and totals. Virtual time and simulated layouts are not real-device latency or browser certification. Use the separate browser and SQL certification procedures for those.

Requirements: Node.js and Python 3. Set an empty PLUCK_CERT_OUTPUT directory outside the repository. The following commands use Bash; each worker writes a separate file, and the verifier rejects duplicates.

```bash
export PLUCK_CERT_OUTPUT="$(mktemp -d)"
for i in 0 1 2 3; do
  node certification/task21/stress.cjs CLASSIC "$((i*250))" 250 "classic-$i" &
  node certification/task21/stress.cjs HIGH_STAKES "$((100000+i*250))" 250 "high-$i" &
done
wait
python3 certification/task21/verify.py "$PLUCK_CERT_OUTPUT"/classic-*.jsonl "$PLUCK_CERT_OUTPUT"/high-*.jsonl
```

For the full run the verifier emits stress_summary.json and sql_samples.json in the output directory. SQL samples are selected to cover both modes, all thresholds and difficulties, and available tiebreaker combinations. Do not import these virtual-clock test fixtures into production. Do not treat a partial worker run as certification: the complete result must include pass:true, exactly 1,000 completed matches in each mode, and 2,000 unique IDs/deal sequences.
