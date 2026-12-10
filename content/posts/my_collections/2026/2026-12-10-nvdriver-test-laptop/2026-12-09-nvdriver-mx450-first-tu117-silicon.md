---
title: "First silicon boot of the clean-room Rust NVIDIA driver on a GeForce MX450 (TU117) — and a surprise ~7×"
date: 2026-12-10
description: "Running nvdriver (nvidia_rs) on a Debian 13 laptop against the stock open-kernel driver: the benchmark scoreboard, the first TU117 bring-up, and the debugging story."
tags: [nvidia, gpu, linux, rust, cuda, llama.cpp, secure boot]
categories: [my_collections]
---

Back in [March](https://ozkanpakdil.github.io/posts/my_collections/2026/2026-03-22-vulkan-llamacpp-debian-13/) I
bench-marked llama.cpp on this laptop through Vulkan. This post is its kernel-driver twin: I put
[nvdriver](https://github.com/nvdriver/nvdriver) — the clean-room Rust rewrite of the NVIDIA Linux
driver (`nvidia_rs.ko`) — on **my own hardware**, measured it against the stock driver, and wrote
down every crash we fixed on the way. Spoiler: the headline is not throughput. It is
**cold CUDA initialization in about 1/7th the time of the stock driver, with near-parity
memory performance** — from a driver whose Turing path had never touched real silicon before
this laptop.

## The test subject

- **Laptop:** HP, i7-1165G7, display on Intel Iris Xe (i915)
- **GPU:** GeForce MX450 — **TU117M, device id `10de:1f9c`**, 1.66 GiB usable VRAM
- **OS:** Debian 13, kernel 6.12.113+deb13-amd64, **Secure Boot enforced**
- **Stock driver:** NVIDIA open kernel module **615.71.10** + CUDA 13.4 toolkit
- **The challenger:** [nvidia_rs](https://github.com/nvdriver/nvdriver) — clean-room Rust driver,
  booted in its verified **580.178.04 GSP-RM mode** (`ga10x_gsp=1 gsp_abi=580`), with 580.178.04
  userspace and `gsp_tu10x.bin` from NVIDIA's own release, staged without replacing the
  installed driver or CUDA packages (the only host file added is the one firmware blob
  under `/lib/firmware/nvidia/580.178.04/`)

The driver docs list Turing as verified by a community report on an RTX 2060 (TU106). **TU117 was
never on any silicon report**. This laptop became its first.

## Making the swap safe

A throwaway harness did the dance with an unconditional restore path: stop the desktop, unload
stock, load the Rust driver on `0000:01:00.0`, run every benchmark, print the comparison, then
bring the machine back exactly as it was. Six iterations hardened it, because the machine taught
us — in order:

| Failure the laptop gave us | What it actually was | Fix |
|---|---|---|
| `rmmod nvidia: Module is in use` | `nvidia-persistenced` holds the driver open forever | stop the daemon inside the trial window |
| `rmmod: nvidia_drm not currently loaded` | a prior failed run had left the stack half-unloaded | rmmod only what `lsmod` shows |
| `insmod: Key was rejected by service` | Secure Boot refuses unsigned modules | sign with the machine's enrolled MOK via `/lib/modules/$(uname -r)/build/scripts/sign-file` |
| `cuInit: CUDA status 999`, no kernel log | libcuda refuses to open the UVM device unless `/sys/module/nvidia_uvm/initstate` exists | a tiny signed shim module (MIT-licensed, zero deps) that only exists — the UVM ioctls are served by the driver's own clean-room node |
| `openat(/dev/nvidia-uvm) = -ENXIO` | the old stock install had left a **stale `/dev/nvidia-uvm` (510:0)** node behind with nothing behind it | delete stale nodes the driver will re-register, then re-bind stock-path names via `tools/bind_dev_nodes.sh` |
| `bind_refuses: nvidia/nvidia_uvm loaded` | the shim's module name trips "stock modules loaded" guard | load the shim **after** the bind, unload it before the unbind |
| `llama-bench: segfault in libnvidia-ptxjitcompiler.so.615.71.10` | libcuda 580 runs llama's kernel-set through the **PTX JIT**; my broken symlink made it fall through to the **system 615 JIT → ABI mismatch → GPF** | the 580 tree ships version-suffixed sonames; a correct relative symlink makes `libnvidia-ptxjitcompiler.so.1` resolve to 580 code |

### The PTX JIT mismatch

The root-cause trail for the last two failures is the best part of this post. `nvidia-smi`
(NVML) worked while every CUDA process died with an "unknown error", and the kernel logged
nothing. An `strace -f -y -e openat,ioctl` on a bare `cuInit` showed the whole story: libcuda
reads `/proc/sys/kernel/modprobe`, spawns `modprobe nvidia_uvm`, checks
`/sys/module/nvidia_uvm/initstate`, and only then opens `/dev/nvidia-uvm`. A tiny
presence shim (it does nothing but exist, because the UVM ioctls are served by the driver's
clean-room node) got `cuInit` through that gate. Then the PTX JIT mismatch described above:
libcuda 580 loads helper libraries by their plain `.so.1` names, my first symlink loop had
written broken relative links, so it fell through to the system 615 JIT and died with a
general protection fault. One corrected symlink and the LLM ran end to end.

## What "boot" looked like

`nvidia_rs` binding the GPU logs its bring-up like a flight recorder. Highlights from a
successful trial run (the timestamps are from the kernel log):

```text
[ 3660.092106] nvidia_rs 0000:01:00.0: ga10x: GSP-RM up: ms after booter-load, result 448 0 0 0
[ 3660.093070]   static info: FB length, heap base, limit, BAR1 root 80000000 780000 740affff 77451000
[ 3660.093491]   BAR1 check: window->BAR1, BAR1->window (want 6a102b1a, 51de0ba1) 6a102b1a 51de0ba1 0 0
[ 3660.093492]   BAR1 window: VRAM 1:1 (bytes, PD1, PD0, root) 10000000 6c000000 6c002000 77451000
[ 3660.103763]   GR0 context buffers: main, PM, patch, FECS event b1000 4b00 4000 10000
[ 3660.339435]   runlists: GR0, CE2, NVDEC0, NVENC0 0 8 ffffffffffffffff ffffffffffffffff
[ 3660.356916]   perf: SET_POWERSTATE (battery, status) 1 0 0 0
```

GSP-RM boots in about a second, the driver sees the 2 GiB frame buffer, maps BAR1 1:1 over VRAM,
wires graphics + copy + video engines, and even reads the power source (it noticed when I was on
battery). `/proc/driver/nvidia/version` reports `580.178.04 (nvdriver clean-room Rust)`, and
`nvidia-smi -L` prints the GPU. That is a **first recorded TU117 silicon run** for this driver.

## The scoreboard

Final scoreboard (same benchmark, same buffer sizes and GPU; all final runs on AC power;
CUDA driver-API transfer timings + `llama-bench` Qwen3.5-2B Q4_K_M, 1.9 B params, fully
offloaded, CUDA backend):

| Metric | Stock 615.71.10 | nvdriver (Rust, 580 GSP) | Δ |
|---|---|---|---|
| VRAM D2D copy (256 MiB) | 73.17 GB/s | 73.39 GB/s | **+0.3 %** |
| PCIe pinned H2D (128 MiB) | 4.80 GB/s | 4.69 GB/s | −2.3 % |
| PCIe pinned D2H (128 MiB) | 5.33 GB/s | 5.32 GB/s | −0.2 % |
| Queued H2D / D2H (stream) | 4.92 / 5.40 | 4.69 / 5.32 | −4.7 % / −1.5 % |
| LLM prompt processing (pp256) | 348.22 t/s | 347.59 t/s | −0.2 % |
| LLM token generation (tg64) | 48.35 t/s | 47.23 t/s | −2.3 % |
| **Cold `cuInit` (5 fresh processes, median)** | **67.5 ms** | **10.0 ms** | **≈7×** |
| Data-integrity round trip (`cuMemAlloc`→fill→copy→verify) | ✔ | ✔ | bit-exact |

Read that honestly, because I had to:

- The memory rows are **parity, and that is the point**. A 64-bit GDDR5 card behind
  Gen3×4 PCIe is bottlenecked by silicon, not by who wrote the kernel driver. VRAM copies landed
  within 0.3 %; the PCIe paths landed within a few percent. On these small-buffer runs the
  queued H2D row (−4.7 %) is inside the spread we measured across repeated passes on both
  drivers, so I read it as noise to re-measure, not as a regression verdict. A clean-room
  rewrite getting *that close* on every path — including a llama inference stack nobody tuned
  it for — is the result. The project's own Ada/AD107 tables report the same class of parity.
- The **`cuInit` row is the driver doing something stock does not**: nvdriver keeps the GSP
  firmware resident and its engines armed across process exits, so every fresh CUDA process
  skips the boot. Stock pays a 67.5 ms median cold start; nvdriver pays 10. In scripts and CLIs
  that start a CUDA process per job (the way I use llama.cpp), that is a real visible latency
  win, not a synthetic one. It also came with beautifully stable variance: five runs,
  9.8–10.2 ms, versus stock's 48.5–86.6 ms spread.
- The −2.3 % on token generation is single-digit noise on a laptop (it moved between runs of
  the same driver), and JIT codegen between 580 and 615 could contribute. Not a claim either
  way.

## Why there were never big throughput wins on this card

The repository's own benchmark tables show large nvdriver gains — but on datacenter parts
(V100 HBM clocks) or via unlocks GeForce firmware blocks anyway (tensor PLM locks showed up as
`0xffffff8f` in the Ada report too). A laptop's PCIe-attached card has three bottlenecks — the
link, the memory controller, the board power budget — and none of them are the kernel driver.
So: **≈7× cold-init, near-parity workloads, CUDA + NVML working on a chip the
project had never booted** — that is the honest headline, and it is a good one.

All final numbers were captured with the laptop on AC power: the first stock transfer pass was
taken on battery, and we re-ran the stock baseline on AC before publishing the table above.

## Two open items for the next round

During intermediate debug runs (before the PTX JIT mismatch was fixed) the kernel log showed
two "not supported" replies while llama.cpp was probing memory management:

```text
nvidia_rs: rt RM_CONTROL cmd=0x2080012f status=0x56 size=1464
nvidia_rs: rt UVM cmd=0x4b           rmStatus=0x10006
```

They did not recur in the final, successful run, and `cuInit`, model load, and inference all
completed. I am therefore **not** claiming a driver gap from them; they are recorded here as
leads for the next investigation, not as a verdict.

## Reproducing this on another Turing card

The harness was a throwaway shell script; nothing in the result depends on it. A repeat needs
only the driver source and NVIDIA's releases:

1. **Baseline first.** With the stock driver in charge, record
   `/proc/driver/nvidia/version`, `nvidia-smi -L`, the transfer timings, and
   `llama-bench -m <model> -ngl 99 -p 256 -n 64 -r 3`.
2. **Stage the 580 stack.** Download `NVIDIA-Linux-x86_64-580.178.04.run` from NVIDIA, run its
   own integrity check, and extract it. Put `firmware/gsp_tu10x.bin` in
   `/lib/firmware/nvidia/580.178.04/`. Use the extracted `libcuda.so.580.178.04` (with the
   `.so.1` sonames next to it) for the nvdriver-side measurements.
3. **Sign for Secure Boot.** Sign `nvidia_rs.ko`, the UVM bridge, and any shim with the
   machine's enrolled MOK, as in the security notes below. `modprobe` will silently reject
   unsigned modules otherwise.
4. **Swap from a text console, not the desktop.** Stop the display manager and
   `nvidia-persistenced`, unload `nvidia_drm`/`nvidia_modeset`/`nvidia_uvm`/`nvidia`, then:

   ```sh
   sudo insmod nvidia_rs.ko runtime_engines=1 pci_target=0000:01:00.0 \
     ga10x_gsp=1 gsp_abi=580 driver_version=580.178.04
   ```

   (`0000:01:00.0` is this laptop's MX450.) Open the GPU once with the matching 580
   `nvidia-smi`, make the `/dev/nvidia*` names resolve to the nvdriver nodes, and create the
   UVM presence shim if your libcuda refuses to open UVM without `/sys/module/nvidia_uvm`.
5. **Run the identical measurements**, then restore the stock modules and display manager
   from a trap, even on failure. Nothing reboots and no GPU is reset through sysfs.

The only host-side leftover is the staged firmware file
(`/lib/firmware/nvidia/580.178.04/gsp_tu10x.bin`, removable with
`sudo rm -rf /lib/firmware/nvidia/580.178.04`).

## Security notes worth copying

- Secure Boot stayed **on**; every loaded module was signed with the box's enrolled MOK
  (`sign-file sha256 MOK.priv MOK.der module.ko`), and the driver rejects unsigned modules with
  the kernel's `EKEYREJECTED` ("Key was rejected by service").
- `kernel.panic_on_oops=0` on this laptop means an oops does not auto-reboot; for riskier runs I
  would set it temporarily (`sysctl kernel.panic_on_oops=1 kernel.panic=30`) so failure is fast
  rather than wedged.
- The driver's own safety rails (never reset a GPU through sysfs, never reboot from a test
  window) come from the project's hardware handbook and survived contact with a real machine.

---

*Hardware: the machine is mine; the drivers belong to their authors — stock open-kernel modules
615.71.10 from Debian packaging, the clean-room Rust driver and its benchmark oracles from the
nvdriver project. The llama.cpp CUDA build used to bench the LLM row was built
(`cmake -DGGML_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES=75`) for this post.*
