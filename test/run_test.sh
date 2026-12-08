#!/bin/bash
# Local tests for cdm_fastqc. Run from the folder that holds test_in/:
#   bash run_test.sh            outputs go to a temporary folder, deleted at the end
#   KEEP=1 bash run_test.sh  ->  keep the outputs (the folder is printed at the end)
set -u
R1="sample_R1.fastq.gz"
R2="sample_R2.fastq.gz"

IMG=cdm_fastqc:test
OUT="$(mktemp -d)"                       # e.g. /var/folders/.../tmp.AbC123
chmod 777 "$OUT"                         # the container runs as uid 1000
if [[ "${KEEP:-0}" == 1 ]]; then
  trap 'echo; echo "outputs kept in: $OUT"' EXIT
else
  trap 'rm -rf "$OUT"' EXIT              # deleted even if the script fails or you press Ctrl-C
fi

run() {   # run <args...>; prints the last line and the exit code
  docker run --rm --user 1000 -v "$PWD/test_in:/in:ro" -v "$OUT/${T:-.}:/out" "$IMG" "$@" 2>&1 | tail -1
  echo "   exit: ${PIPESTATUS[0]}"
}
reports() { ls "$OUT" | tr '\n' ' '; echo; }

echo "== 1. Paired-end (R1 + R2) → two reports"
mkdir -p "$OUT/paired" && chmod 777 "$OUT/paired"
T=paired run "/in/$R1" "/in/$R2"
echo "   $(ls "$OUT/paired" | tr '\n' ' ')"

echo "== 2. Single-end (R1 only) with extra options → one report"
mkdir -p "$OUT/single" && chmod 777 "$OUT/single"
T=single run THREADS=1 EXTRA_ARGS="--nogroup" "/in/$R1"
echo "   $(ls "$OUT/single" | tr '\n' ' ')"

echo "== 3. Error checks (each should fail with exit 2 and a clear message)"
run                                    # no files
run /in/missing.fastq.gz               # file not there
run /in/empty.fastq                    # empty file
run /in/not_fastq.fastq                # not FASTQ

echo; echo "outputs: $(reports)"
