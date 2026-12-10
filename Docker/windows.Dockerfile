# Windows build on Linux: the MSVC compiler and the Windows SDK, downloaded by msvc-wine (https://github.com/mstorsjo/msvc-wine)
# and run under Wine, so MSVC-only warnings and errors show up without a Windows machine. Tests run under Wine.
# Build and run it with Docker/run.sh, which sets UID and GID so build files in the repo are owned by you.
#
# MSVC is not redistributable: building this image downloads it from Microsoft and accepts the Visual Studio license
# (https://go.microsoft.com/fwlink/?LinkId=2086102).
FROM ubuntu:24.04

# winbind: Wine needs it for the MSVC tools that talk to each other over named pipes
RUN apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        ca-certificates cmake ninja-build git python3 msitools wine64 winbind procps && \
    rm -rf /var/lib/apt/lists/*

# Without its recommended packages, wine64 leaves its commands (wine64, wineserver) in /usr/lib/wine
ENV PATH=/usr/lib/wine:$PATH

# Pinned so the image is reproducible; vsdownload.py itself fetches the latest MSVC, as the windows-latest runner has
ARG MSVC_WINE_COMMIT=5dd115047b7ddcbb53cbc8b5b14163a20f4334fe
RUN git clone https://github.com/mstorsjo/msvc-wine.git /tmp/msvc-wine && \
    git -C /tmp/msvc-wine checkout --quiet "$MSVC_WINE_COMMIT" && \
    PYTHONUNBUFFERED=1 /tmp/msvc-wine/vsdownload.py --accept-license --dest /opt/msvc && \
    /tmp/msvc-wine/install.sh /opt/msvc && \
    rm -rf /tmp/msvc-wine /root/.wine

COPY Docker/msvc-wine-toolchain.cmake /opt/velyra/msvc-wine-toolchain.cmake

ENV PATH=/opt/msvc/bin/x64:$PATH \
    CMAKE_TOOLCHAIN_FILE=/opt/velyra/msvc-wine-toolchain.cmake \
    WINEDEBUG=-all

# Run as a user with the UID and GID of the host user. The image ships a user "ubuntu" that usually has UID 1000.
ARG UID=1000
ARG GID=1000
RUN userdel --remove ubuntu 2> /dev/null || true && \
    groupadd --non-unique --gid "$GID" velyra && \
    useradd --non-unique --create-home --uid "$UID" --gid "$GID" velyra
USER velyra

# Create the Wine prefix now rather than on every run. Wait for wineserver to exit so the prefix is written completely.
# Debug builds need the debug C and C++ runtimes, which Wine does not have. On Windows they come with Visual Studio.
RUN wine64 wineboot --init && \
    while pgrep wineserver > /dev/null; do sleep 1; done && \
    cp /opt/msvc/VC/Redist/MSVC/*/debug_nonredist/x64/Microsoft.VC*.DebugCRT/*.dll \
       "/opt/msvc/Windows Kits/10/bin/"*/x64/ucrt/ucrtbased.dll \
       "$HOME/.wine/drive_c/windows/system32/"

# Keep one wineserver running for the whole container, instead of starting one for every compiler call, and start the
# Wine background services (services.exe, ...) up front. Otherwise the first program run under Wine starts them, they
# inherit its output and keep it open after it exits, and CTest waits for that output to end forever.
ENTRYPOINT ["/bin/sh", "-c", "wineserver -p && wine64 wineboot > /dev/null 2>&1 < /dev/null && exec \"$@\"", "--"]
CMD ["bash"]
