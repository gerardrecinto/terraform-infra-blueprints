#!/usr/bin/env bash
# Plans two changes with fake AWS keys and runs the real policies on the real plan JSON.
# Nothing here logs in to HCP Terraform or AWS, and nothing is created.
set -euo pipefail
cd "$(dirname "$0")"

TERRAFORM=${TERRAFORM:-terraform}
OPA=${OPA:-opa}
for tool in "$TERRAFORM" "$OPA" jq; do
  command -v "$tool" >/dev/null || { echo "missing: $tool. See 'What you need' in hcp-terraform/README.md" >&2; exit 2; }
done
"$TERRAFORM" version -json | jq -e '.terraform_version | split(".") | map(tonumber? // 0) | .[0] > 1 or .[1] >= 11' >/dev/null ||
  { echo "Terraform 1.11 or newer is needed. You have $("$TERRAFORM" version | head -1)" >&2; exit 2; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
unset AWS_PROFILE AWS_SESSION_TOKEN
export AWS_ACCESS_KEY_ID=fake AWS_SECRET_ACCESS_KEY=fake AWS_EC2_METADATA_DISABLED=true TF_IN_AUTOMATION=1

# plan <source file or dir> <workspace name> [terraform args...]
plan() {
  local dir="$work/$2"
  mkdir -p "$dir"
  if [ -d "$1" ]; then cp "$1"/*.tf "$dir"/; else cp "$1" "$dir/main.tf"; fi
  # Swap the HCP Terraform backend for local state and stop the provider checking the fake keys.
  cat > "$dir/local_override.tf" <<'HCL'
terraform {
  backend "local" {}
}
provider "aws" {
  region                      = "us-west-2"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}
HCL
  "$TERRAFORM" -chdir="$dir" init -input=false -no-color >"$dir/log" 2>&1 || { cat "$dir/log"; exit 2; }
  "$TERRAFORM" -chdir="$dir" plan -input=false -no-color -out=tfplan "${@:3}" >"$dir/log" 2>&1 || { cat "$dir/log"; exit 2; }
  grep '^Plan:' "$dir/log"
  # HCP Terraform hands OPA one document with the plan and the run side by side.
  "$TERRAFORM" -chdir="$dir" show -json tfplan |
    jq --arg ws "$2" '{plan: ., run: {workspace: {name: $ws}}}' > "$dir/input.json"
}

# check <workspace name>: prints findings, returns 1 if a mandatory policy failed
check() {
  local mandatory advisory
  mandatory=$("$OPA" eval -d policies -i "$work/$1/input.json" -f json \
    '[m | some p in ["tags", "network", "cost", "prod"]; some m in data.terraform.policies[p].deny]' | jq -r '.result[0].expressions[0].value[]')
  advisory=$("$OPA" eval -d policies -i "$work/$1/input.json" -f json \
    '[m | some m in data.terraform.policies.cost.warn]' | jq -r '.result[0].expressions[0].value[]')
  [ -z "$advisory" ] || sed 's/^/  advisory   /' <<<"$advisory"
  [ -z "$mandatory" ] || { sed 's/^/  mandatory  /' <<<"$mandatory"; echo "  => run stopped"; return 1; }
  echo "  => policies passed"
}

echo "1. network stack, dev workspace"
plan stacks/network network-dev -var region=us-west-2 -var environment=dev -var vpc_cidr=10.10.0.0/16
check network-dev

echo "2. a bad change, dev workspace"
plan examples/bad-change.tf.example service-dev
if check service-dev; then
  echo "the bad change passed, so the policies are broken" >&2
  exit 1
fi
echo "Both came out as expected."
