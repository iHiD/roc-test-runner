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
    printf '@launched\tprograms.stdout\tprograms.stdout_per_line\n' > "${INTEROP_CALLS}"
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
# With `stdout`, the copy imports program-lib/WorldsStdout.roc in place of basic-cli's Stdout,
# so each print also sends @stdout_written. No line of main.roc moves.
# $1: `stdout` or `plain`
build_copy() {
    if [[ -d build ]]; then rm -r build || exit 1; fi
    mkdir build && cp ./*.roc build/ || exit 1
    if [[ "$1" == stdout ]]; then
        cp "${base_dir}/program-lib/WorldsStdout.roc" build/ || exit 1
        sed -E -i \
            -e 's/^import pf\.Stdout as /import WorldsStdout as /' \
            -e 's/^import pf\.Stdout([[:space:]]*(#.*)?)$/import WorldsStdout as Stdout\1/' \
            build/main.roc || exit 1
    fi
    if [[ -f preprocess.awk ]]; then
        # The folder's preprocess.awk rewrites the calls in main.roc, such as Maze.move!() on line 7
        # into Maze.move_at!(7), and Stdout.line!(x) on line 9 into Stdout.line_at!(9, x).
        (cd build && awk -f ../preprocess.awk -- *.roc) || exit 1
    fi
    roc build --no-cache build/main.roc --output=build/program > /dev/null 2>&1
    copy_status=$?
}

features='programs.stdout'
build_copy stdout
if (( copy_status == 0 || copy_status == 2 )); then
    features+=$'\tprograms.stdout_per_line'
else
    # The program's prints are then left as they are, and reach the engine only as plain stdout.
    build_copy plain
    if (( copy_status != 0 && copy_status != 2 )); then
        compile roc build --no-cache build/main.roc --output=build/program
    fi
fi

# Roc writes an executable for code with errors too, so only one from a build
# with no errors is moved to where bin/run-program.sh looks for it.
mv build/program program || exit 1
printf '%s\n' "${features}" > program-features
