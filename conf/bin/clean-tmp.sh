#!/bin/bash
# Remove files and empty directories in /tmp and /var/tmp left unused for CLEAN_TMP_MAX_AGE_MINUTES
# (10 days by default), as no service of the OS cleans them in the container. Like systemd-tmpfiles, a file is
# left while any of its access, modification and change times is recent

set -euo pipefail

max_age_min=${CLEAN_TMP_MAX_AGE_MINUTES:-$((10 * 24 * 60))}
if ! [[ "$max_age_min" =~ ^[1-9][0-9]*$ ]]; then
    echo "CLEAN_TMP_MAX_AGE_MINUTES must be a positive integer: $max_age_min" >&2
    exit 1
fi
interval_sec=3600

# The base image puts its own files in /tmp, e.g. /tmp/custom.css; remove only files made after the container started.
# Their change time tells it, as extracting an archive keeps the old modification time of its files
since=/tmp/.clean-tmp-since
if [ ! -e "$since" ]; then
    touch "$since"
fi

owner=()
if [ "$EUID" -ne 0 ]; then
    # Files of other users cannot be removed from the sticky directories
    owner=(-user "$(id -un)")
fi

while true; do
    # Locks and sockets of the desktop, and the files of supervisord, stay while their processes run
    find /tmp /var/tmp -xdev -mindepth 1 -depth "${owner[@]}" \
        \( -type f -o -type d -empty \) -cnewer "$since" -amin +"$max_age_min" -mmin +"$max_age_min" -cmin +"$max_age_min" \
        ! -path '/tmp/.X11-unix*' ! -path '/tmp/.ICE-unix*' ! -name '.X*-lock' ! -path '/tmp/supervisor*' \
        -print -delete
    sleep "$interval_sec"
done
