#!/usr/bin/env bash
#
# luks-workqueue-bench.sh — measure dm-crypt with and without
# no-read-workqueue / no-write-workqueue (RFC §4, gate 5) on THIS machine.
#
# Safe by design: it never touches your disks or your LUKS volume. Everything
# runs in a throwaway rootful container that creates a scratch LUKS2 volume
# with a random key on (1) a RAM disk and (2) a 2 GiB file in /var/tmp, runs
# the same fio jobs with the default dm-crypt queues and with both workqueues
# bypassed, then deletes everything. Nothing is installed on the host.
#
# Usage:  sudo tools/luks-workqueue-bench.sh
#
# Note: the file target sits on top of your already-encrypted /var, so its
# numbers include the outer dm-crypt layer; compare the two columns of a row,
# not rows with each other. The RAM disk row isolates the crypto path.
set -euo pipefail

[[ $(id -u) == 0 ]] || { echo "run with sudo (needs root for dm-crypt)" >&2; exit 1; }
command -v podman >/dev/null || { echo "podman not found" >&2; exit 1; }

# The RAM disk module is loaded here, on the host: the container image has no
# kmod. Refuse to touch a brd device that something else already uses.
[[ -e /dev/ram0 ]] && { echo "/dev/ram0 already exists (brd loaded by something else); unload it first" >&2; exit 1; }
SCRATCH=$(mktemp -d /var/tmp/tamagi-luksbench.XXXXXX)
trap 'rmmod brd 2>/dev/null || true; rm -rf -- "${SCRATCH:?}"' EXIT
chattr +C "$SCRATCH" 2>/dev/null || true   # no Btrfs copy-on-write for the image file
modprobe brd rd_nr=1 rd_size=2097152

podman run --rm --privileged --network=host -v /dev:/dev -v "$SCRATCH:/scratch" \
    quay.io/fedora/fedora:45 bash -euo pipefail -c '
dnf -y -q install --setopt=install_weak_deps=False fio cryptsetup jq util-linux >/dev/null
key=/scratch/key; head -c 64 /dev/urandom > "$key"
RAM=/dev/ram0 LOOP=
cleanup() {
    for n in tbench-ram tbench-file; do cryptsetup close "$n" 2>/dev/null || true; done
    [[ -n $LOOP ]] && losetup -d "$LOOP" 2>/dev/null || true
}
trap cleanup EXIT

truncate -s 2G /scratch/disk.img && LOOP=$(losetup --direct-io=on --show -f /scratch/disk.img)

run() { # run <mapper> <job> → MiB/s or IOPS
    local dev=/dev/mapper/$1 job=$2 out
    case $job in
        randread4k)  out=$(fio --name=j --filename="$dev" --direct=1 --ioengine=io_uring --rw=randread  --bs=4k --iodepth=1  --runtime=15 --time_based --output-format=json) ;;
        randwrite4k) out=$(fio --name=j --filename="$dev" --direct=1 --ioengine=io_uring --rw=randwrite --bs=4k --iodepth=1  --runtime=15 --time_based --output-format=json) ;;
        seqread1m)   out=$(fio --name=j --filename="$dev" --direct=1 --ioengine=io_uring --rw=read      --bs=1M --iodepth=16 --runtime=15 --time_based --output-format=json) ;;
    esac
    case $job in
        randread4k)  jq -r ".jobs[0].read  | \"\\(.iops|floor) IOPS / \\(.lat_ns.mean/100|floor/10) µs\"" <<<"$out" ;;
        randwrite4k) jq -r ".jobs[0].write | \"\\(.iops|floor) IOPS / \\(.lat_ns.mean/100|floor/10) µs\"" <<<"$out" ;;
        seqread1m)   jq -r ".jobs[0].read  | \"\\(.bw/1024|floor) MiB/s\"" <<<"$out" ;;
    esac
}

printf "%-6s %-12s %-28s %-28s\n" target job "default queues" "no-read/write-workqueue"
for t in ram file; do
    dev=$RAM; [[ $t == file ]] && dev=$LOOP
    cryptsetup luksFormat -q --type luks2 --pbkdf pbkdf2 --pbkdf-force-iterations 1000 --key-file "$key" "$dev"
    for job in randread4k randwrite4k seqread1m; do
        cryptsetup open --key-file "$key" --allow-discards "$dev" "tbench-$t"
        a=$(run "tbench-$t" "$job"); cryptsetup close "tbench-$t"
        cryptsetup open --key-file "$key" --allow-discards --perf-no_read_workqueue --perf-no_write_workqueue "$dev" "tbench-$t"
        b=$(run "tbench-$t" "$job"); cryptsetup close "tbench-$t"
        printf "%-6s %-12s %-28s %-28s\n" "$t" "$job" "$a" "$b"
    done
done
'
echo
echo "Paste this table into the RFC §4 (gate 5) to decide on the installer default."
