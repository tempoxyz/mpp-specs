#!/usr/bin/env bash
# Model-check every TLA+ model under formal/ with everystate (see README.md).
#
# A config with no "\* expect: <Invariant>" line must pass. A config with one
# must fail on exactly that invariant: a witness shows the behavior is
# reachable, and a broken variant shows the rule it drops is needed. Every
# requirement ID a model cites must be active in specs/requirements.lock.
set -euo pipefail
cd "$(dirname "$0")"

checker=${EVERYSTATE:-everystate}
status=0

for cfg in */MC*.cfg; do
  model=$(dirname "$cfg")
  expect=$(sed -n 's/^\\\* expect: *\([A-Za-z0-9_]*\).*/\1/p' "$cfg")
  set +e
  out=$(cd "$model" && "$checker" -workers auto -deadlock \
    -config "$(basename "$cfg")" MC.tla 2>&1)
  code=$?
  set -e
  if [ -z "$expect" ]; then
    # Exit 0 only when every reachable state was checked and none violates.
    if [ "$code" -eq 0 ] && grep -q "No error has been found" <<<"$out"; then
      echo "PASS $cfg: $(grep -o '[0-9]* distinct states found' <<<"$out" | tail -1)"
    else
      echo "FAIL $cfg: expected every invariant to hold"
      tail -40 <<<"$out"
      status=1
    fi
  else
    # Exit 12 is a safety violation, as with TLC.
    if [ "$code" -eq 12 ] && grep -q "Invariant $expect is violated" <<<"$out"; then
      echo "PASS $cfg: violates $expect, as expected"
    else
      echo "FAIL $cfg: expected $expect to be violated"
      tail -40 <<<"$out"
      status=1
    fi
  fi
done

lock=../specs/requirements.lock
for id in $(grep -oh 'req-[a-z-]*-[0-9]\{3\}' */*.tla */*.cfg | sort -u); do
  if ! grep -q "^$id active " "$lock"; then
    echo "FAIL $id: cited by a model but not active in specs/requirements.lock"
    status=1
  fi
done

# How much of each modelled draft the models cite, so gaps stay visible.
for draft in core intent-charge tempo-charge stripe-charge; do
  # grep exits 1 on no match; a draft with nothing cited yet shows 0.
  cited=$( (grep -oh "req-$draft-[0-9]\{3\}" */*.tla || true) | sort -u | wc -l)
  total=$(grep -c "^req-$draft-[0-9]\{3\} active " "$lock" || true)
  echo "COVERAGE req-$draft: $cited of $total requirement IDs cited"
done

exit "$status"
