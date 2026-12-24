# l2cap-windowsdriver

Simple L2CAP bluetooth kernel level driver for windows to connect to Apple Airpods.

It exposes the AirPods **AAP control channel** over L2CAP so
[librepods-windows](https://github.com/will-ch-h/librepods-windowsbridge) can reach AirPods (the Microsoft
Bluetooth stack doesn't expose L2CAP to user mode).

## Download

- **Signed release:** [`driver-latest`](https://github.com/will-ch-h/l2cap-windowsdriver/releases/tag/driver-latest)
  is the older driver, before the changes in `patches/` 02 to 07. It is what `librepods-windowsbridge`'s installer
  bundles. CI no longer updates it.
- **Unsigned builds:** the GitHub Actions tab, per run. They do not load until you sign them (see
  [BUILD.md](BUILD.md)). The hardened driver has not been tested yet.

## Forked from Microsoft's bthecho sample

This is **not** original kernel code. it's Microsoft's `bthecho` L2CAP client
profile driver (`bthcli`), retargeted to AirPods. The upstream is wired in as a
git remote:

```
$ git remote -v
origin     https://github.com/will-ch-h/l2cap-windowsdriver
upstream   https://github.com/microsoft/windows-driver-samples.git
```

- **Upstream:** [`microsoft/windows-driver-samples`](https://github.com/microsoft/windows-driver-samples), path `bluetooth/bthecho`
- **Pinned at:** commit `d5569c0`
- **Our changes:** [`patches/`](patches). [`setup.ps1`](setup.ps1) fetches the pinned sample into `src/`, checks it
  against `sample.sha256` and applies them. Each patch explains itself.

| Patch | What it does |
|---|---|
| 01 | Points the sample at the AirPods service and sets the interface that apps open |
| 02 | Renames the file, service and catalog to `L2capBridge` |
| 03 | Lets only the system, administrators and signed-in users open the device, one handle at a time |
| 04 | Fixes a use after free and four other faults around disconnecting |
| 05 | Disconnects when the last handle is closed, even if a read is still waiting |
| 06 | Checks the AirPods' service record before following it |
| 07 | Refuses a message larger than the AirPods accept |

| Name | Value |
|---|---|
| Service (`74ec2172-0bad-4d01-8f77-997b2be0722a`) | the AirPods service that the INF binds to |
| Interface (`9eec98bb-3c54-45d4-a843-7900c4635e08`) | what apps open with `CreateFile` |
| Windows service | `L2capBridge` (`BthEchoSampleCli` in the older driver) |

The two GUIDs never change, so apps work with the old and the new driver.

The PSM (`0x1001`) is read from the AirPods' service record, not hardcoded.

## Use

See [BUILD.md](BUILD.md) to build, sign and install it.

Open the device for reading **and** writing. Anything less is refused, and so is a second handle: both give
`ERROR_ACCESS_DENIED` (5). After closing a handle, that error can also appear for a moment until the channel has
closed, so try again shortly. Each read returns one message. The driver offers the AirPods a maximum message size
of 672 bytes, so a 1024-byte buffer is enough.

Exclusive access stops a second program only while the first holds the device. It does not stop malware that runs
as you from opening it first.

The consuming app finds the driver purely by the interface GUID `9eec98bb…` and
a device path embedding the MAC (`&<mac>_c`), both of which bthcli already
produces. 

## Notice of AI Use
Generative AI was used in this repository
