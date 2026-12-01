# syntax=docker/dockerfile:1.7
#
# typo3-kate CI image: ./kate and its tools, to build and deploy a site from
# its own repository (GitLab CI, see Documentation/guide/gitlab-ci.md).
# Builds site images with the job's Docker daemon (docker:dind or the host's).
#
# Build:   docker buildx build -f docker/ci.Dockerfile -t typo3-kate-ci .
# Use:     kate deploy --site-dir .   (in the site repository's checkout)
#
# Tool versions: bump the version and both checksums together, from
#   kubectl  https://dl.k8s.io/release/v<version>/bin/linux/<arch>/kubectl.sha256
#            (the minor of k3s' stable channel, k3s_channel in kate-infrastructure)
#   helm     https://get.helm.sh/helm-v<version>-linux-<arch>.tar.gz.sha256sum
#   yq       https://github.com/mikefarah/yq/releases/download/v<version>/checksums-bsd
#   gum      https://github.com/charmbracelet/gum/releases/download/v<version>/checksums.txt
FROM docker:29-cli

ARG TARGETARCH
ARG KUBECTL_VERSION=1.37.3
ARG KUBECTL_SHA256_AMD64=9a1b55af2795b25dd288dbef62387db9b5530087ab918d28c6ad067f2e3cb07c
ARG KUBECTL_SHA256_ARM64=da160b41491cc5c5e575d78bb665810fb900f70fad666d834094b24ec56d304f
ARG HELM_VERSION=4.3.2
ARG HELM_SHA256_AMD64=d1c0278d46beab79582d7e50f5b3dc206944ba8e577cde618513fd07daa53983
ARG HELM_SHA256_ARM64=df31cb61680ef728f82c770e5280dd565617bee6b039d37e85c677288be4bbb0
ARG YQ_VERSION=4.54.3
ARG YQ_SHA256_AMD64=129534601871538efe0ba4c5e62a34fb1d5f469bcb975c4fddeb467d82974973
ARG YQ_SHA256_ARM64=89f69310b61b68d1245065a1241d1fc843f7a36cd6103ffd77ad987613bd1b67
ARG GUM_VERSION=2.0.2
ARG GUM_SHA256_AMD64=d842e06d93dbed90af48cb8dd10698db6f22e331fc40346bb37bbc753109edc2
ARG GUM_SHA256_ARM64=8ebf8b54ec1e8c81f2bb58b59ff9b70998186a4d11375f0cf357b80e0ccfa1d5

# coreutils: ./kate uses GNU date -d; tar: the --exclude of ./kate's site copy
RUN apk add --no-cache bash coreutils curl git jq openssh-client openssl tar

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
RUN case "${TARGETARCH}" in \
      amd64) gum_arch=x86_64; kubectl_sha="${KUBECTL_SHA256_AMD64}"; helm_sha="${HELM_SHA256_AMD64}"; yq_sha="${YQ_SHA256_AMD64}"; gum_sha="${GUM_SHA256_AMD64}" ;; \
      arm64) gum_arch=arm64; kubectl_sha="${KUBECTL_SHA256_ARM64}"; helm_sha="${HELM_SHA256_ARM64}"; yq_sha="${YQ_SHA256_ARM64}"; gum_sha="${GUM_SHA256_ARM64}" ;; \
      *) echo "unsupported architecture ${TARGETARCH}" >&2; exit 1 ;; \
    esac \
    && cd /tmp \
    && curl -fsSLo kubectl "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl" \
    && echo "${kubectl_sha}  kubectl" | sha256sum -c - \
    && install kubectl /usr/local/bin/kubectl \
    && curl -fsSLo helm.tar.gz "https://get.helm.sh/helm-v${HELM_VERSION}-linux-${TARGETARCH}.tar.gz" \
    && echo "${helm_sha}  helm.tar.gz" | sha256sum -c - \
    && tar xzf helm.tar.gz && install "linux-${TARGETARCH}/helm" /usr/local/bin/helm \
    && curl -fsSLo yq "https://github.com/mikefarah/yq/releases/download/v${YQ_VERSION}/yq_linux_${TARGETARCH}" \
    && echo "${yq_sha}  yq" | sha256sum -c - \
    && install yq /usr/local/bin/yq \
    && gum_dir="gum_${GUM_VERSION}_Linux_${gum_arch}" \
    && curl -fsSLo gum.tar.gz "https://github.com/charmbracelet/gum/releases/download/v${GUM_VERSION}/${gum_dir}.tar.gz" \
    && echo "${gum_sha}  gum.tar.gz" | sha256sum -c - \
    && tar xzf gum.tar.gz && install "${gum_dir}/gum" /usr/local/bin/gum \
    && rm -rf /tmp/*

# What ./kate deploy reads besides the site (docker/ci.Dockerfile.dockerignore)
WORKDIR /opt/kate
COPY kate ./
COPY k8s/ k8s/
COPY docker/ docker/
COPY config/system/ config/system/
COPY packages/ packages/
# kate is a command everywhere, also in login shells (Alpine's /etc/profile resets PATH)
RUN mkdir -p projects && chmod 755 kate && ln -s /opt/kate/kate /usr/local/bin/kate

ENTRYPOINT []
CMD ["kate", "help"]
