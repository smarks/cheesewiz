#!/bin/bash
# The gate: every check a pull request passes before it is merged. CI runs these steps.
#
#   tools/gate.sh             every step, in order
#   tools/gate.sh core mac    only the steps named
#
# Steps: project, core, iphone, ipad, mac, mac-ui
#
# After `project`, the steps do not depend on each other and may run at the same time,
# each in its own shell: every one builds in its own folder under build/.
set -euo pipefail
cd "$(dirname "$0")/.."

iphone_name="iPhone 18 Pro"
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

# run_tests <step> <destination> [xcodebuild arguments]
run_tests() {
    local step="$1" destination="$2"
    shift 2
    rm -rf "build/results/$step.xcresult"
    xcodebuild test -quiet \
        -project CheeseWiz.xcodeproj \
        -scheme CheeseWiz \
        -destination "$destination" \
        -derivedDataPath "build/DerivedData/$step" \
        -resultBundlePath "build/results/$step.xcresult" \
        "$@"
    # xcodebuild succeeds when no test matched, so the count is checked too. A skipped
    # test is a check that did not run, and fails the step.
    xcrun xcresulttool get test-results summary --path "build/results/$step.xcresult" \
        | jq --raw-output '
            "\(.result): \(.passedTests) passed, \(.failedTests) failed, \(.skippedTests) skipped",
            if .result == "Passed" and .passedTests > 0 and .skippedTests == 0 then empty
            else error("this step did not pass") end'
}

step_project() { xcodegen generate; }

step_core() { swift test --package-path CheeseWizCore; }

step_iphone() {
    local simulator
    simulator=$(simulator_id "$iphone_name")
    run_tests iphone "platform=iOS Simulator,id=$simulator"
}

step_ipad() {
    local simulator
    simulator=$(simulator_id "$ipad_name")
    run_tests ipad "platform=iOS Simulator,id=$simulator" \
        -only-testing:CheeseWizUITests/LaunchTests
}

step_mac() { run_tests mac "platform=macOS,arch=$(uname -m)" -only-testing:CheeseWizTests; }

# Driving the Mac's own interface needs Automation Mode. Where macOS wants a password for
# it, xcodebuild would wait at a dialog, so this fails at once and says why.
step_mac-ui() {
    if automationmodetool | grep --quiet "requires user authentication"; then
        echo "mac-ui did not run: this Mac asks for a password before UI tests." >&2
        echo "CI runs this step. To run it here, first run:" >&2
        echo "  sudo automationmodetool enable-automationmode-without-authentication" >&2
        return 1
    fi
    run_tests mac-ui "platform=macOS,arch=$(uname -m)" -only-testing:CheeseWizUITests
}

steps=("$@")
if [ ${#steps[@]} -eq 0 ]; then
    steps=(project core iphone ipad mac mac-ui)
fi
for step in "${steps[@]}"; do
    echo "== $step"
    "step_$step"
done
