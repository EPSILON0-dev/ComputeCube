#!/bin/sh

set -eu

DOCKER_IMAGE_NAME=compute-cube-build

ALPINE_URL=https://dl-cdn.alpinelinux.org/alpine/v3.24

ALPINE_ROOTFS_URL=$ALPINE_URL/releases/riscv64
ALPINE_ROOTFS=alpine-minirootfs-3.24.1-riscv64.tar.gz
ALPINE_ROOTFS_SHA256=7201513262d851f39105102cf95519410100259bd7996fca13bade517838d7b7

APK_TOOLS_URL=$ALPINE_URL/main/x86_64
APK_TOOLS=apk-tools-static-3.0.15-r0.apk
APK_TOOLS_SHA256=faa51811a01dac892d233192b8e11c56795f93aa97ddf1f7642e93146e358e99

IMAGE_NAME=compute-cube.img
IMAGE_SIZE_MIB=512
BOOT_START_MIB=1
BOOT_SIZE_MIB=32
ROOTFS_START_MIB=$((BOOT_START_MIB + BOOT_SIZE_MIB))
ROOTFS_SIZE_MIB=$((IMAGE_SIZE_MIB - ROOTFS_START_MIB))

if [ "$1" = image ]; then
    cd "$(dirname "$0")/.."
    OUTPUT_DIR=$PWD/output
    WORK_DIR=$(mktemp -d "$OUTPUT_DIR/.image.XXXXXX")
    trap 'rm -rf "$WORK_DIR"' EXIT
    ROOTFS=$WORK_DIR/rootfs
    IMAGE=$WORK_DIR/$IMAGE_NAME
fi

printout()
{
    printf "\033[1m[build.sh]\033[0m "
    echo "$@"
}

printerr()
{
    printf "\033[1m[build.sh]\033[0m ERR "
    echo "$@"
}

setup_docker_env()
{
    PREREQUISITES="
        which sed make binutils build-essential diffutils gcc g++ bash patch gzip 
        bzip2 perl tar cpio unzip rsync file bc findutils wget git ncurses-dev curl 
        git python3 vim device-tree-compiler e2fsprogs fdisk u-boot-tools fakeroot 
        dosfstools mtools gperf bison flex texinfo help2man autoconf automake libtool  
        libtool-bin gawk xz-utils libstdc++6 meson ninja-build libzstd-dev 
        python-is-python3 libssl-dev sudo openssl
    "

    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y $PREREQUISITES
    rm -rf /var/lib/apt/lists/*

    adduser --disabled-password --gecos "" builder

    mkdir -p /etc/sudoers.d
    echo 'builder ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/builder
    chmod 0440 /etc/sudoers.d/builder
}

check_modules()
{
    MODULES=$(git config -f ../.gitmodules --name-only --get-regexp '^submodule\.firmware/.*\.path$')
    for KEY in $MODULES; do
        MODULE=$(git config -f ../.gitmodules "$KEY")
        REVISION=$(git config -f ../.gitmodules "${KEY%.path}.commit")
        if [ "$(git -C "../$MODULE" rev-parse HEAD)" != "$REVISION" ]; then
            printerr "$MODULE must be checked out at $REVISION"
            exit 1
        fi
    done
}

start_docker_env()
{
    cd "$(dirname "$0")/.."
    check_modules

    if ! sudo docker image inspect $DOCKER_IMAGE_NAME > /dev/null 2> /dev/null; then
        printout "Building docker environment image"
        sudo docker build -t $DOCKER_IMAGE_NAME .
    else
        printout "Docker image already built"
    fi

    sudo docker run --rm -it --privileged \
        --user builder \
        -e HOME=/home \
        -v "$PWD:/work" \
        $DOCKER_IMAGE_NAME
}

download()
{
    curl -fsSL --retry 3 "$1/$2" -o "$WORK_DIR/$2"
    echo "$3  $WORK_DIR/$2" | sha256sum -c -
}

build_rootfs()
{
    printout "Downloading Alpine Linux and apk-tools"
    download "$ALPINE_ROOTFS_URL" "$ALPINE_ROOTFS" "$ALPINE_ROOTFS_SHA256"
    download "$APK_TOOLS_URL" "$APK_TOOLS" "$APK_TOOLS_SHA256"

    printout "Preparing Alpine root filesystem"
    mkdir -p "$ROOTFS"
    tar -xzf "$WORK_DIR/$ALPINE_ROOTFS" -C "$ROOTFS"
    tar --warning=no-unknown-keyword -xzf "$WORK_DIR/$APK_TOOLS" -C "$WORK_DIR" sbin/apk.static
    "$WORK_DIR/sbin/apk.static" --root "$ROOTFS" --arch riscv64 \
        --no-cache --no-scripts add openssh-server openssh-keygen \
        sfdisk partx e2fsprogs-extra

    cp -R configs/overlay/. "$ROOTFS/"
    PASSWORD=$(echo computecube | openssl passwd -6 -stdin)
    sed -i "s|^root:[^:]*:|root:$PASSWORD:|" "$ROOTFS/etc/shadow"
    chmod 600 "$ROOTFS/etc/shadow"

    printout "Creating ext4 root partition"
    fakeroot sh -ec '
        chown -R 0:0 "$1"
        mkfs.ext4 -q -L rootfs -b 4096 -d "$1" "$2" "$3"
    ' sh "$ROOTFS" "$WORK_DIR/rootfs.ext4" "${ROOTFS_SIZE_MIB}M"
}

build_image()
{
    # Docker mounts only firmware/, without the parent repository.
    if [ -d ../.git ] || [ -f ../.git ]; then
        check_modules
    fi

    build_rootfs

    printout "Creating FAT16 boot partition"
    cp configs/boot.txt "$OUTPUT_DIR/boot.txt"
    mkfs.fat -C -F 16 -n BOOT "$WORK_DIR/boot.fat" $((BOOT_SIZE_MIB * 1024))
    mcopy -i "$WORK_DIR/boot.fat" output/fip.bin output/boot.txt \
        output/Image output/kernel.dtb ::/

    printout "Creating SD card image"
    truncate -s "${IMAGE_SIZE_MIB}M" "$IMAGE"
    sfdisk "$IMAGE" < configs/sdcard.sfdisk

    dd if="$WORK_DIR/boot.fat" of="$IMAGE" bs=1M seek="$BOOT_START_MIB" conv=notrunc,sparse
    dd if="$WORK_DIR/rootfs.ext4" of="$IMAGE" bs=1M seek="$ROOTFS_START_MIB" conv=notrunc,sparse
    mv "$IMAGE" "$OUTPUT_DIR/$IMAGE_NAME"
    printout "Created $OUTPUT_DIR/$IMAGE_NAME"
}

unknown_command()
{
    printerr "Unknown command, exiting"
    exit 1
}

case "$1" in
    setup) setup_docker_env ;;
    docker) start_docker_env ;;
    image) build_image ;;
    *) unknown_command ;;
esac
