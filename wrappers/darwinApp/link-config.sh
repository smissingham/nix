#!/bin/bash
set -eu
user=$1 path=$2 target=$3
current=$(/usr/bin/readlink "$path" || true)
if [[ $current == "$target" ]]; then
	exit 0
fi

# Older skhd and AeroSpace configurations are root-owned links to the store.
if [[ $current == /nix/store/*-"${path##*/}" && ! -L ${path%/*} ]]; then
	/bin/ln -sfn "$target" "$path"
elif [[ -e $path || -L $path ]]; then
	echo "Refusing to replace unmanaged $path" >&2
	exit 1
else
	/usr/bin/sudo -H -u "$user" -- /bin/mkdir -p "${path%/*}"
	/usr/bin/sudo -H -u "$user" -- /bin/ln -s "$target" "$path"
fi
