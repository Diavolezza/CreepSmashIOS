#!/bin/bash
# Tests the game core and builds the app for the iOS simulator.
# Usage:   ./build.sh         test and build
#          ./build.sh run     also install and start in the simulator
#          ./build.sh demo    like run, but start a game with autopilot right away (for screenshots)
#          ./build.sh play    two visible simulators: you vs. autopilot over the network ("play manual": you operate both)
#          ./build.sh shot    start the app invisibly (with launch arguments), screenshot, quit
#          ./build.sh duo     two simulators play each other (autopilot), screenshots
#          ./build.sh quad    three or four simulators play one round (autopilot), screenshots
#          ./build.sh scenario  online paths played through: rematch, pause, pause limit, lost connection,
#                             a guest leaves (on simulators of its own; "scenario pause": only that one)
#          ./build.sh mac     let Xcode build and start the iPad app on this Mac ("Designed for iPad", Apple silicon)
#          ./build.sh commit  commit everything with the message in build/commit-msg.txt and push
#          ./build.sh push    push again after a failed push
#          ./build.sh script  run the one-off script build/script.sh
#          ./build.sh about   set the GitHub description from build/about.txt (needs gh)
#          ./build.sh uitest  app tests (screen snapshots, UI flows) on an iPhone and an iPad simulator;
#                             "uitest record" records the snapshots anew, "uitest snapshots" skips the UI flows
#          ./build.sh watch   waits for build requests from Claude (file build/request) and runs them;
#                             stop with Ctrl-C
set -uo pipefail
cd "$(dirname "$0")"

DERIVED=build/DerivedData
APP="$DERIVED/Build/Products/Debug-iphonesimulator/CreepSmash.app"
# Version scheme: MAJOR.M.P (build B). MAJOR = 1 since the App Store release (before: 0.M.P up to 0.4.5).
# M (minor) changes with every incompatible change: M = NetMessage.protocolVersion + MINOR_OFFSET
#   (protocol 7 = 1.0), so two devices with the same minor version always play together.
# P (patch) counts the commits within a minor version: the first commit of a minor version gets
#   the tag vMAJOR.M.0 and patch 0, every further commit one more.
# B (build) counts all commits; the earlier history (archive repository) had VERSION_OFFSET commits.
MAJOR=1
MINOR_OFFSET=-7
VERSION_OFFSET=23

# Writes the string catalog in Xcode's own form (order and layout), so Xcode does not rewrite it
# after changes made with other tools – otherwise it shows up as changed in git again and again.
normalize_strings() {
  swift tools/strings/normalize.swift CreepSmash/Localizable.xcstrings
}

