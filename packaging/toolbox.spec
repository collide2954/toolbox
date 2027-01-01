# build.sh sets toolbox_version and patch_count. The list of files follows the spec of Fedora.
# The binary keeps its symbols, so that a debugger can read a crash.
%global debug_package %{nil}
%global __brp_strip %{nil}
%global _build_id_links none
# The binary looks for libraries in /run/host, because it also runs inside the containers.
%global __brp_check_rpaths %{nil}
# The same commit gives the same bytes. build.sh sets SOURCE_DATE_EPOCH.
%global source_date_epoch_from_changelog 0
%global use_source_date_epoch_as_buildtime 1
%global clamp_mtime_to_source_date_epoch 1
%global _buildhost localhost
# Link-time optimization and the record of the compiler flags put random names into the debug information.
%global _lto_cflags %{nil}

Name:           toolbox
Version:        %{toolbox_version}
Release:        %{patch_count}.patched%{?dist}
Summary:        Tool for interactive command line environments, with personal patches
License:        Apache-2.0
URL:            https://github.com/collide2954/toolbox
Source0:        toolbox-%{version}.tar

Requires:       containers-common
Requires:       flatpak-session-helper
Requires:       podman >= 1.6.4
Requires:       shadow-utils-subid%{?_isa} >= 4.20.0
Recommends:     fuse-overlayfs
Recommends:     p11-kit-server
Recommends:     skopeo

%description
Toolbox creates containers for work on the command line, with access to the home folder, the
display and the devices of the host. This package is an untouched release with a series of
personal patches. It replaces the package of Fedora.

%patchlist
%include %{_sourcedir}/series

%prep
%autosetup -p1

%build
# Fedora sets these flags with a patch. CGO_LDFLAGS must not have "-z now", see src/go-build-wrapper.
export CGO_CFLAGS="%{optflags} -gno-record-gcc-switches" CGO_LDFLAGS='-Wl,-z,relro'
export GOFLAGS='-buildmode=pie -buildvcs=false'
# The build makes the completions with toolbox, which asks for this variable in any container.
export TOOLBOX_PATH=%{_bindir}/toolbox
%meson \
    -Dfish_completions_dir=%{_datadir}/fish/vendor_completions.d \
    -Dprofile_dir=%{_sysconfdir}/profile.d \
    -Dtmpfiles_dir=%{_tmpfilesdir} \
    -Dzsh_completions_dir=%{_datadir}/zsh/site-functions
%meson_build

%install
%meson_install
# The system tests of upstream
rm -r %{buildroot}%{_datadir}/toolbox

%check
# The usual limit of 30 seconds is too short on a busy computer.
%meson_test --timeout-multiplier 10

%files
%license COPYING
%doc NEWS README.md
%{_bindir}/toolbox
%{_mandir}/man1/toolbox.1*
%{_mandir}/man1/toolbox-*.1*
%{_mandir}/man5/toolbox.conf.5*
%config(noreplace) %{_sysconfdir}/containers/toolbox.conf
%{_sysconfdir}/profile.d/toolbox.sh
%{_tmpfilesdir}/toolbox.conf
%{_datadir}/bash-completion/completions/toolbox.bash
%{_datadir}/fish/vendor_completions.d/toolbox.fish
%{_datadir}/zsh/site-functions/_toolbox
