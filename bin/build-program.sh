#!/usr/bin/env bash

# Synopsis:
# Build the program in a folder once, so bin/run-program.sh can run it any number of times.

# Arguments:
# $1: path to the folder that holds the program, with main.roc as its entry file

# Output:
# The compiler's errors and warnings, on the error output.
# Exits with 0 if the program built, and with 1 if it has an error.
# The built program is left in the folder as `program`.

# Example:
# ./bin/build-program.sh path/to/program/folder/

if [[ -z "$1" ]]; then
    echo "usage: ./bin/build-program.sh path/to/program/folder/" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\tprograms.stdout\tprograms.structured_errors\n' > "${INTEROP_CALLS}"
fi

base_dir=$(builtin cd "${BASH_SOURCE%/*}/.." || exit; pwd)

cd "$1" || exit 1
mkdir -p build || exit 1

# Roc exits with 0 for clean code, 2 for warnings only and 1 for errors.
compile() {
    output=$("$@" 2>&1)
    status=$?
    if (( status != 0 && status != 2 )); then
        printf '%s\n' "$output" >&2
        send_errors
        exit 1
    fi
}

# Sends each error in the compiler's output as an @error_raised event.
# `roc check` reports syntax and type errors in the same way, but `roc fmt --check` only parses,
# so a file it can't parse has a syntax error.
send_errors() {
    [ -n "${INTEROP_CALLS:-}" ] || return
    local kind=compile
    roc fmt --check main.roc 2>&1 | grep -q 'ParsingFailed' && kind=syntax
    printf '%s\n' "$output" | awk -v kind="${kind}" -f "${base_dir}/bin/compile-errors.awk" >> "${INTEROP_CALLS}"
}

if [[ -f preprocess.awk ]]; then
    # The folder's preprocess.awk rewrites main.roc, so the code is checked first as
    # it was written, and every error and warning shows the program's own text.
    compile roc check --no-cache main.roc
    (( status == 2 )) && printf '%s\n' "$output" >&2

    cp ./*.roc build/ || exit 1
    (cd build && awk -f ../preprocess.awk -- *.roc) || exit 1
    compile roc build --no-cache build/main.roc --output=build/program
else
    compile roc build --no-cache main.roc --output=build/program
    (( status == 2 )) && printf '%s\n' "$output" >&2
fi

# Roc writes an executable for code with errors too, so only one from a build
# with no errors is moved to where bin/run-program.sh looks for it.
mv build/program program
