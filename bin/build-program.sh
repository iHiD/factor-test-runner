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

lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../lib" && pwd)"

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n' > "${INTEROP_CALLS}"
fi

cd "$1"
rm -f program.untraced

# The traced build starts from worlds.image, saved next to factor.image when
# the Docker image is built. It has lib/parser-hook.factor loaded, which
# changes Factor's parser so that the code in main.factor calls the tracer in
# lib/worlds-trace. If that build fails for any reason, the plain build
# below runs in a new Factor and reports the student's own errors.
# The build works out the top-level code's stack effect and saves it with
# the code, because working it out at run time expands any macros in it,
# and a macro such as undo can run the tracer's words as it does.
traced_output=$(mktemp)
traced_errors=$(mktemp)
worlds_image="$(dirname "$(command -v factor)")/worlds.image"
if factor -i="${worlds_image}" -roots=.:"${lib_dir}" -e="
USING: assocs compiler.errors compiler.tree.propagation.call-effect kernel
memory namespaces parser sequences system worlds-trace ;
\"main.factor\" main-path set-global
t traced? set-global
\"main.factor\" parse-file \"program\" set-global
f main-path set-global
\"program\" get-global cached-effect drop
compiler-errors get-global assoc-empty? [ 1 exit ] unless
\"program.image\" save-image" > "${traced_output}" 2> "${traced_errors}"; then
    cat "${traced_output}"
    cat "${traced_errors}" >&2
    rm "${traced_output}" "${traced_errors}"
    exit 0
fi
rm "${traced_output}" "${traced_errors}"

# parse-file compiles main.factor and the vocabularies it uses from the folder,
# and returns the file's top-level code as a quotation without running it.
# A word with a wrong stack effect doesn't stop parse-file. Factor keeps the
# error and raises it when the word is called, so the build prints those
# errors itself, lowest line first.
# Each error also goes on the calls pipe as data, through lib/worlds-trace/errors.
# This build starts from worlds.image too, which has that vocabulary loaded.
# The parser hook in it changes only the file named by main-path, which is
# unset here, so the student's code parses as Factor parses it.
# If this build works where the traced one failed, the program runs untraced.
factor -i="${worlds_image}" -roots=.:"${lib_dir}" -e='
USING: accessors assocs compiler.errors continuations io kernel memory
namespaces parser sequences sorting source-files.errors.debugger system
worlds-trace.errors ;
[ "main.factor" parse-file ] [ dup send-parse-error rethrow ] recover
"program" set-global
compiler-errors get-global values [ line#>> 0 or ] sort-by
[
    dup [ send-compile-error ] each
    error-stream get [ [ error. nl ] each flush ] with-output-stream* 1 exit
] unless-empty
"program.image" save-image'
touch program.untraced
