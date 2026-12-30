#!/usr/bin/env bash

# Synopsis:
# Run the program that bin/build-program.sh built, once.

# Arguments:
# $1: path to the folder that holds the built program

# The caller sets INTEROP_CALLS and INTEROP_REPLIES to the paths of two named
# pipes, and the program's library uses them.

# Output:
# The program's output, error output and exit code.

# Example:
# INTEROP_CALLS=/tmp/calls INTEROP_REPLIES=/tmp/replies ./bin/run-program.sh path/to/program/folder/

set -euo pipefail

if [[ -z "${1:-}" ]]; then
    echo "usage: $0 path/to/program/folder/" >&2
    exit 1
fi

cd "$1"

features=$'tests.results_per_test\ttests.task_ids\tprograms.stdout'
if [[ ! -f program.untraced ]]; then
    features+=$'\tprograms.executed_lines\tprograms.stdout_per_line'
fi
features+=$'\tprograms.structured_errors'

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\t%s\n' "${features}" >&9
fi

if [[ ! -f program.image ]]; then
    echo "program.image is missing. Build the program with bin/build-program.sh first." >&2
    exit 1
fi

# The tracer connects to the caller before the program starts, and sends
# an error that stops the program. An untraced program has no line markers,
# so it sends no lines, and its errors have no line.
exec factor -i=program.image -e='USING: namespaces worlds-trace ; "program" get-global run-program'
