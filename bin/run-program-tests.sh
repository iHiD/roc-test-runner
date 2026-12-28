#!/usr/bin/env bash

# Synopsis:
# Test bin/build-program.sh and bin/run-program.sh by building the programs in
# program-tests/ and running them with a stand-in for the caller on the other
# end of the two named pipes.

# Output:
# Outputs what differs from the expected calls, output and exit codes.

# Example:
# ./bin/run-program-tests.sh

exit_code=0
work_dir=$(mktemp -d)
trap 'rm -r "${work_dir}"' EXIT
runs=0

# Copies a program's folder to a place the build can write to, and builds it.
# $1: program folder
build_program() {
    program_dir="${work_dir}/$(basename "$1")"
    cp -R -L "$1" "${program_dir}"
    bin/build-program.sh "${program_dir}" > "${work_dir}/build-stdout" 2> "${work_dir}/build-stderr"
    build_exit_code=$?
}

# Runs the built program, records each line it sends, and answers each one with the given reply.
# $1: reply to each call
run_program() {
    runs=$((runs + 1))
    pipes="${work_dir}/pipes-${runs}"
    mkdir "${pipes}"
    mkfifo "${pipes}/calls" "${pipes}/replies"
    : > "${work_dir}/received"

    INTEROP_CALLS="${pipes}/calls" INTEROP_REPLIES="${pipes}/replies" \
        bin/run-program.sh "${program_dir}" > "${work_dir}/output" 2>&1 &
    program=$!

    # The library opens both pipes for each call, so the caller keeps both ends of each pipe open.
    (
        exec 3<> "${pipes}/calls" 4<> "${pipes}/replies"
        while IFS= read -r call <&3; do
            [[ "${call}" == "@tests_ended" ]] && break
            echo "${call}" >> "${work_dir}/received"
            case "${call}" in @*) continue ;; esac
            printf '%b\n' "$1" >&4
        done
    ) &
    caller=$!

    wait "${program}"
    program_exit_code=$?
    # The program's last events may still be in the pipe, so the caller reads up to this line before it stops.
    printf '@tests_ended\n' > "${pipes}/calls"
    wait "${caller}" 2> /dev/null
}

check() {
    if [[ "$2" != "$3" ]]; then
        echo "$1: expected '$3', got '$2'"
        exit_code=1
    fi
}

echo "maze: one build, then three runs of it"
build_program program-tests/maze
check "maze: build exit code" "${build_exit_code}" 0
check "maze: build output" "$(cat "${work_dir}/build-stdout" "${work_dir}/build-stderr")" ""
# The runs below would fail if they built the program again.
mv "${program_dir}/main.roc" "${program_dir}/main.roc.built"

echo "maze: comparing the calls to expected_calls.txt"
run_program 'ok\ttrue'
diff "${work_dir}/received" program-tests/maze/expected_calls.txt || exit_code=1
check "maze: exit code" "${program_exit_code}" 0
check "maze: output" "$(cat "${work_dir}/output")" "Finished"

echo "maze: a failed call stops the program"
run_program 'error\tYou walked into a wall'
check "maze, failed call: calls" "$(tr '\n\t' ', ' < "${work_dir}/received")" "@launched programs.stdout programs.stdout_per_line,move 7,"
check "maze, failed call: exit code" "${program_exit_code}" 1
check "maze, failed call: output" "$(cat "${work_dir}/output")" ""

echo "maze: a done reply ends the program"
run_program 'done'
check "maze, done: calls" "$(tr '\n\t' ', ' < "${work_dir}/received")" "@launched programs.stdout programs.stdout_per_line,move 7,"
check "maze, done: exit code" "${program_exit_code}" 0
check "maze, done: output" "$(cat "${work_dir}/output")" ""

echo "prints: each print sends its text and line, and still reaches stdout"
build_program program-tests/prints
check "prints: build exit code" "${build_exit_code}" 0
run_program 'ok'
diff "${work_dir}/received" program-tests/prints/expected_calls.txt || exit_code=1
check "prints: exit code" "${program_exit_code}" 0
check "prints: output" "$(cat "${work_dir}/output")" "$(printf 'tab\there, back\\slash é\nnamed')"

echo "does-not-compile: the compiler's error comes back from the build"
build_program program-tests/does-not-compile
check "does-not-compile: build exit code" "${build_exit_code}" 1
check "does-not-compile: build output" "$(cat "${work_dir}/build-stdout")" ""
grep -q "main.roc:6:" "${work_dir}/build-stderr" || {
    echo "does-not-compile: the build's error output has no compile error for line 6"
    cat "${work_dir}/build-stderr"
    exit_code=1
}

echo "does-not-compile: a program that wasn't built doesn't run"
run_program 'ok'
check "does-not-compile: exit code" "${program_exit_code}" 1
grep -q "Run bin/build-program.sh first" "${work_dir}/output" || {
    echo "does-not-compile: the output doesn't say that the program wasn't built"
    exit_code=1
}

exit ${exit_code}
