# Setting up QNX 8.0 + QEMU on Windows (via WSL Ubuntu)

Plain-language guide. You do not need a Raspberry Pi: QNX runs as a virtual
machine inside QEMU, which runs inside WSL Ubuntu on your Windows PC.

**Big picture**

- **QNX SDP 8.0** (Software Development Platform) = the compiler (`qcc`),
  headers and libraries for building QNX programs. It runs on your PC.
- **QNX target** = the machine that actually runs QNX. For us, that's a QEMU
  virtual machine.
- You build on the PC (cross-compiling), copy the program into the VM, and run it there.

We do everything inside **WSL Ubuntu**, because QNX's QEMU tooling
(`mkqnximage`) only supports Linux hosts. Your machine already has WSL Ubuntu
and `/dev/kvm` (hardware acceleration), so the VM will run fast.

---

## Part 1: Things only you can do (account and license)

1. Create a myQNX account at <https://www.qnx.com/account/> (if you don't have one).
2. Get the free non-commercial license at <https://www.qnx.com/getqnx>.
   Accept the terms; the license is then deployed to your myQNX account.
3. Download the **QNX Software Center** installer for **Linux** (not Windows)
   from your myQNX downloads page. Save the `.run` file somewhere easy,
   e.g. `D:\Downloads`. From WSL it's at `/mnt/d/Downloads/`.

## Part 2: Install the SDK inside WSL

Open a terminal and start Ubuntu:

```powershell
wsl -d Ubuntu
```

Then, inside Ubuntu:

```bash
# Tools we need (QEMU + build tools)
sudo apt update
sudo apt install -y build-essential cmake git python3-venv \
     qemu-system-x86 qemu-utils libvirt-daemon-system libvirt-clients bridge-utils \
     net-tools dnsmasq   # mkqnximage's network script needs ifconfig/arp
sudo usermod -aG kvm,libvirt $USER     # then close and reopen the WSL terminal

# Install QNX Software Center (adjust filename to what you downloaded)
chmod +x /mnt/d/Downloads/qnx-setup-*-linux.run
/mnt/d/Downloads/qnx-setup-*-linux.run
```

The installer opens a window (Windows 11 shows WSL GUI apps automatically).
In QNX Software Center:

1. Sign in with your myQNX account.
2. **Add Installation** -> **QNX Software Development Platform 8.0** -> install
   to `~/qnx800` (the default).
3. Also install the **QNX SDP 8.0 Quick Start Target Image for QEMU**
   package (`com.qnx.qnx800.quickstart.qemu`). It lands in `~/qnx800/images/qemu`.

Check it worked:

```bash
source ~/qnx800/qnxsdp-env.sh
qcc -V            # should list gcc_ntox86_64 among the targets
```

`source ~/qnx800/qnxsdp-env.sh` must be run in every new terminal before
building. (Tip: add it to `~/.bashrc`.)

## Part 3: Boot QNX in QEMU

You don't need the Quick Start image package: `mkqnximage` ships with the SDK
and builds a QNX VM image from scratch in any empty folder.

```bash
source ~/qnx800/qnxsdp-env.sh
mkdir -p ~/qnxvm && cd ~/qnxvm
# First run builds the image (a few minutes), then boots QNX with a shell here.
# 4 CPUs so benchmarks can pin the solver to its own core.
mkqnximage --type=qemu --arch=x86_64 --cpu=4 --ram=2G --ssh-ident=none --run
```

In a second WSL terminal:

```bash
source ~/qnx800/qnxsdp-env.sh
cd ~/qnxvm
mkqnximage --getip            # prints the VM's IP address
ssh root@<that-ip>            # log in to QNX over SSH
```

To stop the VM: press `Ctrl+A` then `x` in the first terminal, or run
`mkqnximage --stop`.

Once you can SSH in, tell Claude in the project thread, and we move on to the
cross-build.

## Troubleshooting

- **`Cannot find arp command` / VM has no IP**: install `net-tools`, then restart
  the VM (`Ctrl+A x`, then `mkqnximage --run`). The host bridge `br0` should
  get `172.31.1.1` and the VM an address in `172.31.1.x`.
- **`/dev/kvm: permission denied`**: you skipped `usermod -aG kvm` or didn't reopen the terminal.
- **Ubuntu version**: QNX documents Ubuntu 22.04/24.04; your WSL has 26.04.
  It will most likely work. If the installer refuses, install a 24.04 distro
  with `wsl --install -d Ubuntu-24.04` and use that instead.
- **Installer window doesn't appear**: run `wsl --update` in PowerShell, then retry.

## Sources

- [QNX Everywhere: Getting started with QEMU](https://www.qnx.com/developers/docs/qnxeverywhere/com.qnx.doc.qdd/topic/getting_started_qemu.html)
- [QSTI for QEMU: Getting started](https://www.qnx.com/developers/docs/qnxeverywhere/com.qnx.doc.target_images/topic/qsti_qemu/getting_started.html)
- [mkqnximage reference (SDP 8.0)](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.utilities/topic/m/mkqnximage.html)
- [SDP 8.0 Quickstart: Installation](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.qnxsdp.quickstart/topic/install_host.html)
