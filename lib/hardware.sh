# shellcheck shell=bash
# Print the native driver for each GPU vendor. Steam adds the lib32 packages.
detect_vulkan_drivers() {
  local gpus
  gpus="$(lspci 2>/dev/null | grep -E 'VGA compatible|3D controller|Display controller' || true)"
  # Case-sensitive on purpose: "ATI" would also match "CorporATIon".
  if grep -qE 'Advanced Micro Devices|\[AMD/ATI\]|\[AMD\]' <<<"$gpus"; then
    printf '%s\n' vulkan-radeon
  fi
  if grep -q 'Intel Corporation' <<<"$gpus"; then
    printf '%s\n' vulkan-intel
  fi
  if grep -q 'NVIDIA' <<<"$gpus"; then
    printf '%s\n' nvidia-utils
  fi
}
