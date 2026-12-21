import sys
import time

import numpy as np
import openvino as ov
import openvino.opset13 as ops

core = ov.Core()
print("  devices:", core.available_devices)
if "NPU" not in core.available_devices:
    print("  \033[31mFAIL\033[0m OpenVINO sees no NPU")
    sys.exit(1)
print("  \033[32mok\033[0m  ", core.get_property("NPU", "FULL_DEVICE_NAME"))

# A small matmul compiled for the NPU, checked against the CPU.
x = ops.parameter([1, 256], np.float32)
w = ops.constant(
    np.random.default_rng(0).standard_normal((256, 256)).astype(np.float32)
)
model = ov.Model([ops.matmul(x, w, False, False)], [x])
inp = np.random.default_rng(1).standard_normal((1, 256)).astype(np.float32)
t = time.perf_counter()
npu = core.compile_model(model, "NPU")([inp])[0]
cpu = core.compile_model(model, "CPU")([inp])[0]
err = float(np.max(np.abs(npu - cpu)) / (np.max(np.abs(cpu)) + 1e-9))
status = "\033[32mok\033[0m  " if err < 0.05 else "\033[31mFAIL\033[0m"
print(
    f"  {status} matmul on NPU matches CPU (rel. error {err:.4f}, {1000 * (time.perf_counter() - t):.0f} ms incl. compile)"
)
if err >= 0.05:
    sys.exit(1)
