# Personal patches for toolbox

This branch has a series of patches and no source of toolbox. A script applies the series to an untouched release of
[containers/toolbox](https://github.com/containers/toolbox), and the result is for daily use on Fedora Silverblue.

| File | Content |
|:--|:--|
| `release` | The tag of the release and its commit |
| `patches/*.patch` | One change in each file, with its author |
| `patches/series` | The order of the patches |
| `release.sh` | Checks the tag of the release and the list of patches |
| `source.sh` | Writes the release into a new folder and applies the series |
| `packaging` | The build and the test of the package for the RPM Package Manager (RPM) |

**Never change the source directly.** Each change is a patch file in the series, also a fix from upstream.

## The patches

| Patch | Fault in 0.4 | With the patch |
|:--|:--|:--|
| 0001 | `toolbox run` returns 0 if a script exits with 127 ([containers/toolbox#657](https://github.com/containers/toolbox/issues/657)). | It returns 127. |
| 0002 | `rm` and `rmi` return 0 after an error. | They return 1. |
| 0003 | The reason is hidden if Podman cannot create, pull or start. | A line with the reason follows the error. |
| 0004 | `toolbox enter --distro arch` enters a Fedora container if no other exists. | It stops with an error. |
| 0005 | `create` rejects a D-Bus address that also has a globally unique identifier (GUID). | It accepts each address that has a path. |
| 0006 | No command works in a deleted directory. | All work, and `enter` starts in the home directory. |
| 0007 | After the host kills `p11-kit server`, containers find no CA certificates through `p11-kit`. | Toolbox starts the server again. |
| 0008 | A container runs until you stop it ([#114](https://github.com/containers/toolbox/issues/114)). If the terminal window closes, the command keeps running in the container ([#1400](https://github.com/containers/toolbox/issues/1400)). | The container stops after its last session, unless something else runs in it. The command ends with the window, unless `nohup` started it. |
| 0009 | The name is Toolbx in messages, manuals and the hostname, and toolbox elsewhere. | It is toolbox everywhere that a user reads it. |
| 0010 | All containers have the same hostname, so the prompt does not show which one it belongs to. | The hostname is the name of the container. |
| 0011 | No command renames a container. | `toolbox rename` does it, and the hostname follows at the next start. |

Patch 9 keeps the names that other programs or existing containers use: `/run/.toolbxenv`, the `toolbx-*` files in
`/etc` of a container, the `TOOLBX_*` variables for the tests, and addresses on the web. Put a new patch before it in the
series if upstream could take that patch.

## Build and install

The build needs `podman`, and it runs in containers. Only the preparation uses the network. It downloads the build image
and the Go modules, and Go compares each module with its checksum in `go.sum`. Two builds of a commit have the same bytes.

1. Build the last commit. The build uses three processor cores and at most 3 GB of memory:

   ```bash
   ./packaging/build.sh
   ```

2. Install the package over the one of Fedora, in an empty container:

   ```bash
   ./packaging/test.sh
   ```

3. Silverblue already has toolbox in its base image, so replace it there. Then restart the computer:

   ```bash
   rpm-ostree override replace ./packaging/out/toolbox-*.rpm
   ```

The same command replaces an older build. `rpm-ostree upgrade` keeps the package and does not update it. To go back to the
toolbox of Fedora, run this command and restart:

```bash
rpm-ostree override reset toolbox
```

Existing containers work with the package. At its next start, each one gets its own name as the hostname.

To build without a package, use the source directly. This needs Go, Meson, a C compiler, `go-md2man` and the headers of `libsubid`:

```bash
./source.sh /var/tmp/toolbox-source
meson setup /var/tmp/toolbox-build /var/tmp/toolbox-source
meson compile -C /var/tmp/toolbox-build
```

## Add a patch

1. Write the patched source into a new folder, as a Git repository for this work only:

   ```bash
   ./source.sh /var/tmp/toolbox-edit --edit
   ```

2. Change one thing there and add a test that fails without the change. If a manual in `doc` describes the old
   behavior, correct it too. Commit it with one line that names the change.
3. Write the commit as the next file of the series. This example is patch 13:

   ```bash
   git -C /var/tmp/toolbox-edit format-patch series --start-number 13 --text --zero-commit --no-signature --no-stat \
     --output-directory "$PWD/patches"
   ls patches/*.patch | sed 's#.*/##' >patches/series
   ```

4. Delete the folder, and commit the patch file here.

## Move to a new release

1. Put the tag and the commit of the new release in `release`.
2. Run `./source.sh`. It stops at the first patch that does not fit.
3. Correct that patch so that it fits the new source and its test still fails without it, or remove it and its line in `patches/series` if the release already has the change.
4. Repeat this until the full series fits. Then build and test.
