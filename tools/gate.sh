#!/bin/bash
# The gate: every check a pull request passes before it is merged. CI runs these steps.
#
#   tools/gate.sh             every step, in order
#   tools/gate.sh core mac    only the steps named
#
# Steps: project, core, iphone, ipad, mac, mac-ui
#
# iphone and mac-ui can be run in parts, on as many machines: iphone-1-of-3 is the first
# third of the UI test classes, and the unit tests with it.
#
# After `project`, the steps do not depend on each other and may run at the same time,
# each in its own shell: every one builds in its own folder under build/. When another
# checkout is testing on the same simulator, a step waits for it to finish.
set -euo pipefail
cd "$(dirname "$0")/.."

# Both come with Xcode 26 and with Xcode 27.
iphone_name="iPhone 17"
ipad_name="iPad Pro 13-inch (M5)"

# The id of the simulator with this name on the newest iOS installed.
simulator_id() {
    xcrun simctl list devices available --json | jq --exit-status --raw-output --arg name "$1" '
        [ .devices | to_entries[]
          | { version: (.key | capture("SimRuntime\\.iOS-(?<major>[0-9]+)-(?<minor>[0-9]+)")
                        | [.major, .minor] | map(tonumber)),
              device: .value[] }
          | select(.device.name == $name) ]
        | max_by(.version).device.udid // error("no simulator named \($name)")'
}

# hold_simulator <simulator name> <simulator id>
#
# Keeps other runs off the simulator until this step ends. The lock belongs to descriptor 9,
# which everything the step starts inherits, so it is released when the last of them has
# ended, however that came about.
hold_simulator() {
    local status is_waiting=false held_by_another=75
    exec 9> "/tmp/cheesewiz-simulator-$2.lock"
    while true; do
        status=0
        lockf -s -t 0 9 || status=$?
        [ "$status" -ne 0 ] || return 0
        [ "$status" -eq "$held_by_another" ] || return "$status"
        if ! "$is_waiting"; then
            echo "Waiting for another run to finish with the simulator \"$1\""
            is_waiting=true
        fi
        # lockf can wait by itself, but given a descriptor it keeps a processor busy.
        sleep 2
    done
}

# ui_tests_of_part <part> <parts>
#
# The -only-testing arguments for one part of the UI test classes, one on a line. The
# class with the most tests goes first, each to the part with the fewest so far. The classes
# are read from the sources, so a new one is in a part without being listed anywhere.
ui_tests_of_part() {
    awk '
        /^ *(final )?class [A-Za-z0-9_]+: BookTestCase/ {
            class = $1 == "final" ? $3 : $2
            sub(":", "", class)
        }
        /^ *func test/ { tests[class]++ }
        END { for (class in tests) print class, tests[class] }' CheeseWizUITests/*.swift \
        | sort -k2,2nr -k1,1 \
        | awk -v part="$1" -v parts="$2" '
            {
                least = 1
                for (other = 2; other <= parts; other++) if (tests[other] < tests[least]) least = other
                tests[least] += $2
                if (least == part) { print "-only-testing:CheeseWizUITests/" $1; found = 1 }
            }
            END { if (!found) exit 1 }'
}

# run_simulator_tests <step> <simulator name> [xcodebuild arguments]
#
# Waits for the simulator to finish starting, because a launch attempted before that can
# time out. A simulator that was off is turned off again.
run_simulator_tests() {
    local step="$1" simulator was_booted
    simulator=$(simulator_id "$2")
    hold_simulator "$2" "$simulator"
    shift 2
    was_booted=$(xcrun simctl list devices booted | grep --count "$simulator" || true)
    if [ "$was_booted" -eq 0 ]; then
        trap 'xcrun simctl shutdown '"$simulator" EXIT
    fi
    xcrun simctl bootstatus "$simulator" -b > /dev/null
    # A simulator that has seen a hardware keyboard folds the one on the screen away, and
    # typing then has the whole screen.
    xcrun simctl spawn "$simulator" defaults write com.apple.keyboard.preferences \
        AutomaticMinimizationEnabled -bool false
    # At the first tap on a key, a new iPhone's keyboard is covered by a word on sliding
    # from key to key, until someone presses Continue.
    xcrun simctl spawn "$simulator" defaults write com.apple.keyboard.preferences \
        DidShowContinuousPathIntroduction -bool true
    run_tests "$step" "platform=iOS Simulator,id=$simulator" "$@"
}

