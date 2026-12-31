#!/usr/bin/env python3
"""Stream the measured DRM scanout rate for one connected display."""

import ctypes
from pathlib import Path
import re
import select
import struct
import sys


# Linux DRM uAPI: drm_event_crtc_sequence and relative NEXT_ON_MISS requests.
SEQUENCE_EVENT = 0x03
RELATIVE_NEXT_ON_MISS = 0x03
EVENT = struct.Struct('=IIQqQ')
FRAMES_PER_SAMPLE = 20


class Connector(ctypes.Structure):
    _fields_ = [('connector_id', ctypes.c_uint32), ('encoder_id', ctypes.c_uint32)]


class Encoder(ctypes.Structure):
    _fields_ = [('encoder_id', ctypes.c_uint32), ('encoder_type', ctypes.c_uint32),
                ('crtc_id', ctypes.c_uint32)]


def drm_api():
    drm = ctypes.CDLL('libdrm.so.2', use_errno=True)
    drm.drmModeGetConnectorCurrent.argtypes = [ctypes.c_int, ctypes.c_uint32]
    drm.drmModeGetConnectorCurrent.restype = ctypes.POINTER(Connector)
    drm.drmModeFreeConnector.argtypes = [ctypes.POINTER(Connector)]
    drm.drmModeFreeConnector.restype = None
    drm.drmModeGetEncoder.argtypes = [ctypes.c_int, ctypes.c_uint32]
    drm.drmModeGetEncoder.restype = ctypes.POINTER(Encoder)
    drm.drmModeFreeEncoder.argtypes = [ctypes.POINTER(Encoder)]
    drm.drmModeFreeEncoder.restype = None
    drm.drmCrtcQueueSequence.argtypes = [
        ctypes.c_int, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint64,
        ctypes.POINTER(ctypes.c_uint64), ctypes.c_uint64,
    ]
    return drm


def active_crtc(drm, fd, connector_id):
    connector = drm.drmModeGetConnectorCurrent(fd, connector_id)
    if not connector:
        raise OSError('Cannot read the DRM connector')
    encoder_id = connector.contents.encoder_id
    drm.drmModeFreeConnector(connector)
    encoder = drm.drmModeGetEncoder(fd, encoder_id)
    if not encoder:
        raise OSError('The display has no active DRM encoder')
    crtc_id = encoder.contents.crtc_id
    drm.drmModeFreeEncoder(encoder)
    if not crtc_id:
        raise OSError('The display has no active scanout')
    return crtc_id


def scanout_samples(drm, device, crtc_id):
    fd = device.fileno()
    while True:
        queued = ctypes.c_uint64()
        result = drm.drmCrtcQueueSequence(fd, crtc_id, RELATIVE_NEXT_ON_MISS,
                                          FRAMES_PER_SAMPLE, ctypes.byref(queued), 0)
        if result != 0:
            raise OSError(ctypes.get_errno(), 'Cannot queue a DRM vblank event')
        if not select.select([fd], [], [], 2)[0]:
            raise OSError('Timed out waiting for the screen to refresh')
        data = device.read(EVENT.size)
        if len(data) != EVENT.size:
            raise OSError('Incomplete DRM vblank event')
        kind, length, _, timestamp, count = EVENT.unpack(data)
        if kind != SEQUENCE_EVENT or length != EVENT.size:
            raise OSError('Unexpected DRM event')
        yield timestamp, count


def measure(output):
    if not re.fullmatch(r'[A-Za-z0-9-]+', output):
        raise ValueError('Invalid display connector name')
    connectors = [path for path in Path('/sys/class/drm').glob(f'card*-{output}')
                  if (path/'status').read_text().strip() == 'connected'
                  and (path/'enabled').read_text().strip() == 'enabled']
    if len(connectors) != 1:
        raise OSError('Could not identify a unique active DRM connector')
    connector = connectors[0]
    drm = drm_api()
    with (Path('/dev/dri')/connector.name.split('-', 1)[0]).open('rb', buffering=0) as device:
        crtc_id = active_crtc(drm, device.fileno(), int((connector/'connector_id').read_text()))
        samples = scanout_samples(drm, device, crtc_id)
        previous_time, previous_count = next(samples)
        for timestamp, count in samples:
            elapsed = timestamp - previous_time
            frames = count - previous_count
            previous_time, previous_count = timestamp, count
            if elapsed > 0:
                hz = frames * 1e9 / elapsed
                # Discard discontinuities while the compositor changes the mode.
                if 1 <= hz <= 2000:
                    print(f'{hz:.1f}', flush=True)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit('Usage: refresh-rate.py <display connector>')
    try:
        measure(sys.argv[1])
    except (OSError, ValueError) as error:
        sys.exit(str(error))
