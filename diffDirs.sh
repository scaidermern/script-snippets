#!/usr/bin/env bash
#
# compare two directory trees.
#
# reports files that exist in only one of the two trees,
# and files that exist in both trees but differ
# (content for regular files, link target for symlinks),
# with a diff stat (added/removed lines) for each differing file.
#
# caveats:
# - file permissions aren't checked
# - only files are compared, empty directories won't show up
#
# usage: diffDir.sh DIR_A DIR_B
#

set -euo pipefail

if [ "$#" -ne 2 ]; then
    echo "usage: $0 DIR_A DIR_B" >&2
    exit 1
fi

dirA=$(readlink -f -- "$1")
dirB=$(readlink -f -- "$2")

for d in "$dirA" "$dirB"; do
    if [ ! -d "$d" ]; then
        echo "error: \"$d\" is not a directory" >&2
        exit 1
    fi
done

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

# sorted lists of relative paths of all regular files and symlinks
(cd "$dirA" && find . \( -type f -o -type l \) -printf '%P\n' | LC_ALL=C sort) > "$tmpdir/listA"
(cd "$dirB" && find . \( -type f -o -type l \) -printf '%P\n' | LC_ALL=C sort) > "$tmpdir/listB"

LC_ALL=C comm -23 "$tmpdir/listA" "$tmpdir/listB" > "$tmpdir/onlyA"
LC_ALL=C comm -13 "$tmpdir/listA" "$tmpdir/listB" > "$tmpdir/onlyB"
LC_ALL=C comm -12 "$tmpdir/listA" "$tmpdir/listB" > "$tmpdir/common"

# check if two files are different,
# return 0 if $1 and $2 differ (content for regular files, target for symlinks)
filesDiffer() {
    local a=$1 b=$2

    if [ -L "$a" ] && [ -L "$b" ]; then
        [ "$(readlink -- "$a")" != "$(readlink -- "$b")" ]
    elif [ -L "$a" ] || [ -L "$b" ]; then
        return 0
    else
        ! cmp -s -- "$a" "$b"
    fi
}

# check if common files existing in both trees are different,
# gather a diff stat for each of them
: > "$tmpdir/different"
while IFS= read -r f; do
    if ! filesDiffer "$dirA/$f" "$dirB/$f"; then
        continue
    fi

    a=$dirA/$f
    b=$dirB/$f

    # report changed symlinks
    if [ -L "$a" ] && [ -L "$b" ]; then
        printf '%s: symlink changed (%s -> %s)\n' "$f" "$(readlink -- "$a")" "$(readlink -- "$b")" >> "$tmpdir/different"
    elif [ -L "$a" ] || [ -L "$b" ]; then
        printf '%s: type changed (symlink vs. regular file)\n' "$f" >> "$tmpdir/different"
    else
        # report changes for other files
        rc=0
        diff -- "$a" "$b" > "$tmpdir/diffout" || rc=$?
        if [ "$rc" -gt 1 ]; then
            echo "error: diff failed for \"$f\"" >&2
            exit 1
        fi
        if grep -q '^Binary files ' "$tmpdir/diffout"; then
            printf '%s: binary files differ\n' "$f" >> "$tmpdir/different"
        else
            # report changes for text files,
            # normal diff output: '<' lines only in $a, '>' lines only in $b
            added=$(grep -c '^>' "$tmpdir/diffout" || true)
            removed=$(grep -c '^<' "$tmpdir/diffout" || true)
            printf '%s: %d added, %d removed\n' "$f" "$added" "$removed" >> "$tmpdir/different"
        fi
    fi
done < "$tmpdir/common"

# report gathered file lists
printSection() {
    local title=$1 file=$2 count
    count=$(( $(wc -l < "$file") ))
    printf '### %s (%d) ###\n' "$title" "$count"
    cat "$file"
    printf '\n'
}

printSection "only in $dirA" "$tmpdir/onlyA"
printSection "only in $dirB" "$tmpdir/onlyB"
printSection "different content" "$tmpdir/different"