# run_tests <step> <destination> [xcodebuild arguments]
run_tests() {
    local step="$1" destination="$2" results="build/results/$1.xcresult" old_results
    local exit_code=0
    shift 2
    # xcodebuild does not write over an old result. macOS empties /tmp by itself.
    if [ -e "$results" ]; then
        old_results=$(mktemp -d /tmp/cheesewiz-results.XXXXXX)
        mv "$results" "$old_results/"
    fi
    # A test that stands still fails after seven minutes. The longest takes a minute and a
    # half on a busy Mac.
    # Of the many lines it writes, those that say what is wrong and how long a test took:
    # GitHub keeps no more than the log of a job that runs out of time. A test of Swift
    # Testing is written when it starts, too: one that stands still has no other line.
    xcodebuild test \
        -project CheeseWiz.xcodeproj \
        -scheme CheeseWiz \
        -destination "$destination" \
        -derivedDataPath "build/DerivedData/$step" \
        -resultBundlePath "$results" \
        -test-timeouts-enabled YES \
        -default-test-execution-time-allowance 420 \
        "$@" 2>&1 \
        | { grep --line-buffered -E \
            "^Test Case .*(passed|failed)|^On screen: |^[^ ]+ Test .*(started\.|(passed|failed) after)|: (error|warning): |^(xcodebuild: )?error: |^\*\* " || true; } \
        || exit_code=$?
    # xcodebuild succeeds when no test matched, so the count is checked too. A skipped
    # test is a check that did not run, and fails the step.
    xcrun xcresulttool get test-results summary --path "$results" \
        | jq --raw-output '
            (.testFailures[]? | "Failed: \(.testIdentifierString // .testName): \(.failureText)"),
            "\(.result): \(.passedTests) passed, \(.failedTests) failed, \(.skippedTests) skipped",
            if .result == "Passed" and .passedTests > 0 and .skippedTests == 0 then empty
            else error("this step did not pass") end'
    return "$exit_code"
}

step_project() { xcodegen generate; }

step_core() {
    swift test --package-path CheeseWizCore
    # Nothing else builds the script that draws the app icon.
    swift build --package-path tools/icon
}

# step_iphone [<part> <parts>]
step_iphone() {
    local only=""
    if [ $# -eq 2 ]; then
        only=$(ui_tests_of_part "$@")
        if [ "$1" -eq 1 ]; then only="$only -only-testing:CheeseWizTests"; fi
    fi
    # Class names have no spaces: one argument for each word.
    # shellcheck disable=SC2086
    run_simulator_tests iphone "$iphone_name" $only
}

step_ipad() {
    run_simulator_tests ipad "$ipad_name" \
        -only-testing:CheeseWizUITests/LaunchTests \
        -only-testing:CheeseWizUITests/HomeUITests \
        -only-testing:CheeseWizUITests/MapUITests \
        -only-testing:CheeseWizUITests/PickerAndTagsTests/testReturnTakesTheRowTheArrowsHaveReached
}

step_mac() {
    # Turns the display on and keeps it on until the step ends. While it is off, windows are
    # not drawn, and tests that wait for one stand still.
    caffeinate -d -u &
    trap 'kill '"$!" EXIT
    run_tests mac "platform=macOS,arch=$(uname -m)" -only-testing:CheeseWizTests
}

# Driving the Mac's own interface needs Automation Mode. Where macOS wants a password for
# it, xcodebuild would wait at a dialog, so this fails at once and says why.
#
# step_mac-ui [<part> <parts>]
step_mac-ui() {
    local only=-only-testing:CheeseWizUITests
    if automationmodetool | grep --quiet "requires user authentication"; then
        echo "mac-ui did not run: this Mac asks for a password before UI tests." >&2
        echo "CI runs this step. To run it here, first run:" >&2
        echo "  sudo automationmodetool enable-automationmode-without-authentication" >&2
        return 1
    fi
    if [ $# -eq 2 ]; then only=$(ui_tests_of_part "$@"); fi
    # shellcheck disable=SC2086
    run_tests mac-ui "platform=macOS,arch=$(uname -m)" $only
}

steps=("$@")
if [ ${#steps[@]} -eq 0 ]; then
    steps=(project core iphone ipad mac mac-ui)
fi
for step in "${steps[@]}"; do
    echo "== $step"
    # In a shell of its own, so that a step's cleanup runs when the step ends.
    if [[ "$step" =~ ^(iphone|mac-ui)-([1-9])-of-([1-9])$ ]]; then
        ("step_${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}")
    else
        ("step_$step")
    fi
done
