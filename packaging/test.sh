#!/usr/bin/env bash
# Install the RPM from packaging/out over the package of Fedora, in an empty Fedora container.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
rpm=$(cd "$here/out" 2>/dev/null && echo toolbox-*.rpm)
[ -f "$here/out/$rpm" ] || die "no RPM in packaging/out. Run: ./packaging/build.sh"

context=$(mktemp -d -p /var/tmp)
trap 'rm -rf "$context"' EXIT
cp --reflink=auto "$here/out/$rpm" "$context/toolbox.rpm"
cat >"$context/check.sh" <<'CHECK'
set -eu
rpm --verify toolbox
systemd-tmpfiles --create /usr/lib/tmpfiles.d/toolbox.conf
export TOOLBOX_PATH=/usr/bin/toolbox
toolbox --version
for page in /usr/share/man/man[15]/toolbox*; do
  test -s "$page"
  ! zgrep --with-filename Toolbx "$page" || exit 1
done
CHECK

echo "==> Installing $rpm over the package of Fedora"
image=$(
  {
    grep '^FROM ' "$here/Containerfile"
    echo 'RUN dnf --repo=fedora --setopt=install_weak_deps=False install -y gzip toolbox >/dev/null'
    echo 'COPY toolbox.rpm check.sh /'
    # The image of Fedora leaves out manuals, unless tsflags is empty.
    echo 'RUN dnf --repo=fedora --setopt=install_weak_deps=False --setopt=tsflags= install -y /toolbox.rpm >/dev/null'
  } | podman build --quiet --file - "$context"
)

echo "==> Checking the files, the version and the manuals"
podman run --rm --init --network=none "$image" bash /check.sh
echo "==> The package works"
