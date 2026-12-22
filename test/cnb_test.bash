#!/usr/bin/env bash
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

build_dir="$tmp_dir/build"
platform_dir="$tmp_dir/platform"
plan_path="$tmp_dir/plan.toml"
layers_dir="$tmp_dir/layers"
empty_dir="$tmp_dir/empty"
state_dir="$tmp_dir/state"

mkdir -p "$build_dir" "$platform_dir" "$layers_dir" "$empty_dir"

cat > "$build_dir/Gemfile" <<'EOF'
source "https://rubygems.org"
gem "datadog"
EOF

cat > "$build_dir/Gemfile.lock" <<'EOF'
GEM
  remote: https://rubygems.org/
  specs:
    datadog (2.40.0)

PLATFORMS
  ruby

DEPENDENCIES
  datadog
EOF

touch "$plan_path"

(
  cd "$build_dir"
  "$repo_dir/bin/detect" "$platform_dir" "$plan_path" >/dev/null
)

set +e
(
  cd "$empty_dir"
  "$repo_dir/bin/detect" "$platform_dir" "$plan_path" >/dev/null 2>&1
)
detect_status=$?
set -e
[[ "$detect_status" -eq 100 ]]

(
  cd "$build_dir"
  CNB_TARGET_ARCH=amd64 "$repo_dir/bin/build" "$layers_dir" "$platform_dir" "$plan_path" >/dev/null
)

test -x "$layers_dir/datadog/opt/datadog-agent/bin/agent/agent"
test -x "$layers_dir/datadog/opt/datadog-agent/embedded/bin/trace-agent"
test -x "$layers_dir/datadog/exec.d/start-agent"
test -f "$layers_dir/datadog.toml"
grep -q 'launch = true' "$layers_dir/datadog.toml"
grep -q '7.86.1-1 amd64' "$layers_dir/datadog/stamp"

(
  cd "$build_dir"
  CNB_TARGET_ARCH=amd64 "$repo_dir/bin/build" "$layers_dir" "$platform_dir" "$plan_path" >/dev/null
)

start_output="$(
  DD_API_KEY=dummy DD_HEROKU_STATE_DIR="$state_dir" DD_HOSTNAME=cnb-test \
    "$layers_dir/datadog/exec.d/start-agent"
)"
grep -q 'Agent started.' <<<"$start_output"

ready=0
for _ in $(seq 1 20); do
  if (echo >/dev/tcp/127.0.0.1/8126) >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 0.5
done
[[ "$ready" -eq 1 ]]

pkill -f "$layers_dir/datadog/opt/datadog-agent" || true

skip_output="$(
  DD_HEROKU_STATE_DIR="$tmp_dir/skip" "$layers_dir/datadog/exec.d/start-agent"
)"
grep -q 'DD_API_KEY is not set' <<<"$skip_output"

echo "ok"
