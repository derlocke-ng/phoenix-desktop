# phoenix-desktop: Universal Blue's Bluefin with clevis in the system and in its
# boot image, so that a Kiwi Network can open the disk at boot (Tang rings), and
# with the Kanidm client for the network's accounts.
#
# Six variants come from this one file. BASE_IMAGE picks the Bluefin image and
# IMAGE_NAME the name the result is published under:
#   ghcr.io/ublue-os/bluefin:stable                 -> phoenix-desktop
#   ghcr.io/ublue-os/bluefin-dx:stable              -> phoenix-desktop-dx
#   ghcr.io/ublue-os/bluefin-nvidia-open:stable     -> phoenix-desktop-nvidia-open
#   ghcr.io/ublue-os/bluefin-dx-nvidia-open:stable  -> phoenix-desktop-dx-nvidia-open
#   ghcr.io/ublue-os/bluefin:stable                 -> phoenix-desktop-t14amd
#   ghcr.io/ublue-os/bluefin-dx:stable              -> phoenix-desktop-dx-t14amd
# The two -t14amd images also carry kernel modules for the TrackPoint of the
# ThinkPad T14 and P14s Gen 1 and 2 (AMD); the name's ending turns that on.
ARG BASE_IMAGE=ghcr.io/ublue-os/bluefin:stable
ARG IMAGE_NAME=phoenix-desktop

# The build steps and the files for the image, mounted during the build and
# never copied into the image themselves.
FROM scratch AS ctx
COPY build /build
COPY system_files /system_files
COPY system_files_t14amd /system_files_t14amd
COPY cosign.pub /cosign.pub
COPY module-signing.pem /module-signing.pem

# The kernel modules of the -t14amd images, built for the kernel of the Bluefin
# image and left in /out; for the other images /out stays empty. A stage of its
# own, so the compiler never reaches the image. It downloads and runs other
# people's Makefiles, so it never sees the signing key.
FROM ${BASE_IMAGE} AS kmods

ARG IMAGE_NAME

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/var/tmp \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/kmods.sh

# Signed here: from the image itself again, without a network, with the image's
# own openssl, and nothing of the stage above is run. The key is the build
# secret kmod_signing_key; without it the modules stay unsigned.
FROM ${BASE_IMAGE} AS kmods-signed

ARG IMAGE_NAME

RUN --network=none \
    --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=kmods,source=/out,target=/built \
    --mount=type=secret,id=kmod_signing_key \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/kmods-sign.sh

FROM ${BASE_IMAGE}

ARG BASE_IMAGE
ARG IMAGE_NAME
ARG IMAGE_VENDOR=derlocke-ng

# One step, one layer on top of Bluefin's layers: build/build.sh runs the
# numbered scripts in build/ in order.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=bind,from=kmods-signed,source=/out,target=/kmods \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/var/tmp \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/build.sh

# bootc's own checks of the finished image.
RUN bootc container lint --fatal-warnings
