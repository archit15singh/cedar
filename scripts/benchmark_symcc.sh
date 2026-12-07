#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

if [[ $# -ne 3 ]]; then
    printf 'Usage: %s /path/to/cvc5-1 /path/to/cvc5-2 /path/to/cvc5-3\n' "$0" >&2
    exit 2
fi

solvers=()
versions=()
for solver in "$@"; do
    if [[ "$solver" != /* ]]; then
        solver="$PWD/$solver"
    fi
    if [[ ! -f "$solver" || ! -x "$solver" ]]; then
        printf 'Solver is not executable: %s\n' "$solver" >&2
        exit 2
    fi
    version=$("$solver" --version)
    solvers+=("$solver")
    versions+=("${version%%$'\n'*}")
done

cd "$(dirname "${BASH_SOURCE[0]}")/.."
timings=$(mktemp -d "${TMPDIR:-/tmp}/cedar-symcc-benchmark.XXXXXXXX")
trap 'rm -rf "$timings"' EXIT
TIMEFORMAT='%R'

cargo test --locked -p cedar-policy-symcc --test cedar_examples --no-run >&2

# Rotate which solver runs first in each round.
for round in 0 1 2; do
    for slot in 0 1 2; do
        solver_index=$(((round + slot) % 3))
        printf 'Round %s, %s\n' "$((round + 1))" "${versions[$solver_index]}" >&2
        {
            time CVC5="${solvers[$solver_index]}" cargo test --locked -p cedar-policy-symcc \
                --test cedar_examples -- --test-threads=1 >&3 2>&3
        } 3>&2 2>>"$timings/$solver_index"
    done
done

printf '| Solver | Median end-to-end seconds (3 runs) |\n'
printf '| --- | ---: |\n'
for solver_index in 0 1 2; do
    median=$(sort -n "$timings/$solver_index" | sed -n '2p')
    printf '| %s | %s |\n' "${versions[$solver_index]}" "$median"
done
