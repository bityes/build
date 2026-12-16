#!/usr/bin/env bash

if [ "$(whoami)" != "root" ];then
    echo "root permission need"
    exit 1
fi
USER=""
while [[ $# -ge 1 ]]; do
    case $1 in
        -make )
            MAKE=true
            shift
            ;;
        -v )
            VERSION=$2
            shift 2
            ;;
        -run_user )
            RUN_USER=$2
            shift 2
            ;;
        -install_path )
            INSTALL_PATH=$2
            shift 2
            ;;
        -h )
            echo "-make             make"
            echo "-v                version (default: 3.12.9)"
            echo "-install_path     install_path"
            echo "-run_user         run_user (default: current user)"
            echo "-h                help info"
            shift
            exit 0
            ;;
        * )
          echo "undefined:$1"
          exit 1
        ;;
    esac
done

if [ "$VERSION" == "" ];then
    VERSION=3.12.9
fi

VERSION_MAJOR=$(echo "$VERSION" | awk -F '.' '{print $1}')
VERSION_MINOR=$(echo "$VERSION" | awk -F '.' '{print $2}')

if [ "$INSTALL_PATH" == "" ];then
    INSTALL_PATH=/opt/soft/python$VERSION_MAJOR.$VERSION_MINOR
fi

if [ "$RUN_USER" == "" ];then
    RUN_USER="${SUDO_USER:-$(whoami)}"
fi

if [ "$MAKE" == "true" ];then
    set -e
    # check service
    if [ ! -f Python-"$VERSION".tgz ];then
        wget https://download.goodplay.top/python/Python-"$VERSION".tgz
    fi

    if [ ! -d Python-"$VERSION" ];then
        tar zxf Python-"$VERSION".tgz
    fi
    dnf install -y openssl-devel gcc make libffi-devel zlib-devel bzip2-devel \
                   readline-devel sqlite-devel tk-devel xz-devel ncurses-devel gdbm-devel

    cd Python-"$VERSION"
    ./configure --prefix="$INSTALL_PATH" --enable-optimizations
    make -j"$(nproc)" && make install
    rm "$INSTALL_PATH"/lib/python"$VERSION_MAJOR"."$VERSION_MINOR"/test -rf
    chown -R "$RUN_USER":"$RUN_USER" "$INSTALL_PATH"
    echo "make succeed"
    exit 0
fi
