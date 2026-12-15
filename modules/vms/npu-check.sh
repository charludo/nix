ok() { printf '  \e[32mok\e[0m   %s\n' "$1"; }
bad() { printf '  \e[31mFAIL\e[0m %s\n' "$1"; failed=1; }
failed=0

echo "PCI device (class 1200, processing accelerator)"
if dev=$(lspci -nnk -d ::1200 | grep -A3 -i "8086"); [ -n "$dev" ]; then
  ok "$(head -1 <<<"$dev")"
  if grep -q "Kernel driver in use: intel_vpu" <<<"$dev"; then ok "bound to intel_vpu"; else bad "not bound to intel_vpu"; fi
else
  bad "no Intel NPU on the PCI bus (passthrough missing?)"
fi

echo "Kernel driver and firmware"
if [ -d /sys/module/intel_vpu ]; then ok "intel_vpu loaded (force_snoop=$(cat /sys/module/intel_vpu/parameters/force_snoop))"; else bad "intel_vpu not loaded"; fi
fw=$(journalctl -k -b --no-pager | grep -E 'intel_vpu .*Firmware: ' | tail -1 || true)
if [ -n "$fw" ]; then ok "firmware loaded: ${fw##*Firmware: }"; else bad "intel_vpu loaded no firmware in this boot"; fi
if journalctl -k -b --no-pager | grep -q 'Initialized intel_vpu'; then ok "intel_vpu initialized the NPU"; else bad "intel_vpu did not initialize the NPU"; fi
while read -r l; do bad "$l"; done < <(journalctl -k -b --no-pager | grep -iE 'intel_vpu|ivpu' | grep -iE 'error|fail|timeout' | tail -3 || true)

echo "Device node"
if [ -e /dev/accel/accel0 ]; then ok "$(stat -c '/dev/accel/accel0 %U:%G %a' /dev/accel/accel0)"; else bad "/dev/accel/accel0 missing"; fi

echo "Intel driver self-tests"
if npu-kmd-test --gtest_filter='Device.*' >/tmp/npu-kmd-test.log 2>&1; then ok "npu-kmd-test Device.*"; else bad "npu-kmd-test Device.* (see /tmp/npu-kmd-test.log)"; fi
if npu-umd-test --config none --gtest_filter='*Device*' >/tmp/npu-umd-test.log 2>&1; then ok "npu-umd-test (generic scope, *Device*)"; else bad "npu-umd-test (see /tmp/npu-umd-test.log)"; fi

echo "OpenVINO"
python3 "$NPU_CHECK_PY" || failed=1

if [ "$failed" = 0 ]; then
  echo "NPU ready."
else
  echo "NPU not ready, see FAIL lines above."
  exit 1
fi
