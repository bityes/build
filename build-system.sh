#!/usr/bin/env bash

if [ "$(whoami)" != "root" ];then
    echo "root permission need"
    exit 1
fi

HOSTNAME_NEW=""
GRANT_SUDO=""
SUDO_USER_NAME=""
SSH_USER=""
AUTHORIZED_KEYS=""

while [[ $# -ge 1 ]]; do
    case $1 in
        -hostname )
            HOSTNAME_NEW=$2
            shift 2
            ;;
        -sudo_user )
            GRANT_SUDO=true
            if [[ $# -ge 2 && "$2" != -* ]]; then
                SUDO_USER_NAME=$2
                shift 2
            else
                shift
            fi
            ;;
        -ssh_user )
            SSH_USER=$2
            shift 2
            ;;
        -authorized_keys )
            AUTHORIZED_KEYS=$2
            shift 2
            ;;
        -h )
            echo "-hostname         set linux hostname"
            echo "-sudo_user        grant passwordless sudo (default: original user)"
            echo "-ssh_user         target user for authorized_keys (default: original user)"
            echo "-authorized_keys  append ssh public key (content or file path)"
            echo "-h                help info"
            echo "note: only one action per run, cannot mix"
            shift
            exit 0
            ;;
        * )
          echo "undefined:$1"
          exit 1
        ;;
    esac
done

ACTION_COUNT=0
[ "$HOSTNAME_NEW" != "" ] && ACTION_COUNT=$((ACTION_COUNT + 1))
[ "$GRANT_SUDO" == "true" ] && ACTION_COUNT=$((ACTION_COUNT + 1))
[ "$AUTHORIZED_KEYS" != "" ] && ACTION_COUNT=$((ACTION_COUNT + 1))

if [ "$ACTION_COUNT" -eq 0 ];then
    echo "one of -hostname, -sudo_user or -authorized_keys is required"
    echo "use -h for help"
    exit 1
fi

if [ "$ACTION_COUNT" -gt 1 ];then
    echo "cannot mix actions, only one of -hostname / -sudo_user / -authorized_keys"
    exit 1
fi

if [ "$SSH_USER" != "" ] && [ "$AUTHORIZED_KEYS" == "" ];then
    echo "-ssh_user only works with -authorized_keys"
    exit 1
fi

set -e

# set hostname
if [ "$HOSTNAME_NEW" != "" ];then
    if ! hostnamectl set-hostname "$HOSTNAME_NEW" 2>/dev/null; then
        echo "$HOSTNAME_NEW" > /etc/hostname
        hostname "$HOSTNAME_NEW"
    fi
    # keep /etc/hosts consistent for local resolution
    if grep -qE '^127\.0\.0\.1[[:space:]]' /etc/hosts; then
        sed -i "s/^127\.0\.0\.1.*/127.0.0.1   localhost localhost.localdomain $HOSTNAME_NEW/" /etc/hosts
    else
        echo "127.0.0.1   localhost localhost.localdomain $HOSTNAME_NEW" >> /etc/hosts
    fi
    echo "hostname set to: $(hostname)"
    exit 0
fi

# grant passwordless sudo
if [ "$GRANT_SUDO" == "true" ];then
    if [ "$SUDO_USER_NAME" == "" ];then
        SUDO_USER_NAME="${SUDO_USER:-}"
    fi
    if [ "$SUDO_USER_NAME" == "" ] || ! id "$SUDO_USER_NAME" &>/dev/null; then
        echo "user not found: ${SUDO_USER_NAME:-<empty, need SUDO_USER or -sudo_user name>}"
        exit 1
    fi
    SUDOERS_DIR=/etc/sudoers.d
    SUDOERS_FILE="$SUDOERS_DIR/$SUDO_USER_NAME"
    mkdir -p "$SUDOERS_DIR"
    echo "$SUDO_USER_NAME ALL=(ALL) NOPASSWD: ALL" > "$SUDOERS_FILE"
    chmod 440 "$SUDOERS_FILE"
    if command -v visudo >/dev/null 2>&1; then
        if ! visudo -cf "$SUDOERS_FILE" >/dev/null 2>&1; then
            rm -f "$SUDOERS_FILE"
            echo "sudoers syntax check failed, file removed"
            exit 1
        fi
    fi
    echo "passwordless sudo granted to: $SUDO_USER_NAME"
    exit 0
fi

# append authorized_keys
if [ "$AUTHORIZED_KEYS" != "" ];then
    if [ "$SSH_USER" == "" ];then
        SSH_USER="${SUDO_USER:-}"
    fi
    if [ "$SSH_USER" == "" ] || ! id "$SSH_USER" &>/dev/null; then
        echo "user not found: ${SSH_USER:-<empty, need SUDO_USER or -ssh_user>}"
        exit 1
    fi
    if [ -f "$AUTHORIZED_KEYS" ];then
        KEY_CONTENT=$(cat "$AUTHORIZED_KEYS")
    else
        KEY_CONTENT="$AUTHORIZED_KEYS"
    fi
    SSH_HOME=$(eval echo "~$SSH_USER")
    SSH_DIR="$SSH_HOME/.ssh"
    AUTH_FILE="$SSH_DIR/authorized_keys"
    mkdir -p "$SSH_DIR"
    chmod 700 "$SSH_DIR"
    touch "$AUTH_FILE"
    chmod 600 "$AUTH_FILE"
    while IFS= read -r line || [ -n "$line" ]; do
        [ -z "$line" ] && continue
        if grep -qxF "$line" "$AUTH_FILE"; then
            echo "key already exists, skip"
        else
            echo "$line" >> "$AUTH_FILE"
            echo "authorized_keys appended"
        fi
    done <<< "$KEY_CONTENT"
    chown -R "$SSH_USER":"$SSH_USER" "$SSH_DIR"
    echo "authorized_keys ready for: $SSH_USER ($AUTH_FILE)"
    exit 0
fi
