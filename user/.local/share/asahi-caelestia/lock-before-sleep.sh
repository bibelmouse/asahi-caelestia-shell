#!/usr/bin/env bash
set -uo pipefail

ipc() { timeout .35s /usr/bin/qs -c caelestia ipc call lock "$1"; }
if [[ $(ipc isSecure) == true ]]; then exit 0; fi
if ! ipc lock; then
    # SessionManager also listens for logind's Lock signal.
    timeout .4s loginctl lock-session "$(loginctl show-seat seat0 -p ActiveSession --value)" || :
fi
for attempt in {1..8}; do
    if [[ $(ipc isSecure) == true ]]; then exit 0; fi
    sleep .10
done
printf 'Caelestia did not confirm a secure Wayland lock. Refusing managed suspend.\n' >&2
exit 1
