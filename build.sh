#!/bin/sh
# build.sh: the Nintendo Switch (Erista) kernel, from l4t-community's linux-nx at the
# commit BASE names plus patches/, as the files a boot needs.
#
#   ./build.sh                 into ./out
#   OUT=/path JOBS=8 ./build.sh
#
# Needs git, make, clang and ld.lld (LLVM=1), and on an x86 host an arm64 cross
# toolchain (CROSS_COMPILE=aarch64-linux-gnu- also covers the binutils the
# kernel calls). The CI builds natively on an arm64 runner.
set -eu

umask 022

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
read -r repo commit branch < "$here/BASE"
work=${WORK:-"$here/work"}
out=${OUT:-"$here/out"}
jobs=${JOBS:-$(nproc)}
llvm=${LLVM_SUFFIX:--18}
export SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-1795833600}
export KBUILD_BUILD_TIMESTAMP="@$SOURCE_DATE_EPOCH"
export KBUILD_BUILD_USER=linux-nx
export KBUILD_BUILD_HOST=github

src=$work/linux
mkdir -p "$work" "$out"
if [ ! -d "$src/.git" ]; then
  git init -q "$src"
  git -C "$src" remote add origin "$repo"
fi
if [ "$(git -C "$src" rev-parse -q --verify HEAD 2>/dev/null || true)" != "$commit" ]; then
  git -C "$src" fetch -q --depth 1 origin "$commit"
fi
git -C "$src" checkout -q --force --detach "$commit"
# Back to the base: files a patch added go, ignored build output stays.
git -C "$src" reset -q --hard "$commit"
git -C "$src" clean -q -fd

# Patches stack in file-name order; each is checked against the tree with the
# ones before it applied.
for patch in "$here"/patches/*.patch; do
  git -C "$src" apply --check "$patch"
  git -C "$src" apply "$patch"
done

make_args="ARCH=arm64 LLVM=$llvm"
[ -z "${CROSS_COMPILE:-}" ] || make_args="$make_args CROSS_COMPILE=$CROSS_COMPILE"
# shellcheck disable=SC2086
kmake() { make -C "$src" $make_args "$@"; }

kmake nintendo_switch_defconfig
# The defconfig builds the shared-GPIO proxy as a module. GPIO V1 drives both
# lcd-bl-en and the backlight, so without the proxy built in neither gets it
# and the display controller defers forever.
"$src/scripts/config" --file "$src/.config" -e GPIO_SHARED_PROXY
kmake olddefconfig
grep -q '^CONFIG_GPIO_SHARED_PROXY=y$' "$src/.config" || {
  printf 'GPIO_SHARED_PROXY is not built in.\n' >&2
  exit 1
}
kmake -j"$jobs" Image nvidia/tegra210-odin.dtb modules

release=$(kmake -s kernelrelease)
install -m 0644 "$src/arch/arm64/boot/Image" "$out/Image"
install -m 0644 "$src/arch/arm64/boot/dts/nvidia/tegra210-odin.dtb" "$out/tegra210-odin.dtb"
install -m 0644 "$src/.config" "$out/config-$release"

stage=$work/modules-stage
rm -rf "$stage"
kmake INSTALL_MOD_PATH="$stage" INSTALL_MOD_STRIP=1 modules_install > /dev/null
rm -f "$stage"/lib/modules/*/build "$stage"/lib/modules/*/source
tar -C "$stage" --owner=0 --group=0 --numeric-owner --sort=name \
  --mtime="@$SOURCE_DATE_EPOCH" -cf "$out/modules-$release.tar" lib
rm -rf "$stage"

{
  printf 'base: %s %s (%s)\n' "$repo" "$commit" "$branch"
  printf 'release: %s\n' "$release"
  printf 'patches:\n'
  for patch in "$here"/patches/*.patch; do
    printf '  %s  %s\n' "$(sha256sum "$patch" | cut -d ' ' -f 1)" "${patch##*/}"
  done
  [ -z "${GITHUB_SHA:-}" ] || printf 'built from: %s/%s@%s\n' "${GITHUB_SERVER_URL:-}" "${GITHUB_REPOSITORY:-}" "$GITHUB_SHA"
} > "$out/SOURCE"
(cd "$out" && sha256sum Image tegra210-odin.dtb config-* modules-*.tar SOURCE > SHA256SUMS)
printf 'Linux %s in %s\n' "$release" "$out"
