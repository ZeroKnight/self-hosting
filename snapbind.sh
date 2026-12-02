#!/usr/bin/bash

set -euo pipefail

usage() {
    cat >&2 <<END
usage:
    $0 [options] <dataset>
    $0 -c [options] <dataset>

Recursively snapshot a ZFS dataset and bind mount each under MOUNT_BASE so that
a restic backup can be taken. The snapshots are mounted such that the original
dataset hierarchy is preserved.

When done, run this script again with the '-c' option to unmount and destroy the
snapshots.

Options:
    -b MOUNT_BASE   The directory to bind mount the snapshots to. Defaults to
                    '/mnt/snap'.
    -s SNAP_NAME    The name of the snapshot. Defaults to 'restic-backup'.
    -h              Show this help and exit
    -v              Verbose output
END
    exit 1
}

err() {
    echo 'ERROR:' "$@" >&2
}

snapshot_exists() {
    zfs list -H -t snapshot -o name "$1" &>/dev/null
}

snapshot_and_bindmount() {
    zfs_path="${1#/}"
    prefix="$(dirname "$zfs_path")"
    snapshot="$zfs_path@$snapshot_name"
    mountpoint_root="$mount_base/${zfs_path//\//-}"

    if snapshot_exists "$snapshot"; then
        err "Snapshot already exists: '$snapshot'. Did you forget to run cleanup?"
        exit 2
    fi

    echo "Taking recursive snapshot: $snapshot"
    zfs snapshot -r "$snapshot"

    echo "Bind-mounting snapshot at: $mountpoint_root"
    zfs list -rH -o name "$zfs_path" | while read -r dataset; do
        dataset_rel="${dataset#"$prefix/"}"
        mountpoint="$mountpoint_root/$dataset_rel"
        mkdir ${verbose} -p "$mountpoint"
        mount ${verbose} --bind "/$dataset/.zfs/snapshot/$snapshot_name" "$mountpoint"
    done
    echo "Ready for backup"
}

clean_snapbind() {
    zfs_path="${1#/}"
    mountpoint_root="$mount_base/${zfs_path//\//-}"
    snapshot="$zfs_path@$snapshot_name"

    if [[ ! -d "$mountpoint_root" ]]; then
        err "Mountpoint root does not exist: $mountpoint_root"
        exit 4
    fi

    echo "Unmounting snapshot bind mounts at: $mountpoint_root"
    find "$mountpoint_root" -mindepth 1 -maxdepth 1 -type d -exec umount ${verbose} --recursive {} \;
    rm ${verbose} -r "$mountpoint_root"

    # Safeguard
    if [[ ! "$snapshot" =~ '@' ]]; then
        err "BUG: Snapshot to be removed does not contain a '@': '$snapshot'"
        err "This would destroy actual datasets! Refusing to continue."
        exit 100
    elif ! snapshot_exists "$snapshot"; then
        err "Expected snapshot not found: '$snapshot'. Was it removed already?"
        exit 3
    fi

    echo "Destroying associated ZFS snapshot: $snapshot"
    zfs destroy ${verbose} -r "$snapshot"
}

# Main logic

cleanup=false
verbose=''
while getopts 'b:cs:vh' opt; do
    case $opt in
    b) mount_base="$OPTARG" ;;
    c) cleanup=true ;;
    s) snapshot_name="$OPTARG" ;;
    v) verbose='-v' ;;
    h) usage ;;
    \?)
        echo "Invalid option: -$OPTARG"
        usage
        ;;
    esac
done
shift $((OPTIND - 1))

[[ $# -ge 1 ]] || usage

: "${mount_base:=/mnt/snap}"
: "${snapshot_name:=restic-backup}"

if [[ "$cleanup" == true ]]; then
    clean_snapbind "$1"
else
    snapshot_and_bindmount "$1"
fi
