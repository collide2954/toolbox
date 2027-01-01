#!/usr/bin/env bash
# Build the release and the series of the last commit as an RPM in packaging/out: ./packaging/build.sh [JOBS]
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
jobs=${1:-3}
[[ $jobs =~ ^[1-9][0-9]*$ ]] || die "usage: ./packaging/build.sh [JOBS]"
cd "$here/.."

git diff --quiet HEAD || die "commit your changes first, because the RPM has only what is committed"
work=$(mktemp -d -p /var/tmp toolbox-build.XXXXXX)
trap 'rm -rf "$work"' EXIT
./source.sh "$work/source"
read -r version commit <release
patches=$(wc -l <patches/series)

echo "==> Preparing the build image. This takes a few minutes the first time"
image=$(podman build --quiet - <"$here/Containerfile")

# Only this step has a network. Go compares each module with its checksum in go.sum.
echo "==> Downloading the Go modules"
mkdir "$work/in" "$work/go" "$work/top" "$work/rpm"
podman run --rm --cap-drop=all --security-opt=no-new-privileges \
  --volume "$work/source/src:/src:ro,Z" --volume "$work/go:/go:Z" --workdir /src \
  --env GOMODCACHE=/go --env GOFLAGS=-modcacherw "$image" go mod download

# RPM gets the untouched release and the patch files, and applies them in the order of the series.
git archive --prefix="toolbox-$version/" --output="$work/in/toolbox-$version.tar" "$commit"
cp patches/series patches/*.patch "$here/toolbox.spec" "$work/in/"

# The container has no network, no capabilities and no view of the home folder. Its memory has a limit.
echo "==> Building toolbox $version with $patches patches"
podman run --rm --init --network=none --cap-drop=all --security-opt=no-new-privileges \
  --memory=3g --memory-swap=3g --oom-score-adj=1000 \
  --volume "$work/in:/in:ro,Z" --volume "$work/go:/go:Z" --volume "$work/top:/top:Z" --volume "$work/rpm:/rpm:Z" \
  --env SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)" --env GOMODCACHE=/go --env GOCACHE=/top/go --env GOPROXY=off \
  --env GOMAXPROCS="$jobs" \
  "$image" nice rpmbuild -bb --define "toolbox_version $version" --define "patch_count $patches" \
  --define "_smp_mflags -j$jobs" --define "_sourcedir /in" --define "_topdir /top" \
  --define "_rpmdir /rpm" /in/toolbox.spec >"$work/build.log" 2>&1 ||
  { tail -n 40 "$work/build.log"; cp "$work/build.log" /var/tmp/toolbox-build.log
    die "the build failed. The log is /var/tmp/toolbox-build.log"; }

rpm=$(cd "$work/rpm/x86_64" && echo toolbox-*.rpm)
[ -f "$work/rpm/x86_64/$rpm" ] || die "expected one RPM and got: $rpm"
mkdir -p "$here/out"
rm -f "$here/out"/toolbox-*.rpm # the previous build
mv "$work/rpm/x86_64/$rpm" "$here/out/"
echo "==> Built packaging/out/$rpm"
