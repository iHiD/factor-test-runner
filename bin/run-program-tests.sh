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

# Copies a program's folder to a place the build can write to, and builds it.
# $1: program folder
build_program() {
    rm -rf "${work_dir}/program"
    cp -r "$1" "${work_dir}/program"
    INTEROP_CALLS="${work_dir}/build-events" \
        bin/build-program.sh "${work_dir}/program" > "${work_dir}/build-stdout" 2> "${work_dir}/build-output"
    build_exit_code=$?
}

# Runs the built program, records each call as name:line, and answers each one.
# The program can move twice, and the test chooses the reply to turn_left.
# $1: reply to turn_left
run_program() {
    rm -f "${work_dir}/calls" "${work_dir}/replies"
    mkfifo "${work_dir}/calls" "${work_dir}/replies"
    : > "${work_dir}/received"

    INTEROP_CALLS="${work_dir}/calls" INTEROP_REPLIES="${work_dir}/replies" \
        bin/run-program.sh "${work_dir}/program" > "${work_dir}/output" 2> "${work_dir}/error-output" &
    program=$!

    # A program that never opens the pipes would leave these opens waiting, so they run in the background.
    (
        exec 3< "${work_dir}/calls" 4> "${work_dir}/replies"
        moves=0
        while IFS=$'\t' read -r name line <&3; do
            echo "${name}:${line}" >> "${work_dir}/received"
            case "${name}" in @*) continue ;; esac
            case "${name}" in
                can_move)
                    if [[ "${moves}" -lt 2 ]]; then printf 'ok\ttrue\n' >&4; else printf 'ok\tfalse\n' >&4; fi
                    ;;
                move)
                    moves=$((moves + 1))
                    printf 'ok\n' >&4
                    ;;
                turn_left) printf '%b\n' "$1" >&4 ;;
                *) printf 'ok\n' >&4 ;;
            esac
        done
    ) &
    caller=$!

    wait "${program}"
    program_exit_code=$?
    # The program sends its last events as it exits, so the caller gets a moment to read them.
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        kill -0 "${caller}" 2> /dev/null || break
        sleep 0.1
    done
    kill "${caller}" 2> /dev/null
    wait "${caller}" 2> /dev/null
    received=$(tr '\n' ' ' < "${work_dir}/received")
    output=$(tr '\n' ' ' < "${work_dir}/output")
}

check() {
    if [[ "$2" != "$3" ]]; then
        echo "$1: expected '$3', got '$2'"
        exit_code=1
    fi
}

# $1: test name
# $2: text the build's output must contain
check_build_output() {
    if ! grep -q -F -- "$2" "${work_dir}/build-output"; then
        echo "$1: the build's output has no '$2'"
        cat "${work_dir}/build-output"
        exit_code=1
    fi
}

launched="$(printf '@launched:tests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\tprograms.stdout_per_line\tprograms.structured_errors')"
expected_calls="${launched} program_started:0 @line_started:9 $(printf '@stdout_written:9\tStarting\\n') @line_started:10 @line_started:7 @line_started:6 can_move:6 @line_started:7 move:7 @line_started:6 can_move:6 @line_started:7 move:7 @line_started:6 can_move:6 @line_started:11 turn_left:11 "

echo "maze: one build, then three runs of it"
build_program program-tests/maze
check "maze: build exit code" "${build_exit_code}" 0
check "maze: build output" "$(cat "${work_dir}/build-stdout")" ""
check "maze: build error output" "$(cat "${work_dir}/build-output")" ""
# The runs below would fail if they needed the code, because only the built image is left.
rm -r "${work_dir}/program/main.factor" "${work_dir}/program/maze" "${work_dir}/program/interop"

run_program 'ok'
check "maze, ok: calls" "${received}" "${expected_calls}@line_started:12 $(printf '@stdout_written:12\tFinished\\n') "
check "maze, ok: output" "${output}" ""
check "maze, ok: exit code" "${program_exit_code}" 0

run_program 'done'
check "maze, done: calls" "${received}" "${expected_calls}"
check "maze, done: output" "${output}" ""
check "maze, done: exit code" "${program_exit_code}" 0

run_program 'error\tYou walked into a wall'
check "maze, error: calls" "${received}" "${expected_calls}"
check "maze, error: output" "${output}" ""
check "maze, error: exit code" "${program_exit_code}" 1

