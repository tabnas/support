#!/usr/bin/env bash
# Rust gate. Kept in one script so local and hosted validation cannot
# quietly drift apart: .github/workflows/rust.yml runs this file, and so
# can you. `make test-rs` is the fast inner loop; this is the full gate.
#
# Two crates: rs/ (tabnas-support, no dependencies) and rs/adder/ (the
# adder grammar, which needs the engine). Every dependency comes from
# crates.io, at the version each crate's Cargo.lock records, the engine
# (`tabnas-parser`) included. No checkout beside this one is read. Both
# crates are built and tested against what a consumer of them gets.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)

# Run through the MSRV toolchain when one is available. A newer toolchain
# accepts code and formatting that the MSRV rejects, so the "local and
# hosted cannot drift" claim this script exists for would otherwise hold
# everywhere except the compiler version. Loud when the toolchain is
# absent, because a quiet fallback is the drift.
MSRV=$(awk -F'"' '/^rust-version = /{print $2; exit}' "$ROOT/rs/Cargo.toml")
CARGO=(cargo)
if [[ -n "$MSRV" ]]; then
  if command -v rustup >/dev/null 2>&1 && rustup toolchain list | grep -q "^$MSRV"; then
    CARGO=(cargo "+$MSRV")
  else
    echo "warning: MSRV $MSRV is not installed; running on $(rustc --version 2>/dev/null)" >&2
    echo "         install it with: rustup toolchain install $MSRV" >&2
  fi
fi

gate() {
  local dir=$1
  local no_features=${2:-}
  cd "$dir"

  # `--locked` on every command that resolves. The committed Cargo.lock is
  # the resolution this gate tests, and cargo refuses to run where it would
  # have to change it: a version bump, or a dependency added, removed or
  # moved, without its lock fails here rather than passing on a lock the
  # runner rewrote. Moving a dependency to a newer release is a commit of
  # Cargo.toml and Cargo.lock together, never a side effect of a run.
  "${CARGO[@]}" fmt --check
  "${CARGO[@]}" build --locked --all-targets
  "${CARGO[@]}" test --locked --all-targets
  # `--all-targets` does NOT include doctests.
  "${CARGO[@]}" test --locked --doc
  "${CARGO[@]}" clippy --locked --all-targets --all-features -- -D warnings
  if [[ "$no_features" == "--no-features" ]]; then
    "${CARGO[@]}" clippy --locked --all-targets -- -D warnings
  fi
}

# The support crate must also build with no features at all: that is the
# configuration every consumer that does not opt into serde_json gets.
gate "$ROOT/rs" --no-features
gate "$ROOT/rs/adder"
