#!/bin/bash
# Energy comparison of two versions on the Mac, in the iOS Simulator (no iPhone needed). Usage (repository root):
#   bash tools/energy/mac.sh OLD NEW [runs]      OLD, NEW: commits or branches that contain EnergyRunTests
#   bash tools/energy/mac.sh OLD OLD             the same version twice: shows the noise of the method
# Builds both with -O and the condition ENERGY and runs them alternately (default 10 runs each). A run plays four
# scenes of 30 s: duel (1 computer), four (3 computers), result (after the end of a game), tour (menu, tour open).
# Raw values: build/energy-mac/<old>-<new>/raw.csv; then median and spread per scene (tools/energy/mac_report.py).
# Leave the Mac alone meanwhile. The numbers are the work of the app process, not the battery use of a phone.
set -euo pipefail
cd "$(dirname "$0")/../.."
[ $# -ge 2 ] || { sed -n '2,9p' "$0"; exit 1; }
OLD=$(git rev-parse --short "$1^{commit}"); NEW=$(git rev-parse --short "$2^{commit}"); RUNS=${3:-10}
WORK="$PWD/build/energy-mac"; OUT="$WORK/$OLD-$NEW"
mkdir -p "$OUT"; rm -f "$OUT"/*.csv

# A simulator of its own, so its state does not depend on other tests.
NAME="CreepSmash Energy"
RUNTIME="com.apple.CoreSimulator.SimRuntime.iOS-${UITEST_IOS:-26-5}"
SIM=$(xcrun simctl list devices | grep -F "$NAME (" | grep -oE '[0-9A-F-]{36}' | head -1 || true)
[ -n "$SIM" ] || SIM=$(xcrun simctl create "$NAME" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro "$RUNTIME")
xcrun simctl bootstatus "$SIM" -b >/dev/null

build() {  # commit: builds it once, from a copy of its sources
  local dir="$WORK/$1"
  [ -f "$dir/run.xctestrun" ] && return
  echo "▸ building $1"
  rm -rf "$dir"; mkdir -p "$dir/src"
  git archive "$1" | tar -x -C "$dir/src"
  xcodebuild -project "$dir/src/CreepSmash.xcodeproj" -scheme CreepSmash -configuration Debug \
    -destination "id=$SIM" -derivedDataPath "$dir/DerivedData" -only-testing:CreepSmashTests -quiet \
    build-for-testing SWIFT_OPTIMIZATION_LEVEL=-O 'SWIFT_ACTIVE_COMPILATION_CONDITIONS=$(inherited) ENERGY' \
    >"$dir/build.log" 2>&1 || { grep -E "error:" "$dir/build.log"; echo "** BUILD FAILED ** ($dir/build.log)"; exit 1; }
  # "-tour": the menu opens the tour. "-onlineCount 0": this run is not counted as a player online.
  python3 - "$dir" <<'PY'
import glob, plistlib, sys
source = glob.glob(sys.argv[1] + "/DerivedData/Build/Products/*.xctestrun")[0]
run = plistlib.load(open(source, "rb"))
targets = [t for c in run["TestConfigurations"] for t in c["TestTargets"]] if "TestConfigurations" in run \
    else [v for k, v in run.items() if k != "__xctestrun_metadata__"]
for target in targets:
    target["CommandLineArguments"] = ["-tour", "-onlineCount", "0", "-musicEnabled", "NO", "-soundEnabled", "NO"]
plistlib.dump(run, open(source, "wb"))
PY
  ln -s "$(ls "$dir"/DerivedData/Build/Products/*.xctestrun)" "$dir/run.xctestrun"
}

run() {  # commit, label, number, tests: one run, its lines go to raw.csv
  local part="$OUT/part.csv" log="$OUT/$2-$3.log"
  rm -f "$part"
  TEST_RUNNER_ENERGY_OUT="$part" TEST_RUNNER_ENERGY_SECONDS="${SECONDS_PER_SCENE:-30}" \
    xcodebuild test-without-building -xctestrun "$(readlink "$WORK/$1/run.xctestrun")" -destination "id=$SIM" \
    "-only-testing:CreepSmashTests/EnergyRunTests${4:-}" -resultBundlePath "$OUT/$2-$3-$(date +%s).xcresult" \
    >"$log" 2>&1 || { grep -E "error:|failed" "$log" | head; echo "** RUN FAILED ** ($log)"; exit 1; }
  grep -h "ENERGY-CHECK" "$log" | head -1 >>"$OUT/check.txt" || true
  rm -rf "$OUT"/*.xcresult
  [ -f "$OUT/raw.csv" ] || echo "version,commit,run,$(head -1 "$part")" >"$OUT/raw.csv"
  tail -n +2 "$part" | sed "s/^/$2,$1,$3,/" >>"$OUT/raw.csv"
}

caffeinate -dis -w $$ &
build "$OLD"; build "$NEW"
for ((i = 1; i <= RUNS; i++)); do
  # Every second round the other way round, so a slow drift (temperature) hits both alike.
  if ((i % 2)); then run "$OLD" old "$i"; run "$NEW" new "$i"; else run "$NEW" new "$i"; run "$OLD" old "$i"; fi
  echo "✓ round $i of $RUNS"
done
rm -f "$OUT/part.csv"
python3 tools/energy/mac_report.py "$OUT/raw.csv"
