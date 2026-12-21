# Download recipes use `set -eu -o pipefail` to abort on the first failed
# step; pin the shell to bash because pipefail is not POSIX and /bin/sh may
# be dash. Artifacts are staged in temporary directories and moved into
# their cached locations only after their checksums and contents verify.
SHELL := /bin/bash

# Architecture detection for multi-arch builds
UNAME_ARCH := $(shell uname -m)
ifeq ($(UNAME_ARCH),x86_64)
    BINARY_ARCH := amd64
else ifeq ($(UNAME_ARCH),aarch64)
    BINARY_ARCH := arm64
else
    BINARY_ARCH := $(UNAME_ARCH)
endif

include versions.env

OCP_MIRROR := https://mirror.openshift.com/pub/openshift-v4

# Dynamic OpenShift installer targets
OCP_VERSIONS := $(shell seq $(OCP_VERSION_MIN) $(OCP_VERSION_MAX))

define ocp-install-target
get-openshift-install-4$(1):
	@if [ -s openshift-install-4$(1) ]; then \
		echo "openshift-install-4$(1): cached"; \
	else \
		set -eu -o pipefail; \
		tmpdir=$$$$(mktemp -d .openshift-install-4$(1).XXXXXX); \
		trap 'rm -rf "$$$$tmpdir"' EXIT; \
		wget -nv --retry-connrefused --tries=3 $(OCP_MIRROR)/multi/clients/ocp/stable-4.$(1)/$$(BINARY_ARCH)/sha256sum.txt -O $$$$tmpdir/sha256sum.txt; \
		wget -nv --retry-connrefused --tries=3 $(OCP_MIRROR)/multi/clients/ocp/stable-4.$(1)/$$(BINARY_ARCH)/openshift-install-linux.tar.gz -O $$$$tmpdir/openshift-install-linux.tar.gz; \
		( cd $$$$tmpdir && grep 'openshift-install-linux.tar.gz' sha256sum.txt | sed -E 's#^([[:xdigit:]]+)[[:space:]]+.*openshift-install-linux.tar.gz$$$$#\1  openshift-install-linux.tar.gz#' | sha256sum -c - ); \
		tar -xzf $$$$tmpdir/openshift-install-linux.tar.gz -C $$$$tmpdir openshift-install; \
		test -s $$$$tmpdir/openshift-install; \
		mv $$$$tmpdir/openshift-install openshift-install-4$(1); \
		rm -rf $$$$tmpdir; \
		trap - EXIT; \
	fi
endef

$(foreach ver,$(OCP_VERSIONS),$(eval $(call ocp-install-target,$(ver))))

OCP_TARGETS := $(foreach ver,$(OCP_VERSIONS),get-openshift-install-4$(ver))

# The global stable channel no longer carries oc-mirror; follow the newest
# 4.x channel supported by this image instead.
OC_MIRROR_CHANNEL := stable-4.$(OCP_VERSION_MAX)

get-vma:
	echo "Not implemented"
	# wget https://github.com/VictoriaMetrics/VictoriaMetrics/releases/download/v1.115.0/vmutils-linux-$(BINARY_ARCH)-v1.115.0.tar.gz -O vmutils.tar.gz
	# tar -xvzf ./vmutils.tar.gz
	# mv vmagent-prod vmagent
	# rm *-prod vmutils.tar.gz
get-node:
	echo "Not implemented"
	# wget https://github.com/prometheus/node_exporter/releases/download/v1.9.1/node_exporter-1.9.1.linux-$(BINARY_ARCH).tar.gz -O node-exporter.tar.gz
	# tar -xvzf ./node-exporter.tar.gz
	# mv node_exporter-1.9.1.linux-$(BINARY_ARCH)/node_exporter node_exporter
	# rm -r node-exporter.tar.gz node_exporter-1.9.1.linux-$(BINARY_ARCH)

get-direnv:
	@if [ -s direnv ]; then \
		echo "direnv: cached"; \
	else \
		set -eu -o pipefail; \
		tmpdir=$$(mktemp -d .direnv.XXXXXX); \
		trap 'rm -rf "$$tmpdir"' EXIT; \
		wget -nv --retry-connrefused --tries=3 https://github.com/direnv/direnv/releases/download/v$(DIRENV_VERSION)/direnv.linux-$(BINARY_ARCH) -O $$tmpdir/direnv; \
		EXPECTED=""; \
		for i in 1 2 3; do \
			EXPECTED=$$(curl -sf --retry 3 "https://api.github.com/repos/direnv/direnv/releases/tags/v$(DIRENV_VERSION)" | jq -r '.assets[] | select(.name == "direnv.linux-$(BINARY_ARCH)") | .digest' | sed 's/sha256://') || true; \
			[ -n "$$EXPECTED" ] && break; \
			echo "direnv: retrying GitHub API (attempt $$i)..."; \
			sleep 5; \
		done; \
		if [ -z "$$EXPECTED" ]; then echo "direnv: failed to fetch checksum from GitHub API" >&2; exit 1; fi; \
		echo "$$EXPECTED  $$tmpdir/direnv" | sha256sum -c -; \
		chmod +x $$tmpdir/direnv; \
		test -s $$tmpdir/direnv; \
		mv $$tmpdir/direnv direnv; \
		rm -rf $$tmpdir; \
		trap - EXIT; \
	fi

