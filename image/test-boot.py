#!/usr/bin/env python3
"""Boot the image in QEMU and save pictures of the screen.

    image/test-boot.py <iso> <out-dir> [--bios] [--script FILE]

Without --script it waits for the desktop and takes a picture every 20 s. A script is one
step per line: `wait N`, `shot NAME`, `key KEY[-KEY...]` (QEMU key names), `type TEXT`,
`click X Y` (0-1 of the screen), `boot-disk` (restart from the disk, without the image).
"""
import argparse, json, os, shutil, socket, subprocess, sys, time

p = argparse.ArgumentParser()
p.add_argument("iso")
p.add_argument("out")
p.add_argument("--bios", action="store_true")
p.add_argument("--script")
p.add_argument("--disk", default="/tmp/dotgibson-test.qcow2")
a = p.parse_args()
os.makedirs(a.out, exist_ok=True)
subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", a.disk, "32G"], check=True)
OVMF = "/usr/share/OVMF/OVMF_CODE_4M.fd"
shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.fd", "/tmp/dotgibson-vars.fd")


class VM:
    def __init__(self, iso):
        sock = "/tmp/dotgibson-qmp.sock"
        if os.path.exists(sock):
            os.unlink(sock)
        cmd = ["qemu-system-x86_64", "-machine", "q35,accel=kvm:tcg", "-cpu", "max", "-smp", "4",
               "-m", "4096", "-display", "none", "-vga", "std", "-usb", "-device", "usb-tablet",
               "-drive", f"file={a.disk},if=virtio", "-nic", "user,model=virtio",
               "-serial", f"file:{a.out}/serial.log", "-qmp", f"unix:{sock},server,nowait"]
        if not a.bios:
            cmd += ["-drive", f"if=pflash,format=raw,readonly=on,file={OVMF}",
                    "-drive", "if=pflash,format=raw,file=/tmp/dotgibson-vars.fd"]
        if iso:
            cmd += ["-cdrom", iso, "-boot", "d"]
        self.proc = subprocess.Popen(cmd)
        for _ in range(50):
            try:
                self.s = socket.socket(socket.AF_UNIX)
                self.s.connect(sock)
                break
            except OSError:
                time.sleep(0.2)
        self.f = self.s.makefile("rw")
        self.f.readline()
        self.cmd("qmp_capabilities")

    def cmd(self, name, **args):
        self.f.write(json.dumps({"execute": name, "arguments": args}) + "\n")
        self.f.flush()
        while True:
            r = json.loads(self.f.readline())
            if "return" in r:
                return r["return"]
            if "error" in r:
                sys.exit(f"{name}: {r['error']['desc']}")

    def shot(self, name):
        self.cmd("screendump", filename=os.path.abspath(f"{a.out}/{name}.png"), format="png")
        print("shot", name, flush=True)

    def key(self, combo):
        self.cmd("send-key", keys=[{"type": "qcode", "data": k} for k in combo.split("-")])
        time.sleep(0.15)

    def type(self, text):
        names = {" ": "spc", ".": "dot", "/": "slash", "\n": "ret", ";": "semicolon",
                 "=": "equal", ",": "comma", "'": "apostrophe", "-": "minus"}
        shifted = {"_": "minus", ">": "dot", "|": "backslash", "&": "7", "~": "grave_accent",
                   '"': "apostrophe", "$": "4", "!": "1", "*": "8", "(": "9", ")": "0", ":": "semicolon", "^": "6",
                   "#": "3"}
        for c in text:
            if c in shifted or c.isupper():
                keys = ["shift", shifted.get(c, c.lower())]
            else:
                keys = [names.get(c, c)]
            self.cmd("send-key", keys=[{"type": "qcode", "data": k} for k in keys])
            time.sleep(0.06)

    def cost(self, name):
        """How many of the host's CPU cores the machine keeps busy, over 20 seconds."""
        def ticks():
            with open(f"/proc/{self.proc.pid}/stat") as f:
                return sum(map(int, f.read().rsplit(")", 1)[1].split()[11:13]))
        before = ticks()
        time.sleep(20)
        cores = (ticks() - before) / os.sysconf("SC_CLK_TCK") / 20
        line = f"{name}: {cores:.2f} cores"
        print(line, flush=True)
        with open(os.path.join(a.out, "cost.txt"), "a") as f:
            f.write(line + "\n")

    def click(self, x, y):
        self.cmd("input-send-event", events=[
            {"type": "abs", "data": {"axis": ax, "value": int(v * 32767)}}
            for ax, v in (("x", x), ("y", y))])
        time.sleep(0.3)
        for down in (True, False):
            self.cmd("input-send-event", events=[{"type": "btn", "data": {"down": down, "button": "left"}}])
            time.sleep(0.1)

    def stop(self):
        self.proc.kill()
        self.proc.wait()


vm = VM(a.iso)
if a.script:
    for line in open(a.script):
        op, _, rest = line.strip().partition(" ")
        if not op or op.startswith("#"):
            continue
        if op == "wait":
            time.sleep(float(rest))
        elif op == "boot-disk":
            vm.stop()
            vm = VM(None)
        elif op == "click":
            vm.click(*map(float, rest.split()))
        elif op in ("shot", "key", "type", "cost"):
            getattr(vm, op)(rest)
        else:
            sys.exit(f"unknown step: {op}")
else:
    for i in range(1, 5):
        time.sleep(20)
        vm.shot(f"boot-{i * 20:03d}s")
vm.stop()
