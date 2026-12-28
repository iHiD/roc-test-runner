#!/usr/bin/env bash

# Synopsis:
# Build the program in a folder once, so bin/run-program.sh can run it any number of times.

# Arguments:
# $1: path to the folder that holds the program, with main.roc as its entry file

# Output:
# The compiler's errors and warnings, on the error output.
# Exits with 0 if the program built, and with 1 if it has an error.
# The built program is left in the folder as `program`, and the features it was built with as `program-features`.

# Example:
# ./bin/build-program.sh path/to/program/folder/

if [[ -z "$1" ]]; then
    echo "usage: ./bin/build-program.sh path/to/program/folder/" >&2
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    printf '@launched\tprograms.stdout\tprograms.executed_lines\n' > "${INTEROP_CALLS}"
fi

base_dir=$(builtin cd "${BASH_SOURCE%/*}/.." || exit; pwd)

cd "$1" || exit 1

# Roc exits with 0 for clean code, 2 for warnings only and 1 for errors.
compile() {
    output=$("$@" 2>&1)
    status=$?
    if (( status != 0 && status != 2 )); then
        printf '%s\n' "$output" >&2
        exit 1
    fi
}

# The code is checked first as it was written, so every error and warning shows the program's own text.
compile roc check --no-cache main.roc
(( status == 2 )) && printf '%s\n' "$output" >&2

# Builds a copy of the code in build/.
# With `traced`, bin/trace.awk adds a line call in front of each statement of main.roc, and the copy
# imports program-lib/Worlds.roc. No line of main.roc moves. Its lines in `skip` are left alone.
# $1: `traced` or `plain`
build_copy() {
    if [[ -d build ]]; then rm -r build || exit 1; fi
    mkdir build && cp ./*.roc build/ || exit 1
    if [[ -f preprocess.awk ]]; then
        # The folder's preprocess.awk rewrites the calls in main.roc, such as Maze.move!() on line 7 into Maze.move_at!(7).
        (cd build && awk -f ../preprocess.awk -- *.roc) || exit 1
    fi
    if [[ "$1" == traced ]]; then
        cp "${base_dir}/program-lib/Worlds.roc" build/ || exit 1
        awk -v skip="${skip}" -f "${base_dir}/bin/trace.awk" build/main.roc > build/traced.roc || { copy_status=1; return; }
        mv build/traced.roc build/main.roc || exit 1
        output=$(roc build --no-cache --opt=dev build/main.roc --output=build/program 2>&1)
    else
        output=$(roc build --no-cache build/main.roc --output=build/program 2>&1)
    fi
    copy_status=$?
}

features='programs.stdout'
skip=''
copy_status=1
build_copy traced
if (( copy_status != 0 && copy_status != 2 )); then
    # The lines the compiler names, and the traced line above each, are left alone the second time.
    skip=$(printf '%s\n' "${output}" | sed -n -E 's/^── ✗ .* (build\/)?main\.roc:([0-9]+):[0-9]+$/\2/p' | awk '{ print; print $1 - 1 }' | sort -un | tr '\n' ' ')
    [[ -n "${skip}" ]] && build_copy traced
fi
if (( copy_status == 0 || copy_status == 2 )); then
    features+=$'\tprograms.executed_lines'
else
    # The program then runs without line events.
    build_copy plain
    if (( copy_status != 0 && copy_status != 2 )); then
        compile roc build --no-cache build/main.roc --output=build/program
    fi
fi

# Roc writes an executable for code with errors too, so only one from a build
# with no errors is moved to where bin/run-program.sh looks for it.
mv build/program program || exit 1
printf '%s\n' "${features}" > program-features
