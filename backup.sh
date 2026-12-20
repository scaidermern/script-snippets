#!/bin/sh
#
# creates user and/or system backups.
# use -h for help.
#

basedir=$(dirname "$0")

usage() {
    echo "usage: $0 [-f] [-s | -u] [-h]"
    echo
    echo "Create user and/or system backup."
    echo
    echo "options:"
    echo "  -f  create a full system backup instead of a compact one"
    echo "  -s  create only the system backup (use with -f for a full backup)"
    echo "  -u  create only the user (home) backup"
    echo "  -h  show this help and exit"
    echo
    echo "Without -s or -u, both user and system backups are created."
}

# check options
while [ $# -gt 0 ]; do
    case "$1" in
        -f)
            full_backup="1"
            ;;
        -s)
            system_only="1"
            ;;
        -u)
            home_only="1"
            ;;
        -h)
            usage
            exit 0
            ;;
        *)
            echo "error: unknown option or argument: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
    shift
done

if [ -n "$system_only" ] && [ -n "$home_only" ]; then
    echo "error: options -s and -u are mutually exclusive." >&2
    exit 1
fi
if [ -n "$home_only" ] && [ -n "$full_backup" ]; then
    echo "error: options -f and -u cannot be used together." >&2
    exit 1
fi

# exclude files and directories listed in these files,
# user-specific excludes:
excl_home="$basedir/backup_excludes_home.txt"
# system-specific excludes:
excl_sys="$basedir/backup_excludes_sys.txt"

# check for exclude files
if ! [ -f "$excl_home" ]; then
    echo "exclude file \"$excl_home\" is missing!"
    exit 1
fi
if ! [ -f "$excl_sys" ]; then
    echo "exclude file \"$excl_sys\" is missing!"
    exit 1
fi

# check for root
if ! [ $(id -u) = 0 ]; then
    echo "warning: you should be root to run this script."
    echo
    sleep 5
fi

# tar options and extension
#  -c create
#  -p preserve permissions
#  -j bzip2 compression
#  -J xz compression
#  -z gzip compression
#  -v verbose output
#  -f filename
#  --xattrs save/restore extended attributes (e.g. file capabilities)
#  --acls save/restore POSIX ACLs
#  --numeric-owner store IDs instead of names (safer for restore)
#  (add --selinux if you use SELinux)
#
# restore an archive as root with the same metadata options, e.g.:
#  tar -xpJv --xattrs --acls --numeric-owner -f backup-....tar.xz
tar_opts="-cpJv --xattrs --acls --numeric-owner"
tar_ext="tar.xz"

# enable parallel compression for xz
export XZ_DEFAULTS="-T 0"

# create backup
backup_date="$(date +%Y-%m-%d)"
file_base="backup-$(hostname)-$backup_date"

if [ -z "$system_only" ]; then
    # create home backup
    file_home="${file_base}-home.$tar_ext"
    echo "creating user backup $file_home"
    time tar $tar_opts -f "$file_home" --exclude-from="$excl_home" /home/ /root/ 2>"${file_base}-home.log"
    if [ $? -ne 0 ]; then
        echo "error: home backup failed. See ${file_base}-home.log"
        exit 1
    fi
    echo
fi

if [ -z "$home_only" ]; then
    # create system backup
    if [ -z "$full_backup" ]; then
        # create compact system backup
        file_sys="${file_base}-sys.$tar_ext"
        echo "creating system backup $file_sys"
        time tar $tar_opts -f "$file_sys" --exclude-from="$excl_sys" /etc/ /var/spool/ /var/www/ 2>"${file_base}-sys.log"
        if [ $? -ne 0 ]; then
            echo "error: system backup failed. See ${file_base}-sys.log"
            exit 1
        fi
    else
        # create full system backup
        file_sys="${file_base}-sys-full.$tar_ext"
        echo "creating full system backup $file_sys"
        time tar $tar_opts -f "$file_sys" --exclude-from="$excl_sys" / 2>"${file_base}-sys.log"
        if [ $? -ne 0 ]; then
            echo "error: full system backup failed. See ${file_base}-sys.log"
            exit 1
        fi
    fi
fi

echo
echo "done."
