#!/bin/bash
# Archives main for iPhone and iPad, checks the archive, and uploads it to TestFlight.
#
#   tools/upload_testflight.sh            the whole of it
#   tools/upload_testflight.sh --check    everything except the upload
#
# It builds the commit that is main on GitHub, in a folder of its own under /tmp. From
# this checkout it takes only Config/Local.xcconfig, which names the signing team, so
# nothing else here can reach the app.
#
# The build number is main's commit count. Apple refuses a build number it has already seen
# for the same version, so a commit can be uploaded once. A main rewritten to be shorter has
# to grow past its old count, or raise its version, first.
#
# Signing is automatic, through the Apple account Xcode is signed in to. With --check too,
# Xcode may register the app id, certificates and provisioning profiles with Apple.
#
# An archive that is refused, or whose upload fails, is kept, and the script says where.
#
# Xcode's messages can name the account and the team, so they go to a file in build/,
# which git ignores, and never to the terminal.
set -euo pipefail
cd "$(dirname "$0")/.."
# This variable names a file of settings that would win over the project's.
unset XCODE_XCCONFIG_FILE

refuse() {
    echo "$1" >&2
    exit 1
}

case "$#:${1-}" in
    0:) uploads=true ;;
    1:--check) uploads=false ;;
    *) refuse "usage: tools/upload_testflight.sh [--check]" ;;
esac

[ "$(git rev-parse --is-shallow-repository)" = false ] ||
    refuse "This is a shallow clone, so the commit count is wrong."
commit=$(git ls-remote origin refs/heads/main | cut -f 1)
[ -n "$commit" ] || refuse "The remote named origin has no main to build."
git fetch --quiet --no-write-fetch-head origin "$commit"
[ "$(git branch --show-current)" != main ] || [ -z "$(git rev-list "$commit..HEAD")" ] ||
    refuse "Your main has commits that GitHub's does not, and GitHub's is what gets built.
Push them first."
build_number=$(git rev-list --count "$commit")
echo "Building main as it is on GitHub: $(git log -1 --format='%h "%s"' "$commit")"

repository=$PWD
folder=$(mktemp -d /tmp/cheesewiz-upload.XXXXXX)
keeps_folder=false
mkdir -p build
xcode_log="$repository/build/$(basename "$folder").log"
touch "$xcode_log"

# An export leaves logs that name the team and its owner in the user's temporary folder.
# They are moved to this script's folder, to go when it goes.
take_distribution_logs() {
    local logs
    sed -n 's/.*Created bundle at path "\(.*\.xcdistributionlogs\)".*/\1/p' "$xcode_log" |
        while IFS= read -r logs; do
            if [ -d "$logs" ] && ! mv "$logs" "$folder/"; then
                echo "These logs name the team and its owner, and could not be moved: $logs" >&2
            fi
        done
}
clean_up() {
    # A step that fails here must not stop the ones after it.
    set +e
    take_distribution_logs
    if "$keeps_folder"; then
        echo "The archive is kept in $folder, with any logs Xcode left from an upload." >&2
        echo "They can name the team and its owner. macOS deletes what is in /tmp after a few" \
            "days, so move the archive if you want to keep it, and delete the rest." >&2
    else
        rm -rf "$folder"
    fi
}
trap clean_up EXIT

mkdir "$folder/source"
git archive "$commit" | tar -xf - -C "$folder/source"
cd "$folder/source"
xcodegen generate --quiet

release_build=(
    -project CheeseWiz.xcodeproj -scheme CheeseWiz -configuration Release
    -destination generic/platform=iOS -derivedDataPath "$folder/DerivedData"
)
build_settings() {
    xcodebuild "${release_build[@]}" -showBuildSettings -json 2>> "$xcode_log" |
        jq --exit-status '.[] | select(.target == "CheeseWiz") | .buildSettings' \
            2>> "$xcode_log" ||
        refuse "Xcode could not read the project's settings. Its messages are in $xcode_log"
}
# setting <name> <settings>
setting() {
    jq --raw-output --arg name "$1" '.[$name] // ""' <<< "$2"
}

# Read before Local.xcconfig is there: these say what the app has to be.
main_settings=$(build_settings)
if [ -f "$repository/Config/Local.xcconfig" ]; then
    cp "$repository/Config/Local.xcconfig" Config/
fi
signed_settings=$(build_settings)
# Names only, because a value can be the team.
echo "Settings that Config/Local.xcconfig changes:" "$(
    jq --raw-output --slurp '
        . as [$main, $signed]
        | [ $main + $signed | keys[] | select($main[.] != $signed[.]) ]
        | if . == [] then "none" else join(" ") end' <<< "$main_settings $signed_settings"
)"

team=$(setting DEVELOPMENT_TEAM "$signed_settings")
[ -n "$team" ] ||
    refuse "No signing team is set. Set DEVELOPMENT_TEAM in Config/Local.xcconfig, which git
ignores; Config/Local.example.xcconfig says where to find yours."
[ "$team" != "$(sed -n 's/^DEVELOPMENT_TEAM = //p' Config/Local.example.xcconfig)" ] ||
    refuse "Config/Local.xcconfig still has the example's DEVELOPMENT_TEAM; set your own."
