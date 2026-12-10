"""Which DRM CRTC the perf recorder samples.

kmsgrab reads a CRTC's scanout framebuffer, so the CRTC id is the whole choice, and the ids are
kernel-assigned: they change across boots. The monitor does not. A fullscreen game lands on the
primary logical monitor, whose connector name is the stable key, so the primary is read from
Mutter and then resolved against the DRM connector table. Without a session bus, or when the
primary is gone, the built-in panel is the fallback, then the first active CRTC.

Usage:
    scripts/report/kmsgrab_crtc.py            print the CRTC id
    scripts/report/kmsgrab_crtc.py --json     print the CRTC, connector and mode
"""
from __future__ import annotations

import ctypes
import json
import sys

DEFAULT_DEVICE = "/dev/dri/card0"
CONNECTOR_TYPES = {10: "DP", 11: "HDMI-A", 14: "eDP"}


class _Mode(ctypes.Structure):
    _fields_ = [
        ("clock", ctypes.c_uint32),
        ("hdisplay", ctypes.c_uint16),
        ("hsync_start", ctypes.c_uint16),
        ("hsync_end", ctypes.c_uint16),
        ("htotal", ctypes.c_uint16),
        ("hskew", ctypes.c_uint16),
        ("vdisplay", ctypes.c_uint16),
        ("vsync_start", ctypes.c_uint16),
        ("vsync_end", ctypes.c_uint16),
        ("vtotal", ctypes.c_uint16),
        ("vscan", ctypes.c_uint16),
        ("vrefresh", ctypes.c_uint32),
        ("flags", ctypes.c_uint32),
        ("type", ctypes.c_uint32),
        ("name", ctypes.c_char * 32),
    ]


class _Resources(ctypes.Structure):
    _fields_ = [
        ("count_fbs", ctypes.c_int),
        ("fbs", ctypes.POINTER(ctypes.c_uint32)),
        ("count_crtcs", ctypes.c_int),
        ("crtcs", ctypes.POINTER(ctypes.c_uint32)),
        ("count_connectors", ctypes.c_int),
        ("connectors", ctypes.POINTER(ctypes.c_uint32)),
        ("count_encoders", ctypes.c_int),
        ("encoders", ctypes.POINTER(ctypes.c_uint32)),
        ("min_width", ctypes.c_uint32),
        ("max_width", ctypes.c_uint32),
        ("min_height", ctypes.c_uint32),
        ("max_height", ctypes.c_uint32),
    ]


class _Crtc(ctypes.Structure):
    _fields_ = [
        ("crtc_id", ctypes.c_uint32),
        ("buffer_id", ctypes.c_uint32),
        ("x", ctypes.c_uint32),
        ("y", ctypes.c_uint32),
        ("width", ctypes.c_uint32),
        ("height", ctypes.c_uint32),
        ("mode_valid", ctypes.c_int),
        ("mode", _Mode),
        ("gamma_size", ctypes.c_int),
    ]


class _Connector(ctypes.Structure):
    _fields_ = [
        ("connector_id", ctypes.c_uint32),
        ("encoder_id", ctypes.c_uint32),
        ("connector_type", ctypes.c_uint32),
        ("connector_type_id", ctypes.c_uint32),
        ("connection", ctypes.c_uint32),
        ("mm_width", ctypes.c_uint32),
        ("mm_height", ctypes.c_uint32),
        ("subpixel", ctypes.c_uint32),
        ("count_modes", ctypes.c_uint32),
        ("modes", ctypes.POINTER(_Mode)),
        ("count_props", ctypes.c_uint32),
        ("props", ctypes.POINTER(ctypes.c_uint32)),
        ("prop_values", ctypes.POINTER(ctypes.c_uint64)),
        ("count_encoders", ctypes.c_uint32),
        ("encoders", ctypes.POINTER(ctypes.c_uint32)),
    ]


class _Encoder(ctypes.Structure):
    _fields_ = [
        ("encoder_id", ctypes.c_uint32),
        ("encoder_type", ctypes.c_uint32),
        ("crtc_id", ctypes.c_uint32),
        ("possible_crtcs", ctypes.c_uint32),
        ("possible_clones", ctypes.c_uint32),
    ]


