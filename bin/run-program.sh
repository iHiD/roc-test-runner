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

base_dir=$(builtin cd "${BASH_SOURCE%/*}/.." || exit; pwd)

cd "$1" || exit 1

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
# bin/build-program.sh records which features the program was built with.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\t%s\n' "$(cat program-features 2> /dev/null || echo programs.stdout)" >&9
else
    # Without a calls pipe, the events from bin/stderr-relay.awk are dropped.
    exec 9> /dev/null
fi

if [[ ! -x program ]]; then
    echo "The program hasn't been built. Run bin/build-program.sh first." >&2
    exit 1
fi

# A traced program prints its line events to the error output, through `dbg`.
# So its world calls go to the error output too, and bin/stderr-relay.awk passes them all to the calls pipe in order.
calls="${INTEROP_CALLS:-}"
if [[ -n "${calls}" ]] && grep -q 'programs.executed_lines' program-features 2> /dev/null; then
    calls=/dev/stderr
fi

# The relay also sends each runtime error, passes any other text on to the error output, and exits with the program's exit code.
# The program's own output is left as it is.
exec 3>&1
{
    INTEROP_CALLS="${calls}" ./program
    printf '[WORLDS EXIT] %d\n' $? >&2
} 2>&1 1>&3 3>&- | awk -W interactive -f "${base_dir}/bin/stderr-relay.awk" >&9 3>&-
exit "${PIPESTATUS[1]}"
