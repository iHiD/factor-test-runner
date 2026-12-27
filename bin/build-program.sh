#!/usr/bin/env bash

# Synopsis:
# Build the program in a folder once, so bin/run-program.sh can run it any number of times.

# Arguments:
# $1: path to the folder that holds the program, with main.factor as its entry file

# Output:
# Factor's errors on the error output, each with its file and line.
# The built program is left in the folder as program.image.
# The exit code is 0 if the program built, and 1 otherwise.

# Example:
# ./bin/build-program.sh path/to/program/folder/

set -euo pipefail

if [[ -z "${1:-}" ]]; then
    echo "usage: $0 path/to/program/folder/" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\n' > "${INTEROP_CALLS}"
fi

cd "$1"

# parse-file compiles main.factor and the vocabularies it uses from the folder,
# and returns the file's top-level code as a quotation without running it.
# A word with a wrong stack effect doesn't stop parse-file. Factor keeps the
# error and raises it when the word is called, so the build prints those
# errors itself, lowest line first.
exec factor -roots=. -e='
USING: accessors assocs compiler.errors io kernel memory namespaces parser
sequences sorting source-files.errors.debugger system ;
"main.factor" parse-file "program" set-global
compiler-errors get-global values [ line#>> 0 or ] sort-by
[ error-stream get [ [ error. nl ] each flush ] with-output-stream* 1 exit ] unless-empty
"program.image" save-image'