# OC and kubectl (latest stable)
get-oc:
	@if [ -s oc ] && [ -s kubectl ]; then \
		echo "oc/kubectl: cached"; \
	else \
		set -eu -o pipefail; \
		tmpdir=$$(mktemp -d .oc.XXXXXX); \
		trap 'rm -rf "$$tmpdir"' EXIT; \
		wget -nv --retry-connrefused --tries=3 $(OCP_MIRROR)/$(UNAME_ARCH)/clients/ocp/stable/sha256sum.txt -O $$tmpdir/sha256sum.txt; \
		wget -nv --retry-connrefused --tries=3 $(OCP_MIRROR)/$(UNAME_ARCH)/clients/ocp/stable/openshift-client-linux.tar.gz -O $$tmpdir/oc.tar.gz; \
		( cd $$tmpdir && grep 'openshift-client-linux.tar.gz' sha256sum.txt | sed -E 's#^([[:xdigit:]]+)[[:space:]]+.*openshift-client-linux.tar.gz$$#\1  oc.tar.gz#' | sha256sum -c - ); \
		tar -xzf $$tmpdir/oc.tar.gz -C $$tmpdir oc kubectl; \
		test -s $$tmpdir/oc; \
		test -s $$tmpdir/kubectl; \
		mv $$tmpdir/oc $$tmpdir/kubectl .; \
		rm -rf $$tmpdir; \
		trap - EXIT; \
	fi

# Gomplate binary
get-gomplate:
	@if [ -s gomplate ]; then \
		echo "gomplate: cached"; \
	else \
		set -eu -o pipefail; \
		tmpdir=$$(mktemp -d .gomplate.XXXXXX); \
		trap 'rm -rf "$$tmpdir"' EXIT; \
		wget -nv --retry-connrefused --tries=3 https://github.com/hairyhenderson/gomplate/releases/download/v$(GOMPLATE_VERSION)/gomplate_linux-$(BINARY_ARCH) -O $$tmpdir/gomplate; \
		wget -nv --retry-connrefused --tries=3 https://github.com/hairyhenderson/gomplate/releases/download/v$(GOMPLATE_VERSION)/checksums-v$(GOMPLATE_VERSION)_sha256.txt -O $$tmpdir/gomplate-checksums.txt; \
		( cd $$tmpdir && grep 'gomplate_linux-$(BINARY_ARCH)' gomplate-checksums.txt | sed -E 's#^([[:xdigit:]]+)[[:space:]]+.*gomplate_linux-$(BINARY_ARCH)$$#\1  gomplate#' | sha256sum -c - ); \
		chmod +x $$tmpdir/gomplate; \
		test -s $$tmpdir/gomplate; \
		mv $$tmpdir/gomplate gomplate; \
		rm -rf $$tmpdir; \
		trap - EXIT; \
	fi

# oc-mirror v2
# The published archive name varies (RHEL 9 vs generic), so its checksum is
# extracted with awk instead of the fixed-name sed pipeline used above.
get-oc-mirror:
	@if [ -s oc-mirror ]; then \
		echo "oc-mirror: cached"; \
	else \
		set -eu -o pipefail; \
		tmpdir=$$(mktemp -d .oc-mirror.XXXXXX); \
		trap 'rm -rf "$$tmpdir"' EXIT; \
		wget -nv --retry-connrefused --tries=3 $(OCP_MIRROR)/$(UNAME_ARCH)/clients/ocp/$(OC_MIRROR_CHANNEL)/sha256sum.txt -O $$tmpdir/sha256sum.txt; \
		if grep -q 'oc-mirror\.rhel9\.tar\.gz[[:space:]]*$$' $$tmpdir/sha256sum.txt; then \
			archive=oc-mirror.rhel9.tar.gz; \
		else \
			archive=oc-mirror.tar.gz; \
		fi; \
		wget -nv --retry-connrefused --tries=3 $(OCP_MIRROR)/$(UNAME_ARCH)/clients/ocp/$(OC_MIRROR_CHANNEL)/$$archive -O $$tmpdir/oc-mirror.tar.gz; \
		( cd $$tmpdir && EXPECTED=$$(awk -v archive="$$archive" '{name=$$2; sub(/^.*\//, "", name); if (name == archive) {print $$1; exit}}' sha256sum.txt); if [ -z "$$EXPECTED" ]; then echo "oc-mirror: no checksum for $$archive" >&2; exit 1; fi; echo "$$EXPECTED  oc-mirror.tar.gz" | sha256sum -c - ); \
		tar -xzf $$tmpdir/oc-mirror.tar.gz -C $$tmpdir oc-mirror; \
		test -s $$tmpdir/oc-mirror; \
		mv $$tmpdir/oc-mirror oc-mirror; \
		rm -rf $$tmpdir; \
		trap - EXIT; \
	fi

