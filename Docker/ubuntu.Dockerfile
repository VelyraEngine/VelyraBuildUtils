# Reference Linux platform: the Ubuntu release of the GitHub ubuntu-latest runner, with the packages CI installs.
# Build and run it with Docker/run.sh, which sets UID and GID so build files in the repo are owned by you.
FROM ubuntu:24.04

COPY ci/install-deps-linux.sh /tmp/install-deps-linux.sh
RUN bash /tmp/install-deps-linux.sh && \
    rm -rf /var/lib/apt/lists/* /tmp/install-deps-linux.sh

# Run as a user with the UID and GID of the host user. The image ships a user "ubuntu" that usually has UID 1000.
ARG UID=1000
ARG GID=1000
RUN userdel --remove ubuntu 2> /dev/null || true && \
    groupadd --non-unique --gid "$GID" velyra && \
    useradd --non-unique --create-home --uid "$UID" --gid "$GID" velyra
USER velyra
