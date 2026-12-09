# cdm_fastqc

CTS (CDM Task Service) job wrapper for [FastQC](https://www.bioinformatics.babraham.ac.uk/projects/fastqc/), which runs quality control checks on raw sequencing reads. It runs the `run_fastqc` task of the WILDS [ww-fastqc](https://github.com/getwilds/wilds-wdl-library/tree/main/modules/ww-fastqc) module, with the same command and output names.

## Container

Wraps the WILDS image [`getwilds/fastqc`](https://hub.docker.com/r/getwilds/fastqc) (v0.12.1), adding a non-root user and an entrypoint.

Published to `ghcr.io/firstnamehannah/cdm_fastqc`

**Entrypoint:** `fastqc_run` (`fastqc_run.sh`). The arguments are the FASTQ files:
- `fastqc_run <file.fastq.gz> [more files...]`: runs `fastqc --outdir /out --threads <n>` on all of them
- `fastqc_run fastqc <args>`: runs fastqc directly

FastQC can run as a single command, but it exits 0 when an input file is missing and writes a report for an empty file, so on CTS those jobs would look successful. The wrapper checks the inputs and the reports and fails instead.

**Reference data:** none

## Usage via CTS

### Example

```python
job = tscli.submit_job(
    "ghcr.io/firstnamehannah/cdm_fastqc:0.1.0@sha256:f2906237a030531505be9550b0fa014ce39ba03a7f2ae61153d5e6c881c160ec",
    [
        "cts/io/<YOUR_USERNAME>/rnaseq/reads/sample1_R1.fastq.gz",
        "cts/io/<YOUR_USERNAME>/rnaseq/reads/sample1_R2.fastq.gz",
    ],
    "cts/io/<YOUR_USERNAME>/output/fastqc/run1",
    cluster="kbase",
    declobber=True,
    output_mount_point="/out",
    args=[
        # "THREADS=2",                   # optional: files processed in parallel
        # "EXTRA_ARGS=--nogroup",        # optional: more fastqc options
        tscli.insert_files(),
    ],
    num_containers=1,                    # FastQC handles each file on its own, so any number works
    cpus=2,
    memory="4GB",
    runtime="PT30M",
)
```

Input files must be in MinIO with CRC64NVME checksums (`aws s3 cp ... --checksum-algorithm CRC64NVME`). FASTQ files can be plain or gzipped; FastQC also reads BAM and SAM.

**Paired-end data:** pass both R1 and R2. FastQC reports on each file separately, as the module does, so R1 and R2 each get their own report.

**Resources:** each thread processes one file and uses about 512 MB. By default the wrapper uses one thread per file, up to the number of CPUs. The module's defaults (2 CPUs, 4 GB) suit files under about 1 GB; for files over 5 GB, use 4 CPUs and 8 GB.

**Optional module inputs:** the module's `adapters`, `limits` and `contaminants` files map to FastQC's `--adapters`, `--limits` and `--contaminants` options. They can be passed with `EXTRA_ARGS`, but the file has to be inside the container, so they are not set up for CTS yet.

## Output

For each input, named after the file without `.gz`, `.fastq` or `.fq`:
- `<name>_fastqc.html`: the QC report to open in a browser
- `<name>_fastqc.zip`: the report data. `summary.txt` inside has a PASS/WARN/FAIL line per check, and `fastqc_data.txt` has the numbers behind each plot (use these for MultiQC or an importer)

The job fails, with a message saying what to fix, if:
- no input files are given,
- an input file is missing or empty,
- FastQC can't read a file (e.g. it isn't FASTQ),
- two inputs have the same name (e.g. `run1/sample.fastq.gz` and `run2/sample.fastq.gz`), so one report would overwrite the other,
- a report is missing after FastQC finishes

## Testing locally

```bash
docker build -t cdm_fastqc:test .
cd test && ./run_test.sh
```

`run_test.sh` covers the two cases the WILDS module tests, plus error cases:
- paired-end R1 + R2 (two reports)
- single-end R1 only, with an extra option (one report)
- no input, a missing file, an empty file, and a file that isn't FASTQ (each should fail with a clear message)

The test reads in `test/test_in/` are 1,000 random 150 bp read pairs made for these tests.

## Citation and license

This wrapper builds on two projects. If you use it in your research, please cite both.

**FastQC** GPL-3.0 license ([source](https://github.com/s-andrews/FastQC)):

> Andrews S. (2010). FastQC: A Quality Control Tool for High Throughput Sequence Data. https://www.bioinformatics.babraham.ac.uk/projects/fastqc/

**WILDS Docker Library** (the base image `getwilds/fastqc:0.12.1`), MIT license ([LICENSE](https://github.com/getwilds/wilds-docker-library/blob/main/LICENSE)):

> Firman, T., Bishop, E., et al. (2026). WILDS Docker Library [Computer software]. GitHub. https://doi.org/10.5281/zenodo.21383372

Source: https://github.com/getwilds/wilds-docker-library
