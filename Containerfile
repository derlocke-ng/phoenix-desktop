# phoenix-desktop: Universal Blue's Bluefin with clevis in the system and in its
# boot image, so that a Kiwi Network can open the disk at boot (Tang rings), and
# with the Kanidm client for the network's accounts.
#
# Four variants come from this one file. BASE_IMAGE picks the Bluefin image and
# IMAGE_NAME the name the result is published under:
#   ghcr.io/ublue-os/bluefin:stable                 -> phoenix-desktop
#   ghcr.io/ublue-os/bluefin-dx:stable              -> phoenix-desktop-dx
#   ghcr.io/ublue-os/bluefin-nvidia-open:stable     -> phoenix-desktop-nvidia-open
#   ghcr.io/ublue-os/bluefin-dx-nvidia-open:stable  -> phoenix-desktop-dx-nvidia-open
ARG BASE_IMAGE=ghcr.io/ublue-os/bluefin:stable

# The build steps and the files for the image, mounted during the build and
# never copied into the image themselves.
FROM scratch AS ctx
COPY build /build
COPY system_files /system_files
COPY cosign.pub /cosign.pub

FROM ${BASE_IMAGE}

ARG BASE_IMAGE
ARG IMAGE_NAME=phoenix-desktop
ARG IMAGE_VENDOR=derlocke-ng

# One step, one layer on top of Bluefin's layers: build/build.sh runs the
# numbered scripts in build/ in order.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/var/tmp \
    --mount=type=tmpfs,dst=/tmp \
    /ctx/build/build.sh

# bootc's own checks of the finished image.
RUN bootc container lint --fatal-warnings
