#!/usr/bin/env bash
set -euo pipefail

# ==============================
# Defconfig & Environment
# ==============================
KERNEL_NAME="${KERNEL_NAME:-Entropy-1.7-bitra}"
KERNEL_DEFCONFIG="vendor/kona-perf_defconfig vendor/oplus.config"
OUT_DIR="${OUT_DIR:-out}"
JOBS="${JOBS:-$(nproc --all)}"
CLEAN="${CLEAN:-0}"
DIR="$PWD"

export ARCH=arm64
export SUBARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-
export CLANG_TRIPLE=aarch64-linux-gnu-

# Toolchain path (override with CLANG_PATH=/path/to/clang/bin ./build.sh)
CLANG_PATH="${CLANG_PATH:-$HOME/clang/bin}"
if [ -d "$CLANG_PATH" ]; then
  export PATH="$CLANG_PATH:$PATH"
fi

if ! command -v clang >/dev/null 2>&1; then
  echo "ERROR: clang not found in PATH (checked CLANG_PATH=$CLANG_PATH)"
  echo "Set CLANG_PATH=/path/to/clang/bin and re-run ./build.sh"
  exit 1
fi

for tool in zip python3 make; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "ERROR: required tool '$tool' not found in PATH"
    exit 1
  fi
done

# Build info (override via env if desired)
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-Subodhkr360}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-Entropy}"

# LLVM flags
MAKE_ARGS=(
  "O=$OUT_DIR"
  ARCH=arm64
  CC=clang
  CLANG_TRIPLE=aarch64-linux-gnu-
  CROSS_COMPILE=aarch64-linux-gnu-
  LD=ld.lld
  HOSTLD=ld.lld
  LLVM=1
  LLVM_IAS=1
)

cleanup_ak3() {
  rm -f "$DIR/anykernel/Image" "$DIR/anykernel/dtb" "$DIR/anykernel/dtbo.img"
}
trap cleanup_ak3 EXIT

if [ "$CLEAN" = "1" ]; then
  echo "Cleaning $OUT_DIR/ ..."
  rm -rf "$OUT_DIR"
fi

echo
echo "Building $KERNEL_NAME using: $KERNEL_DEFCONFIG"
echo "Clang: $(command -v clang) ($($(command -v clang) --version | head -n1))"
echo "Jobs:  $JOBS"
echo

# ==============================
# Defconfig & Compile
# ==============================
# shellcheck disable=SC2086
make "${MAKE_ARGS[@]}" $KERNEL_DEFCONFIG

# Build Image and dtbs first so arch/arm64/boot/Makefile finds all generated
# .dtb/.dtbo files when packing dtb and dtbo.img below.
make "${MAKE_ARGS[@]}" -j"$JOBS" Image dtbs
make "${MAKE_ARGS[@]}" -j"$JOBS" dtb dtbo.img

# ==============================
# Package AnyKernel3 ZIP
# ==============================
cleanup_ak3

BOOT_OUT="$OUT_DIR/arch/arm64/boot"
if [ ! -f "$BOOT_OUT/Image" ]; then
  echo "ERROR: $BOOT_OUT/Image not found!"
  exit 1
fi
cp "$BOOT_OUT/Image" "$DIR/anykernel/"
echo "Copied Image"

if [ -f "$BOOT_OUT/dtb" ]; then
  cp "$BOOT_OUT/dtb" "$DIR/anykernel/"
  echo "Copied dtb"
else
  echo "WARNING: $BOOT_OUT/dtb not found, skipping"
fi

if [ -f "$BOOT_OUT/dtbo.img" ]; then
  cp "$BOOT_OUT/dtbo.img" "$DIR/anykernel/"
  echo "Copied dtbo.img"
else
  echo "WARNING: $BOOT_OUT/dtbo.img not found, skipping"
fi

ZIP_NAME="${KERNEL_NAME}-$(date +"%Y%m%d-%H%M").zip"
mkdir -p "$OUT_DIR"
rm -f "$OUT_DIR/${KERNEL_NAME}-"*.zip

(
  cd "$DIR/anykernel"
  zip -r9 "$DIR/$OUT_DIR/$ZIP_NAME" . \
    -x ".git*" "README.md" "LICENSE" "patch/placeholder" "*.zip" >/dev/null
)

echo
echo "Build complete!"
echo "AnyKernel3 ZIP: $DIR/$OUT_DIR/$ZIP_NAME"
echo
