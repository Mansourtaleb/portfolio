# Jenkins LTS (Java 21) + client Docker + Helm + plugins de base
# Version figée (tag + digest) : une mise à jour de Jenkins = un commit relu, jamais une surprise au rebuild
FROM jenkins/jenkins:2.580.3-lts-jdk21@sha256:161ec15b027ea80911256552191034bf2aaede1aa39dd06ca1fef60d9b585be5
USER root
# On récupère uniquement le binaire "docker" (client) depuis l'image officielle
COPY --from=docker:27-cli /usr/local/bin/docker /usr/local/bin/docker
# Helm, même version que sur le poste (passée avec --build-arg HELM_VERSION=vX.Y.Z)
ARG HELM_VERSION
RUN curl -fsSL "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" | tar -xz -C /tmp \
    && mv /tmp/linux-amd64/helm /usr/local/bin/helm && rm -rf /tmp/linux-amd64
# kubectl : Jenkins lit l'état du cluster pour attendre la synchronisation d'Argo CD
RUN curl -fsSLo /usr/local/bin/kubectl "https://dl.k8s.io/release/$(curl -fsSL https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" \
    && chmod +x /usr/local/bin/kubectl
USER jenkins
RUN jenkins-plugin-cli --plugins git workflow-aggregator docker-workflow pipeline-stage-view junit