build() {
  # First word = mode, the rest is passed to the app as launch arguments (e.g. "demo -map neon").
  local mode extra
  read -r mode extra <<< "${1:-}"
  if [ "$mode" = "stop" ]; then
    xcrun simctl shutdown all
    osascript -e 'tell application id "com.apple.iphonesimulator" to quit' >/dev/null 2>&1
    echo "✓ all simulators stopped"
    xcrun simctl list devices booted
    return 0
  fi
  if [ "$mode" = "commit" ]; then
    # Commit everything with the message in build/commit-msg.txt and push (runs with your git identity).
    [ -s build/commit-msg.txt ] || { echo "** build/commit-msg.txt is missing **"; return 1; }
    # Version MAJOR.M.P (build B), see MINOR_OFFSET above, written into the project before committing.
    local protocol minor patch n tag
    protocol=$(grep -E 'static let protocolVersion = [0-9]+' CreepSmashCore/Sources/CreepSmashCore/NetMessages.swift | grep -oE '[0-9]+$')
    [ -n "$protocol" ] || { echo "** protocol version not found **"; return 1; }
    minor=$(( protocol + MINOR_OFFSET ))
    tag="v$MAJOR.$minor.0"
    if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
      patch=$(( $(git rev-list --count "$tag"..HEAD) + 1 ))
    else
      patch=0                      # first commit of a new minor version
    fi
    n=$(( $(git rev-list --count HEAD) + 1 + VERSION_OFFSET ))
    sed -i '' -E "s/(MARKETING_VERSION = )[0-9.]+;/\1$MAJOR.$minor.$patch;/; s/(CURRENT_PROJECT_VERSION = )[0-9]+;/\1$n;/" CreepSmash.xcodeproj/project.pbxproj
    echo "▸ version $MAJOR.$minor.$patch (build $n, protocol $protocol)"
    normalize_strings
    git add -A && git commit -q -F build/commit-msg.txt || return 1
    if [ "$patch" = 0 ]; then
      git tag -a "$tag" -m "Version $MAJOR.$minor (protocol $protocol)" && echo "▸ tag $tag"
    fi
    git push 2>&1 && { [ "$patch" != 0 ] || git push origin "$tag" 2>&1; } && git log --oneline -3
    return $?
  fi
  if [ "$mode" = "mac" ]; then
    # The unchanged iPad app on an Apple-silicon Mac. macOS starts such an app only the way Xcode does
    # it, so Xcode is told to build and run it ("My Mac (Designed for iPad)", like ⌘R). The first time,
    # macOS asks whether Terminal may control Xcode.
    echo "▸ Xcode builds and starts the app on this Mac"
    osascript - "$PWD/CreepSmash.xcodeproj" <<'OSA'
on run argv
  tell application "Xcode"
    activate
    set ws to open POSIX file (item 1 of argv)
    repeat 120 times
      if loaded of ws then exit repeat
      delay 0.5
    end repeat
    set active scheme of ws to scheme "CreepSmash" of ws
    set macs to (run destinations of ws whose name contains "Mac")
    if (count of macs) is 0 then error "no Mac run destination – pick My Mac (Designed for iPad) in Xcode once"
    set active run destination of ws to item 1 of macs
    run ws
    return "✓ started in Xcode: " & (name of item 1 of macs)
  end tell
end run
OSA
    return $?
  fi
  if [ "$mode" = "script" ]; then
    # Runs a one-off script that Claude put into build/script.sh (build/ is not in git).
    [ -f build/script.sh ] || { echo "** build/script.sh is missing **"; return 1; }
    bash build/script.sh
    return $?
  fi
  if [ "$mode" = "push" ]; then
    # Push again (e.g. after a server error during "commit").
    git push 2>&1 && git log --oneline -3
    return $?
  fi
  if [ "$mode" = "about" ]; then
    # Set the GitHub "About" text (build/about.txt) and topics with the GitHub CLI.
    if ! command -v gh >/dev/null; then echo "** gh (GitHub CLI) is not installed: brew install gh && gh auth login **"; return 1; fi
    gh repo edit --description "$(cat build/about.txt)" \
      --add-topic ios --add-topic swift --add-topic swiftui --add-topic game --add-topic tower-defense --add-topic multiplayer \
      && gh repo view --json description,repositoryTopics
    return $?
  fi
  if [ "$mode" = "appcrash" ]; then
    local f
    f=$(ls -t ~/Library/Logs/DiagnosticReports/CreepSmash* 2>/dev/null | head -1)
    echo "▸ $f"
    [ -n "$f" ] && mkdir -p build && cp "$f" build/lastcrash.ips && head -c 200000 "$f"
    return 0
  fi
  if [ "$mode" = "crashes" ]; then
    echo "▸ crash reports of the last 3 minutes:"
    find ~/Library/Logs/DiagnosticReports -mmin -40 -type f 2>/dev/null | sed 's|.*/||'
    defaults read com.apple.CrashReporter 2>&1
    return 0
  fi
  if [ "$mode" = "findsim" ]; then
    mdfind "kMDItemCFBundleIdentifier == 'com.apple.iphonesimulator'"
    mdfind -name "Simulator.app" | head
    ls /Applications/Xcode.app/Contents/Developer/Applications/ 2>&1
    ls /Applications/Xcode.app/Contents/Applications/ 2>&1
    defaults read /Applications/Xcode.app/Contents/Info.plist CFBundleShortVersionString
    find /Applications/Xcode.app -maxdepth 6 -name "Simulator*.app" -type d 2>/dev/null
    ls /Applications /Library/Developer 2>/dev/null | grep -i -E "xcode|simul|coresim"
    return 0
  fi
  if [ "$mode" = "uitest" ]; then
    # Snapshot tests (CreepSmashTests) and UI flows (CreepSmashUITests) on two simulators of their own,
    # created when missing: the snapshots depend on the device and its iOS version, so these stay fixed.
    # Small and large iPhone run on the iPhone simulator, the iPad on the iPad simulator.
    local runtime="com.apple.CoreSimulator.SimRuntime.iOS-${UITEST_IOS:-26-5}" sim id failed=0
    local only=()
    [[ "$extra" == *snapshots* ]] && only=(-only-testing:CreepSmashTests)
    if [[ "$extra" == *record* ]]; then
      export TEST_RUNNER_SNAPSHOT_RECORD=1
      echo "▸ recording the snapshots anew"
    fi
    rm -rf build/snapshot-failures
    for sim in "CreepSmash Test iPhone:iPhone-17-Pro-Max" "CreepSmash Test iPad:iPad-Pro-13-inch-M5-12GB"; do
      local name="${sim%%:*}" type="com.apple.CoreSimulator.SimDeviceType.${sim##*:}"
      id=$(xcrun simctl list devices | grep -F "$name (" | grep -oE '[0-9A-F-]{36}' | head -1)
      if [ -z "$id" ]; then
        id=$(xcrun simctl create "$name" "$type" "$runtime") || { echo "** could not create $name **"; return 1; }
        echo "▸ created simulator $name"
      fi
      echo "▸ app tests on $name"
      local result="build/uitest-${name##* }.xcresult"
      rm -rf "$result"
      xcodebuild -project CreepSmash.xcodeproj -scheme CreepSmash -configuration Debug \
          -destination "id=$id" -derivedDataPath "$DERIVED" -resultBundlePath "$result" \
          test SWIFT_OPTIMIZATION_LEVEL=-O ${only[@]+"${only[@]}"} 2>&1 \
        | grep -E "error:|warning: .*CreepSmash(UI)?Tests/|Test [Cc]ase .*(passed|failed)|Executed [0-9]+ test|TEST (SUCCEEDED|FAILED)" \
        | grep -vE "^Test Suite|\[Account\]"
      [ "${PIPESTATUS[0]}" = 0 ] || failed=1
    done
    if [ -d build/snapshot-failures ]; then
      echo "▸ snapshot differences (reference, actual, diff): $PWD/build/snapshot-failures"
    fi
    if [ "$failed" = 0 ]; then echo "✓ app tests passed"; else echo "** APP TESTS FAILED ** (results: build/uitest-*.xcresult)"; fi
    return $failed
  fi
  if [ "$mode" = "info" ]; then
    xcrun simctl list runtimes
    xcrun simctl list devices available
    xcodebuild -version
    return 0
  fi
  echo "▸ testing the game core"
  # Optimized (release) build of the core with @testable: replays and reference games run 13 times faster.
  # One result line per test bundle (core, map pictures), plus every error and failure.
  (cd CreepSmashCore && swift test -c release -Xswiftc -enable-testing 2>&1 |
    awk '/error|failed/ { print } /\.xctest. (passed|failed)/ { bundle = $3; next } bundle && /Executed/ { print "  " bundle ": " $0; bundle = "" }')
  normalize_strings
  echo "▸ building the app for the simulator"
  # Debug (launch arguments, feature switches) but optimized: a command-line setting also reaches the
  # core package, so continuing a saved game stays fast.
  # "… netlog" (e.g. "duo netlog"): with the network log (NETLOG), copied to build/ after duo.
  local flags=()
  [[ "$extra" == *netlog* || "$mode" = scenario ]] && flags=('SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) NETLOG')
  if ! xcodebuild -project CreepSmash.xcodeproj -scheme CreepSmash \
      -configuration Debug -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath "$DERIVED" -quiet build SWIFT_OPTIMIZATION_LEVEL=-O ${flags[@]+"${flags[@]}"}; then
    echo "** BUILD FAILED **"
    return 1
  fi
  echo "✓ built: $APP"
  if [ "$mode" = "duo" ] || [ "$mode" = "play" ]; then
    # Two simulators play each other over the local network (both with autopilot),
    # then screenshots build/duo-host.png and build/duo-guest.png.
    # "duo quick" tests the quick game instead of a code; DUO_SECONDS = game duration (default 45).
    local devices a b code
    devices=$(xcrun simctl list devices available | awk -v want="${SIM_IOS:-26}" '
      /^-- iOS/ { split($3, v, "."); ios = (v[1] == want); if (ios) { n = 0; split("", d) }; next }
      /^--/     { ios = 0; next }
      ios && /iPhone/ { match($0, /[0-9A-F-]{36}/); d[++n] = substr($0, RSTART, RLENGTH) }
      END { print d[1]; print d[2] }')
    a=$(echo "$devices" | sed -n 1p); b=$(echo "$devices" | sed -n 2p)
    if [ -z "$a" ] || [ -z "$b" ]; then echo "** no two iPhone simulators with iOS ${SIM_IOS:-26} **"; return 1; fi
    xcrun simctl shutdown all >/dev/null 2>&1 || true
    local name_a name_b
    name_a=$(xcrun simctl list devices | grep "$a" | sed -E 's/ *\(.*//; s/^ *//')
    name_b=$(xcrun simctl list devices | grep "$b" | sed -E 's/ *\(.*//; s/^ *//')
    echo "▸ simulators: $name_a (host), $name_b (guest)"
    xcrun simctl boot "$a"; xcrun simctl boot "$b"
    xcrun simctl install "$a" "$APP"; xcrun simctl install "$b" "$APP"
    if [ "$mode" = "play" ]; then
      # Visible: you play on the first simulator, the second one plays against you with autopilot.
      # "play manual": both start in the menu and you operate both yourself.
      local xcode_app simulator_app
      xcode_app="$(xcode-select -p)/../.."
      for candidate in "$xcode_app/Contents/Developer/Applications/Simulator.app" "$xcode_app/Contents/Applications/DeviceHub.app"; do
        [ -d "$candidate" ] && simulator_app="$candidate"
      done
      open "$simulator_app"
      if [[ "$extra" == *manual* ]]; then
        xcrun simctl launch "$a" de.wanner-it.creepsmash.game
        xcrun simctl launch "$b" de.wanner-it.creepsmash.game
        echo "✓ Both simulators show the menu – use \"Mehrspieler\" on both"
      else
        code=$(LC_ALL=C tr -dc 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789' </dev/urandom | head -c5)
        xcrun simctl launch "$a" de.wanner-it.creepsmash.game -host "$code" -startWhen 2
        sleep 3
        # The guest is called "Autopilot", so it is obvious which simulator is yours.
        xcrun simctl launch "$b" de.wanner-it.creepsmash.game -join "$code" -autopilot -playerName Autopilot -musicEnabled NO
        echo "✓ Game $code: you play on \"$name_a\", the autopilot on \"$name_b\""
      fi
      echo "  Stop with: ./build.sh stop"
      return 0
    fi
    if [[ "$extra" == *quick* ]]; then
      xcrun simctl launch "$a" de.wanner-it.creepsmash.game -quick -autopilot -musicEnabled NO
      sleep 2
      xcrun simctl launch "$b" de.wanner-it.creepsmash.game -quick -autopilot -musicEnabled NO
    else
      code=$(LC_ALL=C tr -dc 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789' </dev/urandom | head -c5)
      echo "▸ Code $code"
      # A round with a code waits in the lobby until the host starts it: -startWhen 2 starts it when the guest is in.
      # "duo solo": the host does nothing, only the guest plays (to check whose towers end up where).
      local host_auto="-autopilot"; [[ "$extra" == *solo* ]] && host_auto=""
      xcrun simctl launch "$a" de.wanner-it.creepsmash.game -host "$code" -startWhen 2 $host_auto -musicEnabled NO
      sleep 3
      xcrun simctl launch "$b" de.wanner-it.creepsmash.game -join "$code" -autopilot -musicEnabled NO
    fi
    sleep "${DUO_SECONDS:-45}"
    xcrun simctl io "$a" screenshot build/duo-host.png >/dev/null 2>&1 && echo "✓ screenshot: build/duo-host.png"
    xcrun simctl io "$b" screenshot build/duo-guest.png >/dev/null 2>&1 && echo "✓ screenshot: build/duo-guest.png"
    if [[ "$extra" == *netlog* ]]; then
      local side sim
      for side in host guest; do
        [ "$side" = host ] && sim=$a || sim=$b
        cp "$(xcrun simctl get_app_container "$sim" de.wanner-it.creepsmash.game data)/Documents/netlog.txt" \
          "build/duo-$side-netlog.txt" 2>/dev/null && echo "✓ network log: build/duo-$side-netlog.txt"
      done
    fi
    echo "▸ crash reports of the last 2 minutes:"
    find ~/Library/Logs/DiagnosticReports -mmin -2 -type f 2>/dev/null | sed 's|.*/||' | head
    xcrun simctl terminate "$a" de.wanner-it.creepsmash.game >/dev/null 2>&1 || true
    xcrun simctl terminate "$b" de.wanner-it.creepsmash.game >/dev/null 2>&1 || true
    xcrun simctl shutdown "$a" >/dev/null 2>&1 || true
    xcrun simctl shutdown "$b" >/dev/null 2>&1 || true
    echo "✓ duo finished, simulators shut down"
    return 0
  fi
  if [ "$mode" = "scenario" ]; then
    # Online paths played through automatically, on three simulators of their own ("CreepSmash Scenario
    # 1…3", created on first use; no other simulator is started or shut down). Always with the network log.
    # "scenario" plays all; single ones: "scenario rematch pause". Screenshots and network logs:
    # build/scenario-<name>-<player>.png / …-netlog.txt; a short summary per device follows each scenario.
    #   rematch   two devices, 3 lives: Bert does not play and loses, both ask for a rematch, a new round starts
    #   pause     Bert pauses after 20 s and goes on after 8 s: pause panel, countdown, the game goes on
    #   pauseout  three devices: Cleo pauses after 15 s and does not go on – after 2 minutes Cleo is out,
    #             Anna and Bert play on
    #   lost      two devices: Bert's app is terminated after 30 s – Anna sees the lost connection (nearby:
    #             the round ends without a winner)
    #   guestquit three devices: Cleo gives up after 30 s, Anna and Bert play on
    # SCENARIO_MAP=<file.creepmap>: every round on this own map – it is put into Anna's own maps, Anna opens
    # the round with it, the guests get it with the round (and keep it under "From friends").
    local runtime="com.apple.CoreSimulator.SimRuntime.iOS-${UITEST_IOS:-26-5}"
    local devtype="com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro"
    local bundle=de.wanner-it.creepsmash.game names=(Anna Bert Cleo) sims=() i id code s list
    list=$(echo ${extra//netlog/})
    [ -n "$list" ] || list="rematch pause pauseout lost guestquit"
    for i in 1 2 3; do
      id=$(xcrun simctl list devices | grep -F "CreepSmash Scenario $i (" | grep -oE '[0-9A-F-]{36}' | head -1)
      if [ -z "$id" ]; then
        id=$(xcrun simctl create "CreepSmash Scenario $i" "$devtype" "$runtime") || { echo "** could not create a simulator **"; return 1; }
        echo "▸ created simulator CreepSmash Scenario $i"
      fi
      sims+=("$id")
    done
    local map_id="" map_file="${SCENARIO_MAP:-}"
    if [ -n "$map_file" ]; then
      map_id=$(shasum -a 256 "$map_file" | cut -c1-16)
      map_id="u:$map_id"
      echo "▸ own map $(grep -m1 '^#!name' "$map_file" | cut -c8-) ($map_id)"
    fi
    scen_log() { echo "$(xcrun simctl get_app_container "${sims[$1]}" $bundle data 2>/dev/null)/Documents/netlog.txt"; }
    # Waits until the network log of device $1 contains $2, at most $3 seconds.
    scen_wait() {
      local t=0
      while [ $t -lt "$3" ]; do grep -q -- "$2" "$(scen_log "$1")" 2>/dev/null && return 0; sleep 2; t=$((t + 2)); done
      echo "  ✗ ${names[$1]}: \"$2\" not within $3 s"; return 1
    }
    scen_shot() {
      xcrun simctl io "${sims[$2]}" screenshot "build/scenario-$1-${names[$2]}.png" >/dev/null 2>&1 \
        && echo "  ✓ screenshot build/scenario-$1-${names[$2]}.png"
    }
    # Boots the first $1 simulators and installs the app afresh (empty network log, no records).
    scen_start() {
      for ((i = 0; i < $1; i++)); do
        xcrun simctl boot "${sims[$i]}" >/dev/null 2>&1
        # Installing before the simulator has finished booting can fail silently.
        xcrun simctl bootstatus "${sims[$i]}" -b >/dev/null 2>&1
        xcrun simctl uninstall "${sims[$i]}" $bundle >/dev/null 2>&1
        xcrun simctl install "${sims[$i]}" "$APP"
      done
      if [ -n "$map_file" ]; then
        local own="$(xcrun simctl get_app_container "${sims[0]}" $bundle data)/Library/Application Support/CustomMaps/own"
        mkdir -p "$own" && cp "$map_file" "$own/${map_id/:/-}.creepmap"
      fi
      code=$(LC_ALL=C tr -dc 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789' </dev/urandom | head -c5)
    }
    scen_launch() {
      local d=$1; shift
      if [ "$d" = 0 ] && [ -n "$map_id" ]; then set -- "$@" -map "$map_id"; fi
      xcrun simctl launch "${sims[$d]}" $bundle -playerName "${names[$d]}" -musicEnabled NO "$@" >/dev/null
    }
    # Copies the network logs, ends the apps and prints per device: rounds, longest wait, desyncs, events.
    scen_end() {
      local f
      # First all logs, then end the apps: otherwise the last ones log the end of the first ones.
      for ((i = 0; i < $2; i++)); do
        cp "$(scen_log $i)" "build/scenario-$1-${names[$i]}-netlog.txt" 2>/dev/null || : > "build/scenario-$1-${names[$i]}-netlog.txt"
      done
      for ((i = 0; i < $2; i++)); do xcrun simctl terminate "${sims[$i]}" $bundle >/dev/null 2>&1; done
      for ((i = 0; i < $2; i++)); do
        f="build/scenario-$1-${names[$i]}-netlog.txt"
        echo "  ${names[$i]}: $(grep -c 'game start' "$f") round(s), last tick $(grep -oE '^.*tick [0-9]+ waited' "$f" | tail -1 | grep -oE 'tick [0-9]+' | grep -oE '[0-9]+'),"\
" longest wait $(grep -oE 'waited [0-9]+' "$f" | awk '$2 > m { m = $2 } END { print m + 0 }') ms per second, desyncs $(grep -c 'desync' "$f")"
        grep -E "game start|status|event|rematch|paused by|pause over|connection check|scenario:|net: " "$f" | sed -E 's/^/      /' | head -14
        if [ -n "$map_id" ] && [ "$i" -gt 0 ]; then
          [ -f "$(xcrun simctl get_app_container "${sims[$i]}" $bundle data)/Library/Application Support/CustomMaps/friends/${map_id/:/-}.creepmap" ] \
            && echo "      map kept under From friends" || echo "      ✗ map not kept"
        fi
      done
    }
    for s in $list; do
      echo "▸ scenario $s"
      case "$s" in
        rematch)
          scen_start 2
          scen_launch 0 -host "$code" -startWhen 2 -startLives 3 -autopilot -rematch
          sleep 3
          scen_launch 1 -join "$code" -rematch
          if scen_wait 1 "scenario: round over" 420; then
            sleep 1; scen_shot rematch-end 0; scen_shot rematch-end 1
            scen_wait 0 "rematch:" 60; scen_wait 1 "rematch:" 60
            sleep 10
            scen_shot rematch-new 0; scen_shot rematch-new 1
          fi
          scen_end rematch 2 ;;
        pause)
          scen_start 2
          scen_launch 0 -host "$code" -startWhen 2 -autopilot
          sleep 3
          scen_launch 1 -join "$code" -autopilot -pauseAfter 20 -resumeAfter 8
          if scen_wait 1 "game start" 60; then
            scen_wait 0 "paused by" 40
            sleep 1; scen_shot pause-paused 0; scen_shot pause-paused 1
            # Bert goes on 8 s after the pause: then the countdown runs for three seconds on both devices.
            sleep 5; scen_shot pause-countdown 0; scen_shot pause-countdown 1
            scen_wait 0 "pause over" 20
            sleep 10; scen_shot pause-after 0; scen_shot pause-after 1
          fi
          scen_end pause 2 ;;
        pauseout)
          scen_start 3
          scen_launch 0 -host "$code" -startWhen 3 -autopilot
          sleep 3; scen_launch 1 -join "$code" -autopilot
          sleep 2; scen_launch 2 -join "$code" -autopilot -pauseAfter 15
          if scen_wait 2 "game start" 60; then
            sleep 30; scen_shot pauseout-paused 0; scen_shot pauseout-paused 2
            scen_wait 0 "pauseExpired" 150
            sleep 8; scen_shot pauseout-out 0; scen_shot pauseout-out 1; scen_shot pauseout-out 2
            sleep 15; scen_shot pauseout-later 0
          fi
          scen_end pauseout 3 ;;
        lost)
          scen_start 2
          scen_launch 0 -host "$code" -startWhen 2 -autopilot
          sleep 3
          scen_launch 1 -join "$code" -autopilot
          if scen_wait 1 "game start" 60; then
            sleep 30
            xcrun simctl terminate "${sims[1]}" $bundle >/dev/null 2>&1 && echo "  ▸ Bert's app terminated"
            sleep 3; scen_shot lost-3s 0
            # Nearby rounds end without a winner; Game Center rounds first check whether the device is online.
            scen_wait 0 "status connectionLost" 60
            sleep 3; scen_shot lost-after 0
          fi
          scen_end lost 2 ;;
        guestquit)
          scen_start 3
          scen_launch 0 -host "$code" -startWhen 3 -autopilot
          sleep 3; scen_launch 1 -join "$code" -autopilot
          sleep 2; scen_launch 2 -join "$code" -autopilot -quitAfter 30
          if scen_wait 2 "game start" 60; then
            sleep 40; scen_shot guestquit 0; scen_shot guestquit 1; scen_shot guestquit 2
            sleep 15; scen_shot guestquit-later 0
          fi
          scen_end guestquit 3 ;;
        *) echo "** unknown scenario $s **" ;;
      esac
    done
    echo "▸ crash reports of the last 10 minutes:"
    find ~/Library/Logs/DiagnosticReports -mmin -10 -type f -name "CreepSmash*" 2>/dev/null | sed 's|.*/||' | head
    for id in "${sims[@]}"; do xcrun simctl shutdown "$id" >/dev/null 2>&1; done
    echo "✓ scenarios finished, the scenario simulators shut down"
    return 0
  fi
  if [ "$mode" = "quad" ]; then
    # Several simulators play one round over the local network (all with autopilot), then screenshots
    # build/quad-<n>.png. "quad 3": three people (default four); "quad 3 cpu": the free seat gets a
    # computer; "quad lobby": screenshots of the lobby before the start instead (host and first guest);
    # "quad hostquit": the host leaves after 25 s, another device takes over.
    # QUAD_SECONDS = game duration (default 45).
    local people=4 cpu="" lobby="" quit="" code i
    if [[ "$extra" =~ ([234]) ]]; then people="${BASH_REMATCH[1]}"; fi
    if [[ "$extra" == *cpu* ]]; then cpu="-cpu normal"; fi
    if [[ "$extra" == *lobby* ]]; then lobby=1; fi
    if [[ "$extra" == *hostquit* ]]; then quit="-quitAfter 25"; fi
    # iPhones first, then iPads (newest iOS with major number $SIM_IOS, default 26).
    local sims=()
    while read -r id; do [ -n "$id" ] && sims+=("$id"); done < <(xcrun simctl list devices available | awk -v want="${SIM_IOS:-26}" '
      /^-- iOS/ { split($3, v, "."); ios = (v[1] == want); next }
      /^--/     { ios = 0; next }
      ios && /iPhone/ { match($0, /[0-9A-F-]{36}/); phones = phones substr($0, RSTART, RLENGTH) "\n" }
      ios && /iPad/   { match($0, /[0-9A-F-]{36}/); pads = pads substr($0, RSTART, RLENGTH) "\n" }
      END { printf "%s%s", phones, pads }' | head -n "$people")
    if [ "${#sims[@]}" -lt "$people" ]; then echo "** only ${#sims[@]} simulators with iOS ${SIM_IOS:-26} **"; return 1; fi
    xcrun simctl shutdown all >/dev/null 2>&1 || true
    for id in "${sims[@]}"; do
      echo "▸ simulator $(xcrun simctl list devices | grep "$id" | sed -E 's/ *\(.*//; s/^ *//')"
      xcrun simctl boot "$id"; xcrun simctl install "$id" "$APP"
    done
    local names=(Anna Bert Cleo Dora)
    code=$(LC_ALL=C tr -dc 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789' </dev/urandom | head -c5)
    echo "▸ Code $code, $people people${cpu:+ and a computer}"
    if [ -n "$lobby" ]; then
      xcrun simctl launch "${sims[0]}" de.wanner-it.creepsmash.game -host "$code" -multiplayer -playerName Anna -musicEnabled NO
      sleep 4
      for ((i = 1; i < people; i++)); do
        xcrun simctl launch "${sims[$i]}" de.wanner-it.creepsmash.game -join "$code" -multiplayer -playerName "${names[$i]}" -musicEnabled NO
        sleep 2
      done
      sleep "${QUAD_SECONDS:-12}"
      xcrun simctl io "${sims[0]}" screenshot build/quad-lobby-host.png >/dev/null 2>&1 && echo "✓ screenshot: build/quad-lobby-host.png"
      xcrun simctl io "${sims[1]}" screenshot build/quad-lobby-guest.png >/dev/null 2>&1 && echo "✓ screenshot: build/quad-lobby-guest.png"
    else
      # shellcheck disable=SC2086
      xcrun simctl launch "${sims[0]}" de.wanner-it.creepsmash.game -host "$code" -startWhen "$people" $cpu $quit -autopilot -playerName Anna -musicEnabled NO
      sleep 4
      for ((i = 1; i < people; i++)); do
        xcrun simctl launch "${sims[$i]}" de.wanner-it.creepsmash.game -join "$code" -autopilot -playerName "${names[$i]}" -musicEnabled NO
        sleep 2
      done
      sleep "${QUAD_SECONDS:-45}"
      for ((i = 0; i < people; i++)); do
        xcrun simctl io "${sims[$i]}" screenshot "build/quad-$((i + 1)).png" >/dev/null 2>&1 && echo "✓ screenshot: build/quad-$((i + 1)).png"
      done
    fi
    echo "▸ crash reports of the last 2 minutes:"
    find ~/Library/Logs/DiagnosticReports -mmin -2 -type f 2>/dev/null | sed 's|.*/||' | head
    for id in "${sims[@]}"; do
      xcrun simctl terminate "$id" de.wanner-it.creepsmash.game >/dev/null 2>&1 || true
      xcrun simctl shutdown "$id" >/dev/null 2>&1 || true
    done
    echo "✓ quad finished, simulators shut down"
    return 0
  fi
  if [ "$mode" = "run" ] || [ "$mode" = "demo" ] || [ "$mode" = "shot" ]; then
    # Simulator: first iPhone of the newest iOS version with major number $SIM_IOS (default 26).
    # Under iOS 17.2 and 27.0 system services keep crashing in the simulator (error dialogs every few seconds).
    local device
    # "--ipad" among the extra words: use an iPad simulator instead of an iPhone.
    local kind="iPhone"
    # "--ipad-air": the smaller iPad Air 11-inch (narrowest iPad screen in portrait).
    if [[ " $extra " == *" --ipad-air "* ]]; then kind="iPad Air 11"; extra="${extra//--ipad-air/}"; fi
    if [[ " $extra " == *" --ipad "* ]]; then kind="iPad"; extra="${extra//--ipad/}"; fi
    device=$(xcrun simctl list devices available | awk -v want="${SIM_IOS:-26}" -v kind="$kind" '
      /^-- iOS/ { split($3, v, "."); ios = (v[1] == want); found = ""; next }
      /^--/     { ios = 0; next }
      ios && $0 ~ kind && found == "" { match($0, /[0-9A-F-]{36}/); found = substr($0, RSTART, RLENGTH); last = found }
      END { print last }')
    if ! xcrun simctl list devices booted | grep -q "$device"; then
      xcrun simctl shutdown all >/dev/null 2>&1 || true
      echo "▸ booting simulator $(xcrun simctl list devices | grep "$device" | sed -E 's/ *\(.*//; s/^ *//') ($device)"
      xcrun simctl boot "$device"
    fi
    # Open the simulator window or bring it to the front (a booted simulator otherwise runs invisibly).
    # Simulator window: "Simulator.app" up to Xcode 26, "DeviceHub.app" from Xcode 27
    local simulator_app xcode_app
    xcode_app="$(xcode-select -p)/../.."
    for candidate in "$xcode_app/Contents/Developer/Applications/Simulator.app" "$xcode_app/Contents/Applications/DeviceHub.app"; do
      [ -d "$candidate" ] && simulator_app="$candidate"
    done
    [ "$mode" = "run" ] && open "$simulator_app" --args -CurrentDeviceUDID "$device"
    xcrun simctl install "$device" "$APP"
    xcrun simctl terminate "$device" de.wanner-it.creepsmash.game >/dev/null 2>&1 || true
    if [ "$mode" = "demo" ]; then
      xcrun simctl launch "$device" de.wanner-it.creepsmash.game -demo -musicEnabled NO $extra
      sleep 20
      echo "▸ crash reports of the last 2 minutes:"
      find ~/Library/Logs/DiagnosticReports -mmin -2 -type f 2>/dev/null | sed 's|.*/||' | head
    elif [ "$mode" = "shot" ]; then
      # Screenshots and tests run without background music.
      xcrun simctl launch "$device" de.wanner-it.creepsmash.game -musicEnabled NO $extra
      sleep 6
    else
      xcrun simctl launch "$device" de.wanner-it.creepsmash.game $extra
      sleep 4
    fi
    xcrun simctl io "$device" screenshot build/screenshot.png >/dev/null 2>&1 && echo "✓ screenshot: build/screenshot.png"
    if [ "$mode" = "demo" ] || [ "$mode" = "shot" ]; then
      # The demo game keeps playing itself with autopilot (with sound) – quit after the screenshot
      # and shut down the simulator so nothing keeps running in the background.
      xcrun simctl terminate "$device" de.wanner-it.creepsmash.game >/dev/null 2>&1 || true
      xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
      echo "✓ finished, simulator shut down"
      return 0
    fi
    # Bring the simulator window to the front
    [ "$mode" = "run" ] && open "$simulator_app"
    echo "✓ running in the simulator"
  fi
}

if [ "${1:-}" = "watch" ]; then
  mkdir -p build
  echo "Waiting for build requests (build/request). Stop with Ctrl-C."
  while true; do
    if [ -f build/request ]; then
      mode=$(cat build/request)
      rm -f build/request
      echo "$(date '+%H:%M:%S') build request ($mode)"
      # Call the script anew each time so changes to build.sh take effect immediately.
      "./build.sh" "$mode" > build.log 2>&1
      echo "done $(date '+%s')" >> build.log
      tail -2 build.log
    fi
    sleep 2
  done
elif [ -t 1 ]; then
  build "$*" 2>&1 | tee build.log
else
  build "$*"
fi
