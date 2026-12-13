#!@shell@
# The storage list. btrfs shows one device for many subvolume mounts, so
# the script groups the mounts by device: one row for each device. The
# values of all mounts of a device are the same. The row is cut at 72
# characters, the width of the fuzzel window.
@t2@ @coreutils@/bin/df -h -x tmpfs -x devtmpfs -x efivarfs -x overlay -x squashfs -x ramfs \
  --output=source,used,size,pcent,target \
  | @gawk@/bin/awk 'NR > 1 {
      k = split($1, a, "/"); d = a[k]
      if (d in v) m[d] = m[d] " " $5
      else {order[++n] = d; v[d] = $2 " / " $3 "  " $4; m[d] = $5}
    }
    END {for (i = 1; i <= n; i++) printf "%-12s%.60s\n", order[i], v[order[i]] "  " m[order[i]]}'
