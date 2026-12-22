#!/bin/bash
# CTS entrypoint for FastQC. Runs the run_fastqc task of the WILDS ww-fastqc module
# (https://github.com/getwilds/wilds-wdl-library/tree/main/modules/ww-fastqc):
#
#   fastqc --outdir <out> --threads <n> [extra options] <fastq files...>
#
# producing <name>_fastqc.html and <name>_fastqc.zip for each input.
#
#   fastqc_run <file.fastq[.gz]> [more files...]    → /out/<name>_fastqc.{html,zip}
#   fastqc_run fastqc <args...>                     runs fastqc directly
#
# Settings, as KEY=VALUE arguments before the files (or environment variables):
#   THREADS     files processed in parallel (default: number of files, at most the CPUs)
#   OUT_DIR     output folder (default /out, the CTS output mount)
#   EXTRA_ARGS  more fastqc options, e.g. "--nogroup --kmers 7"
#
# Additions to the module, for CTS: FastQC exits 0 when an input is missing, and
# writes a report for an empty file, so the job would look successful. This wrapper
# fails instead, and also fails if two inputs would write reports with the same name.
set -euo pipefail

log() { echo "[fastqc_run] $*" >&2; }
die() { echo "error: $*" >&2; exit 2; }
usage="usage: fastqc_run [--threads N] [--kmers N] [--nogroup] <file.fastq[.gz]>... | fastqc_run fastqc <args>"

[[ "${1:-}" == fastqc ]] && { shift; exec fastqc "$@"; }

# KEY=VALUE settings before the files.
options=()
while [[ "${1:-}" == -* ]]; do
    case "$1" in
        --threads) THREADS="${2:-}"; shift 2 || die "--threads needs a number" ;;
        --kmers)   options+=(--kmers "${2:-}"); shift 2 || die "--kmers needs a number" ;;
        --nogroup) options+=(--nogroup); shift ;;
        *)         die "unknown option: $1" ;;
    esac
done
OUT_DIR="${OUT_DIR:-/out}"


(( $# > 0 )) || { echo "$usage" >&2; die "no input files given"; }

# FastQC's report name: the file name minus these endings, plus _fastqc.
report_name() {
    local n; n="$(basename "$1")"
    for ext in gz bz2 txt fastq fq csfastq sam bam ubam; do n="${n%."$ext"}"; done
    echo "${n}_fastqc"
}

declare -A seen=()
for f in "$@"; do
    [[ -f "$f" ]] || die "input not found: $f"
    [[ -n "$(zcat -f "$f" | head -c1)" ]] || die "input is empty: $f"
    r="$(report_name "$f")"
    [[ -z "${seen[$r]:-}" ]] || die "$f and ${seen[$r]} would both write $r.zip; rename one"
    seen[$r]="$f"
done

THREADS="${THREADS:-1}"
mkdir -p "$OUT_DIR"

log "running FastQC on $# file(s) with $THREADS thread(s)"
fastqc --outdir "$OUT_DIR" --threads "$THREADS" "${options[@]}" "$@" \
    || die "fastqc failed (exit $?); see the messages above"

# FastQC reports most failures but still exits 0 for some, so check every report.
missing=()
for f in "$@"; do
    r="$(report_name "$f")"
    [[ -s "$OUT_DIR/$r.zip" && -s "$OUT_DIR/$r.html" ]] || missing+=("$f")
done
(( ${#missing[@]} == 0 )) || die "no report for: ${missing[*]}"

for f in "$@"; do
    r="$(report_name "$f")"
    total="$(unzip -p "$OUT_DIR/$r.zip" '*/fastqc_data.txt' | awk -F'\t' '$1 == "Total Sequences" {print $2}')"
    [[ "$total" =~ ^[1-9][0-9]*$ ]] || die "FastQC found no reads in: $f"
done

log "done: ${#seen[@]} report(s) in $OUT_DIR"