# Cosign
get-cosign:
	@if [ -s cosign ]; then \
		echo "cosign: cached"; \
	else \
		set -eu -o pipefail; \
		tmpdir=$$(mktemp -d .cosign.XXXXXX); \
		trap 'rm -rf "$$tmpdir"' EXIT; \
		wget -nv --retry-connrefused --tries=3 https://github.com/sigstore/cosign/releases/download/v$(COSIGN_VERSION)/cosign-linux-$(BINARY_ARCH) -O $$tmpdir/cosign; \
		wget -nv --retry-connrefused --tries=3 https://github.com/sigstore/cosign/releases/download/v$(COSIGN_VERSION)/cosign_checksums.txt -O $$tmpdir/cosign-checksums.txt; \
		( cd $$tmpdir && grep 'cosign-linux-$(BINARY_ARCH)$$' cosign-checksums.txt | sed -E 's#^([[:xdigit:]]+)[[:space:]]+.*cosign-linux-$(BINARY_ARCH)$$#\1  cosign#' | sha256sum -c - ); \
		chmod +x $$tmpdir/cosign; \
		test -s $$tmpdir/cosign; \
		mv $$tmpdir/cosign cosign; \
		rm -rf $$tmpdir; \
		trap - EXIT; \
	fi

# ArgoCD CLI
get-argocd:
	@if [ -s argocd ]; then \
		echo "argocd: cached"; \
	else \
		set -eu -o pipefail; \
		tmpdir=$$(mktemp -d .argocd.XXXXXX); \
		trap 'rm -rf "$$tmpdir"' EXIT; \
		wget -nv --retry-connrefused --tries=3 https://github.com/argoproj/argo-cd/releases/download/v$(ARGOCD_VERSION)/argocd-linux-$(BINARY_ARCH) -O $$tmpdir/argocd; \
		wget -nv --retry-connrefused --tries=3 https://github.com/argoproj/argo-cd/releases/download/v$(ARGOCD_VERSION)/cli_checksums.txt -O $$tmpdir/argocd-checksums.txt; \
		( cd $$tmpdir && grep 'argocd-linux-$(BINARY_ARCH)$$' argocd-checksums.txt | sed -E 's#^([[:xdigit:]]+)[[:space:]]+.*argocd-linux-$(BINARY_ARCH)$$#\1  argocd#' | sha256sum -c - ); \
		chmod +x $$tmpdir/argocd; \
		test -s $$tmpdir/argocd; \
		mv $$tmpdir/argocd argocd; \
		rm -rf $$tmpdir; \
		trap - EXIT; \
	fi

get-deps: get-direnv $(OCP_TARGETS) get-oc get-oc-mirror get-gomplate get-cosign get-argocd

clean:
	rm -f direnv oc kubectl oc-mirror gomplate cosign argocd openshift-install-4*

verify:
	cosign verify \
		--key containers-policy/cosign.pub \
		quay.io/rh-ee-chbutler/rhel-dev:prod

dev:
	go install github.com/hairyhenderson/gomplate/v4/cmd/gomplate@latest

toml:
	gomplate -f config.toml.tmpl -o config.toml

iso: toml
	rm -rf output
	mkdir output
	podman pull quay.io/rh-ee-chbutler/rhel-dev:latest
	podman pull registry.redhat.io/rhel10/bootc-image-builder:latest
	podman run --rm -it --privileged --pull=newer --security-opt label=type:unconfined_t -v /var/lib/containers/storage:/var/lib/containers/storage -v $(CURDIR)/config.toml:/config.toml -v $(CURDIR)/output:/output registry.redhat.io/rhel10/bootc-image-builder:latest --type iso quay.io/rh-ee-chbutler/rhel-dev:latest


qcow: toml
	rm -rf output
	mkdir output
	podman pull quay.io/rh-ee-chbutler/rhel-dev:latest
	podman pull registry.redhat.io/rhel10/bootc-image-builder:latest
	podman run \
			--rm \
			-it \
			--privileged \
			--pull=newer \
			--security-opt label=type:unconfined_t \
			-v $(CURDIR)/config.toml:/config.toml:ro \
			-v $(CURDIR)/output:/output \
			-v /var/lib/containers/storage:/var/lib/containers/storage \
			registry.redhat.io/rhel10/bootc-image-builder:latest \
			--local \
			--type qcow2 \
			quay.io/rh-ee-chbutler/rhel-dev:latest
