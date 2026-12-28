#!/usr/bin/env bash

# Synopsis:
# Run the program in a folder once, after bin/build-program.sh has built it.

# Arguments:
# $1: path to the folder that holds the built program

# Environment:
# INTEROP_CALLS and INTEROP_REPLIES: the paths of two named pipes.
# The program inherits them, and its library uses them.

# Output:
# The program's output, error output and exit code.

# Example:
# ./bin/run-program.sh path/to/program/folder/

if [[ -z "$1" ]]; then
    echo "usage: ./bin/run-program.sh path/to/program/folder/" >&2
    exit 1
fi

cd "$1" || exit 1

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
# bin/build-program.sh records which features the program was built with.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\t%s\n' "$(cat program-features 2> /dev/null || echo programs.stdout)" >&9
fi

if [[ ! -x program ]]; then
    echo "The program hasn't been built. Run bin/build-program.sh first." >&2
    exit 1
fi

exec ./program
