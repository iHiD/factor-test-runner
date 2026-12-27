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

if [[ ! -f program.image ]]; then
    echo "program.image is missing. Build the program with bin/build-program.sh first." >&2
    exit 1
fi

exec factor -i=program.image -e='USING: kernel namespaces ; "program" get-global call( -- )'