bundle_id=$(setting PRODUCT_BUNDLE_IDENTIFIER "$main_settings")
[ "$(setting PRODUCT_BUNDLE_IDENTIFIER "$signed_settings")" = "$bundle_id" ] ||
    refuse "Config/Local.xcconfig changes the app's bundle id, which is $bundle_id on main.
Remove its BUNDLE_ID_PREFIX line."

version=$(setting MARKETING_VERSION "$main_settings")
archive="$folder/CheeseWiz.xcarchive"
echo "Archiving $bundle_id $version ($build_number)"
xcodebuild "${release_build[@]}" -quiet \
    -archivePath "$archive" \
    -allowProvisioningUpdates CURRENT_PROJECT_VERSION="$build_number" \
    archive >> "$xcode_log" 2>&1 ||
    refuse "The archive failed. Xcode's messages are in $xcode_log"
# From here a run that stops leaves the archive behind, to be looked at.
keeps_folder=true

application="$archive/Products/Applications/CheeseWiz.app"
problem_count=0
problem() {
    echo "  WRONG: $1" >&2
    problem_count=$((problem_count + 1))
}
# expect <what> <expected> <found>
expect() {
    if [ "$2" = "$3" ]; then
        echo "  $1: $3"
    else
        problem "$1: expected \"$2\", found \"$3\""
    fi
}

echo "Checking the archive"
information=$(plutil -convert json -o - "$application/Info.plist" 2>> "$xcode_log") ||
    refuse "plutil could not read the app's Info.plist, so the archive was not checked."
# information_value <jq path>
information_value() {
    jq --raw-output "$1 | if . == null then \"nothing\" else tostring end" <<< "$information"
}
expect "bundle id" "$bundle_id" "$(information_value .CFBundleIdentifier)"
expect "name under the icon" "$(setting INFOPLIST_KEY_CFBundleDisplayName "$main_settings")" \
    "$(information_value .CFBundleDisplayName)"
expect "version" "$version" "$(information_value .CFBundleShortVersionString)"
expect "build number" "$build_number" "$(information_value .CFBundleVersion)"
expect "uses encryption Apple wants declared" false \
    "$(information_value .ITSAppUsesNonExemptEncryption)"

icon_name=$(setting ASSETCATALOG_COMPILER_APPICON_NAME "$main_settings")
for icons in CFBundleIcons CFBundleIcons~ipad; do
    expect "$icons" "$icon_name" \
        "$(information_value ".\"$icons\".CFBundlePrimaryIcon.CFBundleIconName")"
done
if assets=$(xcrun assetutil --info "$application/Assets.car" 2>> "$xcode_log"); then
    store_icons=$(jq --arg name "$icon_name" \
        'map(select(.Name == $name and .PixelWidth == 1024 and .Appearance == null))' \
        <<< "$assets")
    expect "devices with an App Store icon" "pad phone" \
        "$(jq --raw-output 'map(.Idiom) | unique | join(" ")' <<< "$store_icons")"
    # Apple refuses an alpha channel even when every pixel is opaque, and the compiled
    # catalog does not say whether there was one, so the image itself is asked.
    while IFS= read -r image; do
        expect "alpha channel in $image" no "$(
            sips -g hasAlpha "CheeseWiz/Assets.xcassets/$icon_name.appiconset/$image" \
                2>> "$xcode_log" | sed -n 's/.*hasAlpha: //p'
        )"
    done < <(jq --raw-output 'map(.RenditionName) | unique[]' <<< "$store_icons")
else
    problem "assetutil could not read the app's Assets.car, so its icon was not checked"
fi

# Apple wants an app that uses UserDefaults to say so in this file.
privacy_manifest=PrivacyInfo.xcprivacy
expect "$privacy_manifest" present \
    "$([ -f "$application/$privacy_manifest" ] && echo present || echo missing)"

read -r -a excluded_names <<< "$(setting EXCLUDED_SOURCE_FILE_NAMES "$main_settings")"
if [ ${#excluded_names[@]} -eq 0 ]; then
    echo "  files a release leaves out: not checked, EXCLUDED_SOURCE_FILE_NAMES is empty"
else
    for name in "${excluded_names[@]}"; do
        if [[ "$name" == */* ]]; then
            problem "copies of $name: not checked, because a path cannot be looked for in the app"
        else
            expect "copies of $name" 0 "$(find "$application" -name "$name" | wc -l | xargs)"
        fi
    done
fi
[ "$problem_count" -eq 0 ] || refuse "The archive is wrong, so it goes no further."

if ! "$uploads"; then
    keeps_folder=false
    echo "The archive is right. Not uploaded, because of --check."
    exit
fi

echo "Uploading"
xcodebuild -exportArchive -archivePath "$archive" \
    -exportOptionsPlist tools/ExportOptions.plist \
    -exportPath "$folder/export" -allowProvisioningUpdates >> "$xcode_log" 2>&1 ||
    refuse "The upload failed. Xcode's messages are in $xcode_log"
echo "Uploaded $bundle_id $version ($build_number)"

# Here the Organizer finds it, to make sense of crash reports from TestFlight. The time is
# in the name because an archive moved onto another of the same name would land inside it.
organizer_folder="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)"
mkdir -p "$organizer_folder"
mv "$archive" \
    "$organizer_folder/CheeseWiz $version ($build_number) $(date +%H.%M.%S).xcarchive"
keeps_folder=false
