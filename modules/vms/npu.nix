{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.vm.hardware.npu;

  # The check only needs the OpenVINO runtime.
  python = pkgs.python3.withPackages (p: [
    p.numpy
    p.openvino
  ]);

  # Run as root after passing the NPU through: `sudo npu-check`.
  npu-check = pkgs.writeShellApplication {
    name = "npu-check";
    runtimeInputs = [
      pkgs.pciutils
      pkgs.systemd
      pkgs.intel-npu-driver.validation
      python
    ];
    runtimeEnv.NPU_CHECK_PY = ./npu-check.py;
    text = ''
      # Level Zero loader, NPU driver and its graph compiler live here.
      export LD_LIBRARY_PATH=${pkgs.addDriverRunpath.driverLink}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}

    ''
    + builtins.readFile ./npu-check.sh;
  };
in
{
  options.vm.hardware.npu = {
    enable = lib.mkEnableOption "Intel NPU passthrough support for VMs";

    pciAddress = lib.mkOption {
      type = lib.types.str;
      default = "0000:00:0b.0";
      description = ''
        Host PCI address of the NPU (Intel Core Ultra: usually 00:0b.0). Only
        used for the image's initial Proxmox config; an existing VM needs
        `qm set <id> --hostpci2 <address>,pcie=1` on the host.
      '';
    };

    fullSpeed = lib.mkEnableOption ''
      the NPU at full clock right away. By default it suspends after 10 ms of
      idle and its firmware runs the next job at 900 instead of 1600 MHz: a
      speech-to-text run then takes ~126 instead of ~66 ms. Keeps the NPU
      powered, at an unmeasured power cost. Order NPU clients after
      npu-full-speed.service: setting the clock restarts the NPU firmware
    '';
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.vm.runOnGPUHost || config.vm.hardware.gpu.enable;
        message = "vm.hardware.npu needs the VM on the GPU host (vm.runOnGPUHost): the NPU sits in that machine, and PCIe passthrough needs its q35 machine type.";
      }
    ];

    image.modules.proxmox.proxmox.qemuExtraConf.hostpci2 = "${cfg.pciAddress},pcie=1"; # gpu.nix uses hostpci0 and 1

    # Firmware, the user-space driver (Level Zero) and Intel's validation tool.
    hardware.cpu.intel.npu.enable = true;
    # OpenVINO dlopens the Level Zero loader by name, so it goes next to the
    # driver in /run/opengl-driver/lib. Clients need that on LD_LIBRARY_PATH.
    hardware.graphics.extraPackages = [ pkgs.level-zero ];

    # Without it the firmware boot times out in a VM (-110): the hypervisor's
    # cache configuration breaks coherency for the NPU's buffers. Needs
    # kernel >= 6.11. https://github.com/intel/linux-npu-driver/issues/46
    boot.extraModprobeConfig = "options intel_vpu force_snoop=1";

    environment.systemPackages = [
      pkgs.pciutils
      npu-check
    ];

    # dvfs_mode only exists in debugfs; the driver keeps it across resumes.
    systemd.services.npu-full-speed = lib.mkIf cfg.fullSpeed {
      description = "Run the NPU at full clock without suspending";
      wantedBy = [ "multi-user.target" ];
      requires = [ "sys-kernel-debug.mount" ];
      after = [
        "sys-kernel-debug.mount"
        "systemd-modules-load.service"
      ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        for _ in $(seq 30); do [ -e /sys/class/accel/accel0/device ] && break; sleep 1; done
        dev=$(readlink -f /sys/class/accel/accel0/device)
        echo on > "$dev/power/control"
        dvfs=/sys/kernel/debug/accel/$(basename "$dev")/dvfs_mode
        if [ "$(cat "$dvfs")" != 1 ]; then
          echo 1 > "$dvfs"
        fi
        echo "NPU $(basename "$dev"): power/control $(cat "$dev/power/control"), dvfs_mode $(cat "$dvfs")"
      '';
    };
  };
}
