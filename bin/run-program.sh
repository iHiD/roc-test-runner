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

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\tprograms.stdout\tprograms.structured_errors\n' >&9
fi

base_dir=$(builtin cd "${BASH_SOURCE%/*}/.." || exit; pwd)

cd "$1" || exit 1

if [[ ! -x program ]]; then
    echo "The program hasn't been built. Run bin/build-program.sh first." >&2
    exit 1
fi

# Without a calls pipe, the events from bin/stderr-relay.awk are dropped.
[ -n "${INTEROP_CALLS:-}" ] || exec 9> /dev/null

# The program's error output goes through bin/stderr-relay.awk, which sends each runtime error to the
# calls pipe, passes the text on to the error output, and exits with the program's exit code.
# The program's own output is left as it is.
exec 3>&1
{
    ./program
    printf '[WORLDS EXIT] %d\n' $? >&2
} 2>&1 1>&3 3>&- | awk -W interactive -f "${base_dir}/bin/stderr-relay.awk" >&9 3>&-
exit "${PIPESTATUS[1]}"
