# shellcheck shell=sh disable=SC2154
# Task simulators run without the iOS background services no test needs, which takes about 1 GB of memory off each
# (docs/IOS-RUNS.md): the part of task_simulator.sh, which reads this file, that turns them off with SimSlim
# (https://github.com/MobAI-App/simslim). The variables and the functions not defined here are that script's.
#
# slim_profile.json names the services that stay on. .simslim.json, at the checkout's root, pins the release and the SHA-256 of
# the program inside its archive; a checkout without that file, such as another app's, keeps stock simulators. With --stock a task
# gets a simulator of its own that is never slimmed, for the approved pictures and the App Store's.

slim_settings="$root/.simslim.json"

is_pinned_simslim() {
  [ -f "$1" ] && [ "sha256:$(shasum -a 256 "$1" | cut -d ' ' -f 1)" = "$simslim_checksum" ]
}

# Sets $simslim to the pinned program, downloading it the first time on this Mac. Fails with a message when it cannot.
fetch_simslim() {
  simslim_version=$(plutil -extract simslim raw -o - "$slim_settings") || return 1
  simslim_checksum=$(plutil -extract checksum raw -o - "$slim_settings") || return 1
  simslim="$shared/simslim/simslim-$simslim_version"
  ! is_pinned_simslim "$simslim" || return 0
  mkdir -p "$shared/simslim"
  # Runs at the same time share the folder: each downloads beside the program and moves a checked one into place whole.
  download=$(mktemp -d "$shared/simslim/download.XXXXXX") || return 1
  echo "downloading SimSlim $simslim_version" >&2
  fetched=1
  url="https://github.com/MobAI-App/simslim/releases/download/v$simslim_version/simslim-v$simslim_version-macos-arm64.tar.gz"
  if ! curl -fsSL -o "$download/archive" "$url" || ! tar -xzOf "$download/archive" simslim > "$download/simslim"; then
    echo "could not download $url" >&2
  elif ! is_pinned_simslim "$download/simslim"; then
    echo "refusing SimSlim $simslim_version: its SHA-256 is not the $simslim_checksum that $slim_settings pins" >&2
  else
    chmod +x "$download/simslim"
    mv "$download/simslim" "$simslim"
    fetched=0
  fi
  rm -rf "${download:?}"
  return "$fetched"
}

# Turns the services off in the shut-down simulator with id $1, named $2, for its next boots. At each boot and not only for a new
# simulator, so one made before this, or with an older profile, gets it too; with nothing to change it takes under half a second.
# When it fails the command ends and boots nothing: a simulator of twice the memory would not say so by itself.
slim_down() {
  [ -z "$stock" ] && [ -e "$slim_settings" ] || return 0
  # Its output goes to stderr, as up prints the simulator's id alone.
  if fetch_simslim && "$simslim" on "$1" --no-boot --profile "$here/slim_profile.json" >&2; then
    return 0
  fi
  echo "could not turn off the unneeded services of $2, so nothing was started on it; --stock takes a stock simulator instead" >&2
  discard_new "$1"
  leave_line
  exit 1
}