echo "lines: words, locals, loops, recursion and quotations used as data"
build_program program-tests/lines
check "lines: build exit code" "${build_exit_code}" 0
run_program 'ok'
check "lines: exit code" "${program_exit_code}" 0
check "lines: output" "${output}" ""
# The features in @launched are checked by the maze test, and prints by the prints test.
grep -v '^@launched\|^@stdout_written' "${work_dir}/received" | diff - program-tests/lines/expected_calls.txt || exit_code=1

echo "prints: each print comes with the line that printed it"
build_program program-tests/prints
check "prints: build exit code" "${build_exit_code}" 0
run_program 'ok'
check "prints: output" "${output}" ""
grep -v '^@launched' "${work_dir}/received" | diff - program-tests/prints/expected_calls.txt || exit_code=1

echo "lines: the tracer stops after 10,000 lines, and the program goes on"
build_program program-tests/line-limit
run_program 'ok'
check "line-limit: lines" "$(grep -c '^@line_started' "${work_dir}/received")" 10000
check "line-limit: end" "$(tail -n 2 "${work_dir}/received" | tr '\n' ' ')" "@lines_stopped:6 move:8 "

echo "untraced: a build that fails only with the tracer's markers runs untraced"
build_program program-tests/untraced
check "untraced: build exit code" "${build_exit_code}" 0
run_program 'ok'
check "untraced: calls" "${received}" "$(printf '@launched:tests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.structured_errors') program_started:0 move:6 "

# $1: test name
# $2: the error event the build must send, with its fields joined by commas
check_build_error() {
    check "$1: error event" "$(grep '^@error_raised' "${work_dir}/build-events" | tr '\t' ',')" "$2"
}

echo "no-vocabulary: a file with no IN: is traced too"
build_program program-tests/no-vocabulary
check "no-vocabulary: build exit code" "${build_exit_code}" 0
check "no-vocabulary: untraced" "$([[ -f "${work_dir}/program/program.untraced" ]] && echo yes || echo no)" no
run_program 'ok'
check "no-vocabulary: calls" "${received}" "${launched} program_started:0 @line_started:3 move:3 @line_started:4 move:4 "

echo "unknown-word: the build fails and names the line"
build_program program-tests/unknown-word
check "unknown-word: build exit code" "${build_exit_code}" 1
check_build_output "unknown-word" "5: no-such-word"
check_build_error "unknown-word" "@error_raised,compile,5,no-word-error,No word named 'no-such-word' found in current vocabulary search path,file,main.factor,start_column,1,raw,main.factor\n\n5: no-such-word\n               ^\nNo word named 'no-such-word' found in current vocabulary search path"

echo "syntax-error: the build fails at the token the parser didn't expect"
build_program program-tests/syntax-error
check "syntax-error: build exit code" "${build_exit_code}" 1
check_build_error "syntax-error" "@error_raised,syntax,6,unexpected,Expected ] but got ;,file,main.factor,start_column,1,raw,main.factor\n\n5:     [ \"a\" print\n6: ;\n    ^\nExpected ] but got ;"

echo "unknown-word: a run of a program that was never built"
run_program 'ok'
check "unknown-word: run exit code" "${program_exit_code}" 1
check "unknown-word: calls" "${received}" ""

echo "wrong-stack-effect: the build fails and names the line"
build_program program-tests/wrong-stack-effect
check "wrong-stack-effect: build exit code" "${build_exit_code}" 1
check_build_output "wrong-stack-effect" "main.factor: 4"
check_build_error "wrong-stack-effect" "@error_raised,compile,4,effect-error,Stack effect declaration is wrong\ninferred ( -- x )\ndeclared ( -- ),file,main.factor,raw,main.factor: 4\n\nAsset: one\n\nStack effect declaration is wrong\ninferred ( -- x )\ndeclared ( -- )"

echo "runtime-error: the error comes with its line, type and frames"
build_program program-tests/runtime-error
run_program 'ok'
check "runtime-error: exit code" "${program_exit_code}" 1
check "runtime-error: output" "${output}" ""
check "runtime-error: events" "$(grep '^@error\|^@stdout' "${work_dir}/received" | tr '\n\t' ' ,')" "@stdout_written:9,x\\n @error_raised:runtime,6,divide-by-zero-error,Division by zero @error_frame_added:6,main.factor,half @error_frame_added:10,main.factor,go "

if [[ ${exit_code} -eq 0 ]]; then
    echo "run-program tests passed"
fi

exit ${exit_code}