def _same_connector(left: str, right: str) -> bool:
    """Mutter drops the DRM type suffix that a connector name carries: HDMI-1 against HDMI-A-1."""
    return left.replace("HDMI-A-", "HDMI-") == right.replace("HDMI-A-", "HDMI-")


def _mutter_primary() -> str:
    """The connector of the primary logical monitor, or "" when Mutter cannot be asked."""
    try:
        from gi.repository import Gio
    except Exception:
        return ""
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        reply = bus.call_sync(
            "org.gnome.Mutter.DisplayConfig",
            "/org/gnome/Mutter/DisplayConfig",
            "org.gnome.Mutter.DisplayConfig",
            "GetCurrentState",
            None,
            None,
            Gio.DBusCallFlags.NONE,
            3000,
            None,
        )
        _serial, _monitors, logical, _props = reply.unpack()
    except Exception:
        return ""
    for monitor in logical:
        primary = bool(monitor[4])
        connectors = monitor[5]
        if primary and connectors:
            return str(connectors[0][0])
    return ""


def _active_crtcs(device: str) -> list[dict]:
    drm = ctypes.CDLL("libdrm.so.2")
    drm.drmModeGetResources.restype = ctypes.POINTER(_Resources)
    drm.drmModeGetResources.argtypes = [ctypes.c_int]
    drm.drmModeGetCrtc.restype = ctypes.POINTER(_Crtc)
    drm.drmModeGetCrtc.argtypes = [ctypes.c_int, ctypes.c_uint32]
    drm.drmModeGetConnector.restype = ctypes.POINTER(_Connector)
    drm.drmModeGetConnector.argtypes = [ctypes.c_int, ctypes.c_uint32]
    drm.drmModeGetEncoder.restype = ctypes.POINTER(_Encoder)
    drm.drmModeGetEncoder.argtypes = [ctypes.c_int, ctypes.c_uint32]

    fd = ctypes.CDLL("libc.so.6").open(device.encode(), 2)
    if fd < 0:
        raise OSError("cannot open %s" % device)
    resources = drm.drmModeGetResources(fd)
    if not resources:
        raise OSError("no DRM resources on %s" % device)
    res = resources.contents

    encoder_crtc: dict[int, int] = {}
    for index in range(res.count_encoders):
        encoder = drm.drmModeGetEncoder(fd, res.encoders[index])
        if encoder:
            encoder_crtc[encoder.contents.encoder_id] = encoder.contents.crtc_id

    out: list[dict] = []
    for index in range(res.count_connectors):
        connector = drm.drmModeGetConnector(fd, res.connectors[index])
        if not connector:
            continue
        con = connector.contents
        name = "%s-%d" % (
            CONNECTOR_TYPES.get(con.connector_type, str(con.connector_type)),
            con.connector_type_id,
        )
        crtc_id = encoder_crtc.get(con.encoder_id, 0)
        if con.connection != 1 or not crtc_id:
            continue
        crtc = drm.drmModeGetCrtc(fd, crtc_id)
        if not crtc or not crtc.contents.buffer_id:
            continue
        mode = crtc.contents.mode
        out.append(
            {
                "crtc": int(crtc_id),
                "connector": name,
                "width": int(crtc.contents.width),
                "height": int(crtc.contents.height),
                "mode": mode.name.decode(errors="replace"),
                "builtin": name.startswith("eDP"),
            }
        )
    drm.drmModeFreeResources(resources)
    return out


def resolve(device: str = DEFAULT_DEVICE) -> dict:
    active = _active_crtcs(device)
    if not active:
        raise OSError("no active CRTC on %s" % device)
    primary = _mutter_primary()
    if primary:
        for row in active:
            if _same_connector(row["connector"], primary):
                return row
    for row in active:
        if row["builtin"]:
            return row
    return active[0]


def main(argv: list[str]) -> int:
    device = DEFAULT_DEVICE
    if len(argv) > 1 and not argv[1].startswith("-"):
        device = argv[1]
    try:
        row = resolve(device)
    except Exception as error:
        print("kmsgrab_crtc: %s" % error, file=sys.stderr)
        return 1
    if "--json" in argv:
        print(json.dumps(row))
    else:
        print(row["crtc"])
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))